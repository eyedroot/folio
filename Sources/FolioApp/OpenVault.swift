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
  private let defaults: UserDefaults
  private var sync: LocalSettingsSync
  private(set) var syncFailed = false
  var syncEnabled: Bool { sync.enabled }
  var canRestoreSettings: Bool { sync.backup != nil }
  @ObservationIgnored private var exchange: Task<Void, Never>?
  @ObservationIgnored private var settingsWatcher: SettingsWatcher?
  @ObservationIgnored private var refreshAgain = false
  @ObservationIgnored var settingsChanged: (() -> Void)?

  var isExpanded = true
  var folders: [String] = []
  var folderCounts: [String: Int] = [:]
  var name: String { settings.displayName ?? vault.root.lastPathComponent }
  private var fileUndos: [FileUndo] = []
  var latestUndo: FileUndo? { fileUndos.last }
  var lastMove: VaultMove? {
    if case .relocation(let move, _) = latestUndo?.action { return move }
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
      var local =
        defaults.data(forKey: settingsKey).flatMap {
          try? JSONDecoder().decode(VaultSettings.self, from: $0)
        } ?? VaultSettings()
      if local.style == nil { local.style = VaultStyle(defaults: defaults) }
      settings = local
      self.defaults = defaults
      sync = LocalSettingsSync.load(defaults, key: settingsKey, settings: local)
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
    let presenter = VaultPresenter(
      root: vault.root,
      settingsChanged: { [weak self] in
        Task { @MainActor in self?.retrySettingsSync() }
      },
      notify: { Task { @MainActor in changed() } })
    watcher = presenter
    NSFileCoordinator.addFilePresenter(presenter)
    if sync.enabled { startSettingsSync() }
  }

  private func startSettingsSync() {
    settingsWatcher = SettingsWatcher(root: vault.root) { [weak self] in
      self?.retrySettingsSync()
    }
    retrySettingsSync()
  }

  func close() {
    settingsWatcher = nil
    // Let the last write finish while the security-scoped URL is still open.
    exchange = nil
    settingsChanged = nil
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
    let next = SharedSettings(settings)
    if sync.enabled, next != sync.snapshot {
      sync.record(next)
      saveSync()
      exchange?.cancel()
      exchange = nil
      retrySettingsSync()
    }
    saveLocalSettings(in: defaults)
  }

  private func saveLocalSettings(in defaults: UserDefaults) {
    if let data = try? JSONEncoder().encode(settings) {
      defaults.set(data, forKey: settingsKey)
    }
  }

  private func saveSync() {
    if let data = try? JSONEncoder().encode(sync) {
      defaults.set(data, forKey: settingsKey + ".sync")
    }
  }

  func setSyncEnabled(_ enabled: Bool) {
    guard sync.enabled != enabled else { return }
    sync.enabled = enabled
    exchange?.cancel()
    exchange = nil
    syncFailed = false
    settingsWatcher = nil
    sync.snapshot = SharedSettings(settings)
    saveSync()
    if enabled { startSettingsSync() }
  }

  func restoreSettings() {
    guard let backup = sync.backup else { return }
    sync.backup = SharedSettings(settings)
    backup.apply(to: &settings)
    saveSync()
    persist(in: defaults)
    settingsChanged?()
  }

  func retrySettingsSync() {
    guard sync.enabled, watcher != nil else { return }
    guard exchange == nil else {
      refreshAgain = true
      return
    }
    refreshAgain = false
    exchange = Task { [self, replica = sync.replica, device = sync.device] in
      do {
        let result = try await replica.exchange(in: vault, device: device)
        guard !Task.isCancelled, watcher != nil else { return }
        self.syncFailed = false
        let previous = SharedSettings(self.settings)
        let next = result.snapshot
        if previous != next, previous != SharedSettings() || self.sync.replica != SettingsReplica()
        {
          self.sync.backup = previous
        }
        if self.sync.replica != result || self.sync.snapshot != next {
          self.sync.replica = result
          self.sync.snapshot = next
          self.saveSync()
        }
        if previous != next {
          next.apply(to: &self.settings)
          self.saveLocalSettings(in: defaults)
          self.settingsChanged?()
        }
      } catch {
        guard !Task.isCancelled, watcher != nil else { return }
        self.syncFailed = true
      }
      self.exchange = nil
      if self.refreshAgain { self.retrySettingsSync() }
    }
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
