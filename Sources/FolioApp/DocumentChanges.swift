import FolioCore
import FolioStrings
import Foundation

enum DocumentChange: Sendable {
  case move(VaultMove)
  case trash(VaultTrashReceipt)

  var original: String {
    switch self {
    case .move(let move): move.source
    case .trash(let receipt): receipt.path
    }
  }

  var destination: String? {
    if case .move(let move) = self { return move.destination }
    return nil
  }

  func undo(in vault: Vault) throws {
    switch self {
    case .move(let move):
      _ = try vault.move(move.destination, to: move.source, expecting: move)
    case .trash(let receipt):
      try vault.restoreFromTrash(receipt)
    }
  }
}

struct FolderOrderUndo {
  let parent: String
  let previous: [String]?
  let after: [String]?
}

struct FileUndo: Identifiable {
  enum Action {
    case relocation(VaultMove, [FolderOrderUndo])
    case documents(DocumentUndo)
  }

  let id = UUID()
  let action: Action

  var title: String {
    if case .documents(let batch) = action, batch.isTrash { return L("Undo Move to Trash") }
    return L("Undo Move")
  }
}

struct DocumentUndo {
  var changes: [DocumentChange]
  let settings: VaultSettings
  let previous: String?
  let previousMode: DocumentMode
  let after: String?
  var isTrash: Bool { changes.first?.destination == nil }
}

struct DocumentChanges: Sendable {
  typealias Trash = @Sendable (Vault, VaultFileSnapshot) throws -> VaultTrashReceipt
  var completed: [DocumentChange] = []
  var error: (any Error)?
  var failedPath: String?

  @concurrent static func perform(
    _ files: [NoteSummary], in vault: Vault, to folder: String?,
    current: String?, modified: Date?, trash: Trash
  ) async -> Self {
    var result = Self()
    do {
      var reserved = Set<String>()
      var plans: [(VaultFileSnapshot, String?)] = []
      for file in files {
        try Task.checkCancellation()
        if let folder, file.folder == folder { continue }
        result.failedPath = file.path
        let item = try vault.prepareFileChange(file.path)
        let updated = file.path == current ? modified : nil
        let expected = updated ?? file.modified
        guard abs(expected.timeIntervalSince(item.modified)) < 0.000_001,
          updated != nil || file.fileSize == nil || file.fileSize == item.size
        else { throw VaultError.conflict }
        var destination: String?
        if let folder {
          let name = (file.path as NSString).lastPathComponent
          let path = folder.isEmpty ? name : folder + "/" + name
          let url = try vault.validateAttachmentPath(path)
          guard reserved.insert(path.precomposedStringWithCanonicalMapping.lowercased()).inserted,
            !FileManager.default.fileExists(atPath: url.path)
          else { throw VaultError.exists }
          destination = path
        }
        plans.append((item, destination))
      }
      for (file, destination) in plans {
        try Task.checkCancellation()
        result.failedPath = file.path
        if let destination {
          result.completed.append(
            .move(try vault.move(file.path, to: destination, matching: file)))
        } else {
          result.completed.append(.trash(try trash(vault, file)))
        }
      }
      result.failedPath = nil
    } catch {
      result.error = error
      // If a locked file or a concurrent edit interrupts the batch, reverse the earlier moves.
      result.completed = result.completed.reversed().filter { change in
        do {
          try change.undo(in: vault)
          return false
        } catch { return true }
      }.reversed()
    }
    return result
  }

  @concurrent static func undo(_ changes: [DocumentChange], in vault: Vault) async -> Self {
    var result = Self()
    for change in changes.reversed() {
      do {
        try change.undo(in: vault)
        result.completed.append(change)
      } catch {
        if result.error == nil {
          result.error = error
          result.failedPath = change.original
        }
      }
    }
    return result
  }
}

extension VaultSettings {
  mutating func applyDocumentChanges(
    _ changes: [DocumentChange], restoring previous: VaultSettings? = nil
  ) {
    let sources = Set(changes.map(\.original))
    let destinations = Set(changes.compactMap(\.destination))
    let from = previous == nil ? sources : destinations
    let to = previous == nil ? destinations : sources
    var mapping: [String: String] = [:]
    for change in changes {
      if let destination = change.destination {
        if previous == nil {
          mapping[change.original] = destination
        } else {
          mapping[destination] = change.original
        }
      }
    }
    func remapped(_ path: String) -> String? {
      if from.contains(path) { return mapping[path] }
      return to.contains(path) ? nil : path
    }
    pins = Set(pins.compactMap(remapped))
    recent = recent.compactMap(remapped)
    lastNote = lastNote.flatMap(remapped)
    pagePreviews = Dictionary(
      uniqueKeysWithValues: pagePreviews.compactMap { path, size in
        remapped(path).map { ($0, size) }
      })
    pageAccess = Dictionary(
      uniqueKeysWithValues: pageAccess.compactMap { path, access in
        remapped(path).map { ($0, access) }
      })
    foldedHeadings = Dictionary(
      uniqueKeysWithValues: foldedHeadings.compactMap { path, keys in
        remapped(path).map { ($0, keys) }
      })
    if let previous, destinations.isEmpty {
      pins.formUnion(previous.pins.intersection(sources))
      for (offset, path) in previous.recent.enumerated() where sources.contains(path) {
        recent.insert(path, at: min(offset, recent.count))
      }
      recent = Array(recent.prefix(50))
      for path in sources {
        pagePreviews[path] = previous.pagePreviews[path]
        pageAccess[path] = previous.pageAccess[path]
        foldedHeadings[path] = previous.foldedHeadings[path]
      }
    }
  }
}
