import FolioCore
import Foundation
import Observation

/// Inactive vaults keep the sidebar tree, without retaining document contents or a search index.
@MainActor @Observable
final class OpenVault: Identifiable {
  let id: String
  let vault: Vault
  let bookmark: Data?
  let settingsKey: String
  var settings: VaultSettings
  var isExpanded = true
  var folders: [String] = []
  var folderCounts: [String: Int] = [:]
  var name: String { settings.displayName ?? vault.root.lastPathComponent }
  private var fileUndos: [FileUndo] = []
  var latestUndo: FileUndo? { fileUndos.last }
  var lastMove: VaultMove? {
    if case .relocation(let move) = latestUndo?.action { return move }
    return nil
  }
  private let scopedURL: URL?
  @ObservationIgnored private var watcher: VaultPresenter?
  @ObservationIgnored private var scan: Task<Void, Never>?

  init(url: URL, history: NoteHistory, defaults: UserDefaults, isolated: Bool) throws {
    let scoped = url.startAccessingSecurityScopedResource()
    do {
      let root = try Vault(root: url, history: history)
      guard root.root.path != "/", root.root != FileManager.default.homeDirectoryForCurrentUser
      else { throw VaultError.invalidPath }
      vault = root
      id = root.identifier
      settingsKey = "vault." + id
      settings =
        defaults.data(forKey: settingsKey).flatMap {
          try? JSONDecoder().decode(VaultSettings.self, from: $0)
        } ?? VaultSettings()
      scopedURL = scoped ? url : nil
      bookmark =
        isolated
        ? nil
        : try? url.bookmarkData(
          options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    } catch {
      if scoped { url.stopAccessingSecurityScopedResource() }
      throw error
    }
  }

  deinit {
    scopedURL?.stopAccessingSecurityScopedResource()
  }

  @discardableResult
  func recordUndo(_ action: FileUndo.Action) -> UUID {
    let entry = FileUndo(action: action)
    fileUndos.append(entry)
    if fileUndos.count > 20 { fileUndos.removeFirst() }
    return entry.id
  }

  func finishUndo() {
    _ = fileUndos.popLast()
  }

  func watch(_ changed: @escaping @MainActor @Sendable () -> Void) {
    let presenter = VaultPresenter(root: vault.root) {
      Task { @MainActor in changed() }
    }
    watcher = presenter
    NSFileCoordinator.addFilePresenter(presenter)
  }

  func close() {
    cancelScan()
    if let watcher { NSFileCoordinator.removeFilePresenter(watcher) }
    watcher = nil
  }

  func cancelScan() {
    scan?.cancel()
    scan = nil
  }

  func refreshFolders() {
    cancelScan()
    scan = Task { [weak self, vault] in
      do {
        try await Task.sleep(for: .milliseconds(450))
        let (folders, counts) = try await FolderScanner.shared.read(vault)
        try Task.checkCancellation()
        self?.folders = folders
        self?.folderCounts = counts
      } catch {
        // Keep the last known tree if a volume goes offline. Opening it reports the error.
      }
    }
  }

  func persist(in defaults: UserDefaults) {
    defaults.set(try? JSONEncoder().encode(settings), forKey: settingsKey)
  }
}

private actor FolderScanner {
  static let shared = FolderScanner()

  func read(_ vault: Vault) throws -> ([String], [String: Int]) {
    try Task.checkCancellation()
    let listing = try vault.scan(collectAttachments: true)
    try Task.checkCancellation()
    var counts: [String: Int] = [:]
    for file in listing.files {
      countAncestors(of: (file.path as NSString).deletingLastPathComponent, in: &counts)
    }
    for file in listing.otherFiles { countAncestors(of: file.folder, in: &counts) }
    return (listing.folders, counts)
  }
}

func countAncestors(of folder: String, in counts: inout [String: Int]) {
  var parent = folder
  while !parent.isEmpty {
    counts[parent, default: 0] += 1
    parent = (parent as NSString).deletingLastPathComponent
  }
}
