import FolioCore
import Foundation
import Observation

// Pending paths are for the sidebar only. File commands and persisted settings use confirmed paths.
struct PendingFolderChange: Equatable {
  let vaultID: String
  let destination: String
  let source: String?
  let folders: [String]
  let expanded: Set<String>

  @MainActor init?(
    in item: OpenVault, folders: [String], source: String? = nil, destination: String
  ) {
    guard !folders.contains(destination) else { return nil }
    var expanded = item.settings.expandedFolders
    if let source {
      guard folders.contains(source), !destination.hasPrefix(source + "/") else { return nil }
      func relocated(_ path: String) -> String {
        VaultMove.relocateFolderPath(path, from: source, to: destination)
      }
      self.folders = folders.map(relocated)
      expanded = Set(expanded.map(relocated))
    } else {
      self.folders = folders + [destination]
    }
    var parent = (destination as NSString).deletingLastPathComponent
    while !parent.isEmpty {
      expanded.insert(parent)
      parent = (parent as NSString).deletingLastPathComponent
    }
    self.expanded = expanded
    self.source = source
    self.destination = destination
    vaultID = item.id
  }

  func original(_ path: String) -> String {
    guard let source else { return path }
    return VaultMove.relocateFolderPath(path, from: destination, to: source)
  }
}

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

  func applyFolderMove(_ move: VaultMove) {
    let count = folderCounts[move.source] ?? 0
    folders = folders.map(move.relocated)
    var totals = [String: Int]()
    for (path, value) in folderCounts {
      if path == move.destination || path.hasPrefix(move.destination + "/") { continue }
      totals[move.relocated(path)] = value
    }
    for (path, change) in [(move.source, -count), (move.destination, count)] {
      var parent = (path as NSString).deletingLastPathComponent
      while !parent.isEmpty {
        totals[parent] = max(0, (totals[parent] ?? 0) + change)
        parent = (parent as NSString).deletingLastPathComponent
      }
    }
    folderCounts = totals
  }

  func refreshFolders() {
    cancelScan()
    scan = Task { [weak self, vault] in
      do {
        try await Task.sleep(for: .milliseconds(450))
        let (folders, counts) = try await FolderScanner.shared.read(vault)
        try Task.checkCancellation()
        if self?.folders != folders { self?.folders = folders }
        if self?.folderCounts != counts { self?.folderCounts = counts }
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
