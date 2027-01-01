import FolioCore
import FolioStrings
import Foundation

struct LibrarySnapshot: Sendable {
  var notes: [NoteSummary]
  var folders: [String]
  var unavailable: Int
  var attachments = AttachmentLookup()
  var otherFiles = [NoteSummary]()
  var relatedNotes = [String: [NoteSummary]]()

  init(notes: [NoteSummary] = [], folders: [String] = [], skipped: Int = 0) {
    self.notes = notes
    self.folders = folders
    unavailable = skipped + notes.lazy.filter(\.downloadRequired).count
  }

  mutating func updateRelatedNotes() {
    var related = [String: [NoteSummary]]()
    let attachmentLookup = attachments
    for note in notes where !note.attachments.isEmpty && !note.path.isOtherDocumentPath {
      var targets = Set<String>()
      for attachment in note.attachments {
        let name = NoteResolver.split(attachment).path
        guard name.isWebPagePath else { continue }
        let folder = note.folder
        let candidates = (folder.isEmpty ? [""] : [folder, ""]).compactMap {
          NoteResolver.relativePath(name, in: $0)
        }
        let path =
          candidates.lazy.compactMap { attachmentLookup.path(matching: $0) }.first
          ?? attachmentLookup.uniquePath(named: name)
        if let path { targets.insert(path) }
      }
      for path in targets { related[path, default: []].append(note) }
    }
    relatedNotes = related
  }
}

actor VaultBrowser {
  private let vault: Vault
  private var database: NoteIndex?
  private let cache: URL
  private let reader: SearchReader
  init(vault: Vault, cache: URL) {
    self.vault = vault
    self.cache = cache
    self.reader = SearchReader(vault: vault, cache: cache)
  }

  private func index() throws -> NoteIndex {
    if let database { return database }
    let db = try NoteIndex(vault: vault, directory: cache)
    database = db
    return db
  }

  func removeCache() async throws {
    await reader.close()
    database = nil
    if FileManager.default.fileExists(atPath: cache.path) {
      try FileManager.default.removeItem(at: cache)
    }
  }

  func cached() throws -> [NoteSummary] { try index().notes() }

  func refresh(_ progress: @escaping @Sendable (Int, Int, [NoteSummary]?) -> Void) throws
    -> LibrarySnapshot
  {
    let db = try index()
    try db.refresh(collectAttachments: true) { done, total in
      progress(done, total, done == 16 ? try? db.notes() : nil)
    }
    return try snapshot(db)
  }

  func update(_ document: VaultDocument) throws -> LibrarySnapshot {
    let db = try index()
    try db.update(document)
    return try snapshot(db)
  }

  func releaseUnusedPages() {
    database?.releaseUnusedPages()
  }

  private func snapshot(_ db: NoteIndex) throws -> LibrarySnapshot {
    var notes = try db.notes()
    if !db.otherFiles.isEmpty {
      notes.append(contentsOf: db.otherFiles)
      notes.sort { $0.modified == $1.modified ? $0.path < $1.path : $0.modified > $1.modified }
    }
    var library = LibrarySnapshot(notes: notes, folders: db.folders, skipped: db.skipped.count)
    library.attachments = db.attachments
    library.otherFiles = db.otherFiles
    library.updateRelatedNotes()
    return library
  }

  nonisolated func search(
    _ query: String, limit: Int, duringRefresh: Bool, fuzzy: Bool = true
  ) async throws
    -> [NoteSummary]
  {
    if duringRefresh { return try await reader.search(query, limit: limit, fuzzy: fuzzy) }
    return try await searchCurrentIndex(query, limit: limit, fuzzy: fuzzy)
  }

  private func searchCurrentIndex(_ query: String, limit: Int, fuzzy: Bool) throws -> [NoteSummary]
  {
    try Task.checkCancellation()
    return try index().search(query, limit: limit, fuzzy: fuzzy)
  }

  nonisolated func links(_ path: String) async throws -> NoteLinks { try await reader.links(path) }
  nonisolated func isLinkTarget(_ path: String) async throws -> Bool {
    try await reader.isLinkTarget(path)
  }
}

// A separate WAL reader can search committed batches while the writer scans the next folder.
private actor SearchReader {
  let vault: Vault
  let cache: URL
  private var db: NoteIndex?
  private var idleClose: Task<Void, Never>?
  init(vault: Vault, cache: URL) {
    self.vault = vault
    self.cache = cache
  }

  func close() {
    idleClose?.cancel()
    idleClose = nil
    db = nil
  }

  private func closeWhenIdle() {
    idleClose?.cancel()
    idleClose = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(3)) } catch { return }
      await self?.closeUnlessCancelled()
    }
  }

  private func closeUnlessCancelled() {
    if !Task.isCancelled { close() }
  }

  private func connection() throws -> NoteIndex {
    if let db { return db }
    let index = try NoteIndex(vault: vault, directory: cache)
    db = index
    return index
  }

  func search(_ query: String, limit: Int, fuzzy: Bool) throws -> [NoteSummary] {
    try Task.checkCancellation()
    let index = try connection()
    defer { closeWhenIdle() }
    return try index.search(query, limit: limit, fuzzy: fuzzy)
  }

  func links(_ path: String) throws -> NoteLinks {
    let index = try connection()
    defer { closeWhenIdle() }
    return try index.links(path)
  }

  func isLinkTarget(_ path: String) throws -> Bool {
    let index = try connection()
    defer { closeWhenIdle() }
    return try index.isLinkTarget(path)
  }
}

final class VaultPresenter: NSObject, NSFilePresenter, @unchecked Sendable {
  let presentedItemURL: URL?
  let presentedItemOperationQueue: OperationQueue
  private let notify: @Sendable () -> Void

  private let settingsChanged: @Sendable () -> Void

  init(
    root: URL, settingsChanged: @escaping @Sendable () -> Void,
    notify: @escaping @Sendable () -> Void
  ) {
    presentedItemURL = root
    self.notify = notify
    self.settingsChanged = settingsChanged
    presentedItemOperationQueue = OperationQueue()
    presentedItemOperationQueue.maxConcurrentOperationCount = 1
    super.init()
  }

  private func changed(_ url: URL) {
    if let root = presentedItemURL,
      url.pathComponents.dropFirst(root.pathComponents.count).first == ".folio"
    {
      settingsChanged()
    } else {
      notify()
    }
  }

  func presentedItemDidChange() {
    settingsChanged()
    notify()
  }
  func presentedSubitemDidAppear(at url: URL) { changed(url) }
  func presentedSubitemDidChange(at url: URL) { changed(url) }
  func presentedSubitem(at oldURL: URL, didMoveTo newURL: URL) {
    changed(oldURL)
    changed(newURL)
  }
  func accommodatePresentedSubitemDeletion(
    at url: URL, completionHandler: @escaping @Sendable (Error?) -> Void
  ) {
    changed(url)
    completionHandler(nil)
  }
}

struct VaultSettings: Codable {
  var pins: Set<String> = []
  var recent: [String] = []
  var currentFolder: String?
  var lastNote: String?
  var folderOptions: [String: LibraryOptions] = [:]
  var folderOrder: [String: [String]] = [:]
  var expandedFolders: Set<String> = []
  var tagsExpanded = false
  var displayName: String?
  var style: VaultStyle?
  var appearances: [String: FolderAppearance] = [:]
  var pagePreviews: [String: PagePreviewSize] = [:]
  var pageAccess: [String: PageAccess] = [:]
  var foldedHeadings: [String: Set<String>] = [:]

  private enum CodingKeys: String, CodingKey {
    case displayName, appearances, folderOrder, style
    case pins, recent, currentFolder, lastNote, folderOptions, expandedFolders, tagsExpanded,
      pageAccess, pagePreviews, foldedHeadings
  }
  init() {}
  init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    style = try values.decodeIfPresent(VaultStyle.self, forKey: .style)
    displayName = try values.decodeIfPresent(String.self, forKey: .displayName)
    appearances =
      try values.decodeIfPresent([String: FolderAppearance].self, forKey: .appearances) ?? [:]
    pins = try values.decodeIfPresent(Set<String>.self, forKey: .pins) ?? []
    recent = try values.decodeIfPresent([String].self, forKey: .recent) ?? []
    currentFolder = try values.decodeIfPresent(String.self, forKey: .currentFolder)
    lastNote = try values.decodeIfPresent(String.self, forKey: .lastNote)
    folderOptions =
      try values.decodeIfPresent([String: LibraryOptions].self, forKey: .folderOptions) ?? [:]
    folderOrder = try values.decodeIfPresent([String: [String]].self, forKey: .folderOrder) ?? [:]
    expandedFolders = try values.decodeIfPresent(Set<String>.self, forKey: .expandedFolders) ?? []
    tagsExpanded = try values.decodeIfPresent(Bool.self, forKey: .tagsExpanded) ?? false
    pagePreviews =
      try values.decodeIfPresent([String: PagePreviewSize].self, forKey: .pagePreviews) ?? [:]
    pageAccess = try values.decodeIfPresent([String: PageAccess].self, forKey: .pageAccess) ?? [:]
    foldedHeadings =
      try values.decodeIfPresent([String: Set<String>].self, forKey: .foldedHeadings) ?? [:]
  }
  func options(for scope: FolderScope) -> LibraryOptions {
    folderOptions[scope.settingsKey] ?? LibraryOptions()
  }
  mutating func setOptions(_ options: LibraryOptions, for scope: FolderScope) {
    folderOptions[scope.settingsKey] = options
  }

  mutating func visit(_ path: String) {
    recent.removeAll { $0 == path }
    recent.insert(path, at: 0)
    if recent.count > 50 { recent.removeLast(recent.count - 50) }
    lastNote = path
  }
}

enum FolderScope: Equatable, Hashable {
  case all, pinned
  case folder(String)
  /// Notes with all of these tags, or with any tag when there are none.
  case tags([String])
  var settingsKey: String {
    switch self {
    case .all: "all"
    case .pinned: "pinned"
    case .folder(let path): "folder:" + path
    case .tags: "tags"
    }
  }
  var title: String {
    switch self {
    case .all: L("All Notes")
    case .pinned: L("Pinned Notes")
    case .folder(let path): (path as NSString).lastPathComponent
    case .tags([]): L("All Tags")
    case .tags(let names): names.map { "#" + $0 }.joined(separator: " ")
    }
  }
  var path: String {
    if case .folder(let path) = self { return path }
    return ""
  }
  func contains(_ path: String, note: NoteSummary?, pins: Set<String>) -> Bool {
    switch self {
    case .all: true
    case .pinned: pins.contains(path)
    case .folder(let folder): path.hasPrefix(folder + "/")
    case .tags([]): note?.tags.isEmpty == false
    case .tags(let names): names.allSatisfy { note?.hasTag($0) == true }
    }
  }
}

struct NoteRows: RandomAccessCollection {
  private let storage: [NoteSummary]
  private let offsets: [Int]?

  init(_ notes: [NoteSummary], offsets: [Int]? = nil) {
    storage = notes
    self.offsets = offsets
  }

  var startIndex: Int { 0 }
  var endIndex: Int { offsets?.count ?? storage.count }
  subscript(position: Int) -> NoteSummary { storage[offsets?[position] ?? position] }
}

struct NoteSection: Identifiable {
  let id: String
  let notes: NoteRows

  init(id: String, notes: [NoteSummary]) {
    self.id = id
    self.notes = NoteRows(notes)
  }

  init(id: String, storage: [NoteSummary], offsets: [Int]) {
    self.id = id
    notes = NoteRows(storage, offsets: offsets)
  }
}

struct NoteLookup {
  private let notes: [NoteSummary]
  private let offsets: [String: Int]
  var count: Int { offsets.count }

  init(_ notes: [NoteSummary]) {
    self.notes = notes
    var offsets: [String: Int] = [:]
    offsets.reserveCapacity(notes.count)
    for (index, note) in notes.enumerated() { offsets[note.path] = index }
    self.offsets = offsets
  }

  subscript(path: String) -> NoteSummary? { offsets[path].map { notes[$0] } }
}

struct BrowserRows {
  var sections: [NoteSection] = []
  var folderCounts: [String: Int] = [:]
  var all: NoteLookup
  var pinnedCount = 0
  let tags: [(name: String, count: Int)]

  init(
    snapshot: LibrarySnapshot, filter: FolderScope, pins: Set<String>,
    options: LibraryOptions = LibraryOptions(), now: Date = Date(), calendar: Calendar = .current
  ) {
    all = NoteLookup(snapshot.notes)
    tags = NoteSummary.tagCounts(snapshot.notes)
    var selected: [Int] = []
    if filter == .all { selected.reserveCapacity(snapshot.notes.count) }
    for (index, note) in snapshot.notes.enumerated() {
      countAncestors(of: note.folder, in: &folderCounts)
      if pins.contains(note.path) { pinnedCount += 1 }
      if filter.contains(note.path, note: note, pins: pins) { selected.append(index) }
    }
    selected.sort { left, right in
      let a = snapshot.notes[left]
      let b = snapshot.notes[right]
      let comparison: ComparisonResult
      switch options.sort {
      case .automatic, .modified: comparison = a.modified.compare(b.modified)
      case .created: comparison = a.created.compare(b.created)
      case .title: comparison = a.title.localizedStandardCompare(b.title)
      }
      if comparison == .orderedSame { return a.path < b.path }
      return options.ascending ? comparison == .orderedAscending : comparison == .orderedDescending
    }
    let pinned = selected.filter { pins.contains(snapshot.notes[$0].path) }
    if !pinned.isEmpty {
      sections.append(NoteSection(id: L("Pinned"), storage: snapshot.notes, offsets: pinned))
    }
    let unpinned = selected.filter { !pins.contains(snapshot.notes[$0].path) }
    let grouped =
      options.grouping == .on || (options.grouping == .automatic && options.sort != .title)
    guard grouped else {
      if !unpinned.isEmpty {
        sections.append(NoteSection(id: "", storage: snapshot.notes, offsets: unpinned))
      }
      return
    }
    let today = calendar.startOfDay(for: now)
    let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
    let week = calendar.date(byAdding: .day, value: -7, to: today) ?? today
    let month = calendar.date(byAdding: .day, value: -30, to: today) ?? today
    let style = Date.FormatStyle(
      locale: Language.locale, calendar: calendar, timeZone: calendar.timeZone)
    var groups: [(String, [Int])] = []
    for offset in unpinned {
      let note = snapshot.notes[offset]
      let date = options.sort == .created ? note.created : note.modified
      let label: String
      if date >= today {
        label = L("Today")
      } else if date >= yesterday {
        label = L("Yesterday")
      } else if date >= week {
        label = L("Previous 7 Days")
      } else if date >= month {
        label = L("Previous 30 Days")
      } else {
        let components = calendar.dateComponents([.year, .month], from: date)
        let currentYear = calendar.component(.year, from: now)
        if components.year == currentYear {
          label = date.formatted(style.month(.wide))
        } else {
          label = date.formatted(style.year())
        }
      }
      if let index = groups.firstIndex(where: { $0.0 == label }) {
        groups[index].1.append(offset)
      } else {
        groups.append((label, [offset]))
      }
    }
    sections += groups.map { NoteSection(id: $0.0, storage: snapshot.notes, offsets: $0.1) }
  }
}
