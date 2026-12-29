import FolioCore
import FolioStrings
import Foundation
import Observation
import os

struct RecoveryDraft: Codable, Sendable, Equatable {
  let path: String?
  let folder: String
  let text: String
  let version: String?
}

final class DraftJournal {
  private let location: URL
  private struct Revision: Sendable {
    let draft: RecoveryDraft?
    let onFailure: @Sendable (Error) -> Void
  }
  private let latest = OSAllocatedUnfairLock<Revision?>(initialState: nil)
  private let queue = DispatchQueue(label: "app.folio.recovery", qos: .userInitiated)

  init(location: URL) { self.location = location }

  func read() throws -> RecoveryDraft? {
    try queue.sync {
      guard FileManager.default.fileExists(atPath: location.path) else { return nil }
      return try JSONDecoder().decode(RecoveryDraft.self, from: Data(contentsOf: location))
    }
  }

  func store(_ draft: RecoveryDraft?, onFailure: @escaping @Sendable (Error) -> Void) {
    // Keep at most one queued document when typing outpaces a disk write.
    let enqueue = latest.withLock { current in
      let empty = current == nil
      current = Revision(draft: draft, onFailure: onFailure)
      return empty
    }
    guard enqueue else { return }
    queue.async { [location, latest] in
      guard
        let revision = latest.withLock({ current in
          let newest = current
          current = nil
          return newest
        })
      else { return }
      do {
        let manager = FileManager.default
        if let draft = revision.draft {
          try manager.createDirectory(
            at: location.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
          try JSONEncoder().encode(draft).write(to: location, options: .atomic)
        } else if manager.fileExists(atPath: location.path) {
          try manager.removeItem(at: location)
        }
      } catch { revision.onFailure(error) }
    }
  }

  func drain() { queue.sync {} }
}

func message(for error: Error) -> String {
  guard let error = error as? VaultError else { return error.localizedDescription }
  switch error {
  case .invalidPath: return L("Choose a regular file or folder in the vault.")
  case .notFound: return L("The original file or folder was not found.")
  case .exists: return L("A file or folder with this name already exists.")
  case .conflict:
    return L("Another app or device changed this file. The original was not overwritten.")
  case .downloadRequired: return L("Download it from iCloud Drive, then open it again.")
  case .unsupportedEncoding:
    return L("This document cannot be read as UTF-8. The original was not changed.")
  case .locked: return L("Another Folio editor or an agent is changing this note.")
  case .permissionDenied: return L("This file is read only. Check the folder and file permissions.")
  case .io(let reason): return L("Could not access the file. \(reason)")
  }
}

@MainActor @Observable
final class NoteSession {
  let vault: Vault
  private(set) var path: String?
  private(set) var folder = ""
  private(set) var modified = Date()
  private(set) var documentID = UUID().uuidString
  private(set) var isOpen = false
  private(set) var dirty = false
  private(set) var saving = false
  private(set) var issue: String?
  private(set) var journalIssue: String?
  private(set) var diskText: String?
  private(set) var text = ""

  @ObservationIgnored private var original: VaultDocument?
  @ObservationIgnored private var lock: VaultEditLock?
  private(set) var revision = 0
  @ObservationIgnored private var pending: Task<Void, Never>?
  @ObservationIgnored private var inFlight: Task<Bool, Never>?
  /// What this session saved last in each note, to tell its own text from someone else’s.
  @ObservationIgnored private var savedVersions: [String: String] = [:]
  @ObservationIgnored private var restoring: Task<Void, Error>?
  /// The text whose title the file name was last compared with.
  @ObservationIgnored private var namedText: String?
  @ObservationIgnored private var renaming = false
  @ObservationIgnored private let journal: DraftJournal
  @ObservationIgnored var didSave: (VaultDocument) -> Void = { _ in }

  init(vault: Vault, recoveryDirectory: URL, additionalDraftID: UUID? = nil) {
    self.vault = vault
    let suffix = additionalDraftID.map { "." + $0.uuidString } ?? ""
    journal = DraftJournal(
      location: recoveryDirectory.appending(path: vault.identifier + suffix + ".json"))
  }

  nonisolated static func additionalDraftIDs(vault: Vault, recoveryDirectory: URL) throws -> [UUID]
  {
    let files: [URL]
    do {
      files = try FileManager.default.contentsOfDirectory(
        at: recoveryDirectory, includingPropertiesForKeys: [.isRegularFileKey])
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
      return []
    }
    let prefix = vault.identifier + "."
    return try files.compactMap { file in
      let name = file.lastPathComponent
      guard name.hasPrefix(prefix), name.hasSuffix(".json") else { return nil }
      let id = String(name.dropFirst(prefix.count).dropLast(".json".count))
      guard let uuid = UUID(uuidString: id), uuid.uuidString == id,
        try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
      else { return nil }
      return uuid
    }.sorted { $0.uuidString < $1.uuidString }
  }

  var savedDocument: VaultDocument? {
    isOpen && !dirty && !saving && issue == nil ? original : nil
  }

  func open(_ document: VaultDocument) {
    guard !dirty, !saving else { return }
    reset(
      document: document, folder: (document.path as NSString).deletingLastPathComponent,
      text: document.text)
  }

  func new(in folder: String) {
    guard !dirty, !saving else { return }
    reset(document: nil, folder: folder, text: "# ")
  }

  func close() {
    guard !dirty, !saving else { return }
    reset(document: nil, folder: "", text: "")
    isOpen = false
  }

  private func reset(document: VaultDocument?, folder: String, text: String) {
    pending?.cancel()
    lock = nil
    namedText = nil
    original = document
    path = document?.path
    modified = document?.modified ?? Date()
    self.folder = folder
    self.text = text
    dirty = false
    isOpen = true
    issue = nil
    diskText = nil
    documentID = UUID().uuidString
    revision += 1
  }

  func recoverIfNeeded() async throws -> Bool {
    guard let draft = try journal.read() else { return false }
    let vault = vault
    let disk = await Task.detached {
      draft.path.flatMap { try? vault.read($0) }
    }.value
    if let disk, disk.text.utf8.elementsEqual(draft.text.utf8) {
      journal.store(nil, onFailure: journalError())
      return false
    }
    reset(document: disk, folder: draft.folder, text: draft.text)
    path = draft.path
    dirty = true
    diskText = disk?.text
    issue = L("This draft was not saved last time. Check it and save it as a copy.")
    return true
  }

  func edit(_ value: String) {
    guard isOpen else { return }
    pending?.cancel()
    revision += 1
    if namedText == nil { namedText = original?.text }
    text = value
    if path == nil && !saving && issue == nil && (value.isEmpty || value == "# ") {
      dirty = false
      journal.store(nil, onFailure: journalError())
      return
    }
    dirty = true
    if let path, lock == nil, issue == nil, !renaming {
      do { lock = try vault.acquireEditLock(path) } catch { issue = message(for: error) }
    }
    writeDraft()
    guard issue == nil else { return }
    pending = Task { [weak self] in
      do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
      await self?.flush()
    }
  }

  private func journalError() -> @Sendable (Error) -> Void {
    { [weak self] error in
      Task { @MainActor in
        self?.journalIssue = L("Could not write the recovery file.") + " " + message(for: error)
      }
    }
  }

  private func writeDraft() {
    journal.store(
      RecoveryDraft(path: path, folder: folder, text: text, version: original?.version),
      onFailure: journalError())
  }

  func waitForRecovery() { journal.drain() }

  @discardableResult
  func flush() async -> Bool {
    if let restoring { _ = await restoring.result }
    pending?.cancel()
    while dirty || inFlight != nil {
      if let active = inFlight {
        if !(await active.value) { return false }
        continue
      }
      guard issue == nil else { return false }
      if !(await startSave(copy: false).value) { return false }
    }
    return true
  }

  /// The file name that follows a changed title, once the note is saved.
  var nameForTitle: String? {
    guard let path, let namedText, isOpen, !dirty, !saving, issue == nil else { return nil }
    return Vault.fileStem(path, matching: namedText, changedTo: text)
  }

  /// Keeps the open editor. Text typed meanwhile is saved under the new name.
  func rename(toStem stem: String) async -> VaultMove? {
    guard let base = original, isOpen, !dirty, !saving, issue == nil else { return nil }
    let snapshot = text
    let id = documentID
    var move: VaultMove?
    saving = true
    renaming = true
    let task = Task { @MainActor [self] in
      defer {
        saving = false
        renaming = false
        inFlight = nil
      }
      let result = await Task.detached(priority: .userInitiated) { [vault] in
        Result { try vault.renameNote(base.path, toStem: stem) }
      }.value
      guard id == documentID else { return true }
      if case .success(let completed) = result {
        namedText = snapshot
        if let completed {
          move = completed
          original = base.relocated(to: completed.destination)
          path = completed.destination
          savedVersions[completed.destination] = savedVersions.removeValue(forKey: base.path)
        }
      }
      if dirty, let path {
        do { lock = try vault.acquireEditLock(path) } catch { issue = message(for: error) }
        writeDraft()
      }
      return true
    }
    inFlight = task
    _ = await task.value
    return move
  }

  func restore(_ entry: NoteHistory.Entry, from history: NoteHistory) async throws {
    guard isOpen, !dirty, !saving, issue == nil, let base = original else {
      throw VaultError.conflict
    }
    saving = true
    let task = Task { @MainActor [self] in
      defer {
        saving = false
        restoring = nil
      }
      let document = try await Task.detached(priority: .userInitiated) { [vault] in
        guard try history.entries(vault: vault, path: base.path).contains(entry) else {
          throw VaultError.notFound
        }
        let contents = try history.text(for: entry)
        let lock = try vault.acquireEditLock(base.path)
        return try withExtendedLifetime(lock) {
          try vault.save(base.path, text: contents, expectedVersion: base.version)
        }
      }.value
      reset(document: document, folder: folder, text: document.text)
      didSave(document)
    }
    restoring = task
    try await task.value
  }

  func exportCopy(to url: URL) async throws {
    guard dirty, !saving else { return }
    let snapshot = text
    let generation = revision
    try await Task.detached {
      let destination = try Vault(root: url.deletingLastPathComponent())
      _ = try destination.create(url.lastPathComponent, text: snapshot)
    }.value
    if generation == revision { discardAfterConfirmation() }
  }

  func saveCopy() async -> Bool {
    guard dirty, !saving else { return false }
    pending?.cancel()
    return await startSave(copy: true).value
  }

  private func startSave(copy: Bool) -> Task<Bool, Never> {
    saving = true
    let snapshot = text
    let start = revision
    let base = original
    let continuing = base.map { savedVersions[$0.path] == $0.version } ?? false
    let targetFolder = folder
    let task = Task { @MainActor [self] in
      defer {
        saving = false
        inFlight = nil
      }
      do {
        let result = try await Task.detached(priority: .userInitiated) { [vault] in
          if let base, !copy {
            return try vault.save(
              base.path, text: snapshot, expectedVersion: base.version, continuing: continuing)
          }
          let stem = NoteMetadata.newFileStem(from: snapshot) + (copy ? (" " + L("Recovered")) : "")
          let prefix = targetFolder.isEmpty ? "" : targetFolder + "/"
          for number in 1...1000 {
            let suffix = number == 1 ? "" : " \(number)"
            do {
              return try vault.create(prefix + stem + suffix + ".md", text: snapshot)
            } catch VaultError.exists { continue }
          }
          throw VaultError.exists
        }.value
        original = result
        if base == nil || copy { namedText = snapshot }
        savedVersions[result.path] = result.version
        path = result.path
        modified = result.modified
        issue = nil
        diskText = nil
        if start == revision {
          dirty = false
          lock = nil
          journal.store(nil, onFailure: journalError())
        } else {
          if base == nil || copy {
            lock = nil
            do { lock = try vault.acquireEditLock(result.path) } catch {
              issue = message(for: error)
            }
          }
          writeDraft()
        }
        didSave(result)
        return true
      } catch {
        issue = message(for: error)
        if let base {
          diskText = await Task.detached { [vault] in try? vault.read(base.path).text }.value
        }
        writeDraft()
        return false
      }
    }
    inFlight = task
    return task
  }

  func discardAfterConfirmation() {
    guard !saving else { return }
    journal.store(nil, onFailure: journalError())
    dirty = false
    close()
  }

  func checkForExternalChange() async {
    guard let original, !saving, issue == nil else { return }
    let id = documentID
    let result = await Task.detached { [vault] in Result { try vault.read(original.path) } }.value
    guard id == documentID, self.original?.version == original.version,
      self.original?.path == original.path, !saving, issue == nil
    else { return }
    switch result {
    case .success(let disk) where disk.version == original.version: break
    case .success(let disk):
      if dirty {
        issue = message(for: VaultError.conflict)
        diskText = disk.text
      } else {
        open(disk)
      }
    case .failure(let error):
      if dirty {
        issue = message(for: error)
      } else {
        issue = L("Could not check the original.") + " " + message(for: error)
      }
    }
  }
}
