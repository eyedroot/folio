import AppKit
import Darwin
import FolioCore
import FolioEditor
import FolioPanels
import FolioStrings
import Observation

struct ReadingHeader {
  let documentID: String
  let title: String
  let edge: CGFloat
}

struct ReadingSnapshot {
  let documentID: String
  let text: String
  let document: ReadingDocument
}

enum SearchMode: String, Identifiable {
  case quick, recent, vault, folders
  var id: String { rawValue }
  var title: String {
    switch self {
    case .quick: L("Find Note")
    case .recent: L("Recent Notes")
    case .vault: L("Search Vault")
    case .folders: L("Find Folder")
    }
  }
}

struct ReadOnlyPreview: Identifiable {
  let id = UUID()
  let path: String
  let text: String
}

struct HistoryRequest: Identifiable {
  let id: String
  let path: String
  let session: NoteSession
}

struct LinkChoice: Identifiable {
  let id = UUID()
  let target: String
  let paths: [String]
}

@MainActor @Observable
final class Workspace {
  let preferences: Preferences
  let editor = EditorController()
  let support: URL
  let history: NoteHistory
  let isolated: Bool
  let updates: Updates
  @ObservationIgnored var pageOffset: CGFloat = 0
  @ObservationIgnored var carriedOffset: CGFloat?
  private(set) var session: NoteSession?
  private enum OtherDocument {
    case spreadsheet(SpreadsheetSession)
    case page(WebPage)
  }
  /// Shown in place of the note in `session`. Only one can be open.
  private var otherDocument: OtherDocument?
  var spreadsheet: SpreadsheetSession? {
    if case .spreadsheet(let sheet) = otherDocument { sheet } else { nil }
  }
  var page: WebPage? { if case .page(let page) = otherDocument { page } else { nil } }
  var showWorkbookName = false
  private(set) var browser: VaultBrowser?
  private(set) var snapshot = LibrarySnapshot()
  private(set) var rows = BrowserRows(snapshot: LibrarySnapshot(), filter: .all, pins: [])
  private(set) var filter: FolderScope = .all
  private(set) var state = VaultSettings()
  private(set) var switching = false
  private(set) var indexing = false
  private(set) var progress: String?
  var notice: String?
  var focusMode = false
  private(set) var mode = DocumentMode.reading
  private(set) var visual: VisualEditing?
  var reading: Bool { mode == .reading }
  var fragment: String?
  var readingHeader: ReadingHeader?
  var readingSnapshot: ReadingSnapshot?
  var search: SearchMode? {
    didSet {
      if search == nil, oldValue != nil { releaseWhenIdle() }
    }
  }
  var linkChoice: LinkChoice?
  var readOnlyPreview: ReadOnlyPreview?
  var showComparison = false
  var showLinks = false
  var historyRequest: HistoryRequest?
  var gallery: ImageGallery? {
    didSet { if gallery == nil, oldValue != nil { releaseWhenIdle() } }
  }
  var newFolder = false
  var confirmDiscard = false
  var confirmForget = false
  @ObservationIgnored var openSettings: () -> Void = {}
  @ObservationIgnored weak var mainWindow: NSWindow?
  @ObservationIgnored private var access: URL?
  @ObservationIgnored private var watcher: VaultPresenter?
  @ObservationIgnored private var refreshTask: Task<Void, Never>?
  @ObservationIgnored private var releaseTask: Task<Void, Never>?
  @ObservationIgnored private var changeTask: Task<Void, Never>?
  @ObservationIgnored private var refreshRequested = false
  @ObservationIgnored private var libraryKey = ""
  @ObservationIgnored private var landing = false
  /// While the user walks through the list, an opened spreadsheet leaves the arrow keys to it.
  @ObservationIgnored var browsingList = false
  @ObservationIgnored private var listTarget: String?
  @ObservationIgnored private var listTask: Task<Void, Never>?

  init(
    preferences: Preferences,
    support: URL = URL.applicationSupportDirectory.appending(path: "Folio"), isolated: Bool = false
  ) {
    self.preferences = preferences
    self.support = support
    history = NoteHistory(directory: support.appending(path: "History"))
    self.isolated = isolated
    updates = Updates(defaults: preferences.defaults)
  }

  var vault: Vault? { session?.vault }
  var current: String? { spreadsheet?.path ?? page?.path ?? session?.path }
  var name: String { vault?.root.lastPathComponent ?? "Folio" }
  var recents: [NoteSummary] {
    state.recent.filter { $0 != current }.compactMap { rows.all[$0] }
  }

  func restore() async {
    guard let data = preferences.defaults.data(forKey: "lastBookmark") else { return }
    var stale = false
    do {
      let url = try URL(
        resolvingBookmarkData: data, options: [.withoutUI, .withSecurityScope],
        relativeTo: nil, bookmarkDataIsStale: &stale)
      await connect(url)
    } catch {
      notice = L("The previous vault cannot be accessed. Choose the folder again.")
    }
  }

  private let filePicker = FilePicker()

  func chooseVault() {
    Task {
      do {
        if let url = try await filePicker.choose(.vault) { await connect(url) }
      } catch {
        notice = L("The vault cannot be opened. Choose the folder again.")
      }
    }
  }

  func chooseNewVault() {
    Task {
      do {
        if let url = try await filePicker.choose(.newVault) { await start(url) }
      } catch CocoaError.fileWriteFileExists {
        notice = L(
          "A folder with this name already exists and was not changed. Choose another name, or open the folder as a vault."
        )
      } catch {
        notice = L("The vault could not be created. Choose another location.")
      }
    }
  }

  /// Opens a new vault with an empty note to write in. The note becomes a file once it has text.
  func start(_ url: URL) async {
    await connect(url)
    guard vault?.root.resolvingSymlinksInPath() == url.resolvingSymlinksInPath() else { return }
    await newNote()
  }

  func chooseFile() {
    Task {
      do {
        guard let url = try await filePicker.choose(.note, directory: vault?.root) else { return }
        let file = url.resolvingSymlinksInPath()
        if let root = vault?.root.path, file.path.hasPrefix(root + "/") {
          await select(String(file.path.dropFirst(root.count + 1)))
          return
        }
        let alert = NSAlert()
        alert.messageText = L("Open the folder with this file as a vault?")
        alert.informativeText = L(
          "The list shows the Markdown notes, Excel workbooks and HTML files in this folder.")
        alert.addButton(withTitle: L("Choose Folder"))
        alert.addButton(withTitle: L("Cancel"))
        guard let mainWindow, mainWindow.attachedSheet == nil,
          await alert.beginSheetModal(for: mainWindow) == .alertFirstButtonReturn,
          let root = try await filePicker.choose(
            .parentFolder, directory: file.deletingLastPathComponent())
        else { return }
        let prefix = root.resolvingSymlinksInPath().path + "/"
        guard file.path.hasPrefix(prefix) else {
          notice = L("Choose a folder that contains the file.")
          return
        }
        await connect(root, preferred: String(file.path.dropFirst(prefix.count)))
      } catch {
        notice = L("The note cannot be opened. Choose the file or folder again.")
      }
    }
  }

  @discardableResult
  func flush() async -> Bool {
    if let spreadsheet {
      if let field = mainWindow?.firstResponder as? NSTextView { field.unmarkText() }
      return await spreadsheet.flush()
    }
    visual?.controller.commitComposition()
    editor.commitComposition()
    guard let session else { return true }
    let ok = await session.flush()
    if !ok { showComparison = true }
    return ok
  }

  func showHistory() async {
    guard !switching, page == nil, let session, let path = current else { return }
    let id = spreadsheet?.id ?? session.documentID
    guard await flush(), self.session === session, current == path,
      (spreadsheet?.id ?? session.documentID) == id, !switching
    else { return }
    historyRequest = HistoryRequest(id: id, path: path, session: session)
  }

  func restoreRevision(_ entry: NoteHistory.Entry, documentID: String) async throws {
    guard !switching, let session, (spreadsheet?.id ?? session.documentID) == documentID,
      let trusted = historyRequest, trusted.id == documentID, trusted.path == current,
      trusted.session === session
    else { throw VaultError.conflict }
    switching = true
    defer { switching = false }
    if let spreadsheet {
      try await spreadsheet.restore(entry, from: history)
      return
    }
    try await session.restore(entry, from: history)
    guard self.session === session else { return }
    readingSnapshot = nil
    readingHeader = nil
    setMode(.reading)
  }

  func connect(_ url: URL, preferred: String? = nil) async {
    guard !switching else { return }
    switching = true
    defer { switching = false }
    guard await flush() else { return }
    let scoped = url.startAccessingSecurityScopedResource()
    do {
      let root = try Vault(root: url, history: history)
      guard root.root.path != "/", root.root != FileManager.default.homeDirectoryForCurrentUser
      else {
        throw VaultError.invalidPath
      }
      let next = NoteSession(vault: root, recoveryDirectory: support.appending(path: "Recovery"))
      let recovered = try await next.recoverIfNeeded()
      tearDown()
      if scoped { access = url }
      let cache =
        isolated
        ? support.appending(path: "Index/\(root.identifier)") : NoteIndex.directory(for: root)
      let index = VaultBrowser(vault: root, cache: cache)
      browser = index
      session = next
      libraryKey = "vault." + root.identifier
      state =
        preferences.defaults.data(forKey: libraryKey).flatMap {
          try? JSONDecoder().decode(VaultSettings.self, from: $0)
        } ?? VaultSettings()
      if let preferred {
        state.lastNote = preferred
        state.currentFolder = nil
      }
      filter = state.currentFolder.map(FolderScope.folder) ?? .all
      revealAncestors(of: filter.path)
      next.didSave = { [weak self] doc in self?.saved(doc) }
      if !isolated {
        do {
          let data = try url.bookmarkData(
            options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
          preferences.defaults.set(data, forKey: "lastBookmark")
        } catch {
          preferences.defaults.removeObject(forKey: "lastBookmark")
          notice = L("The vault is open, but you will have to choose it again next time.")
        }
      }
      let presenter = VaultPresenter(root: root.root) { [weak self] in
        Task { @MainActor in self?.scheduleRefresh() }
      }
      watcher = presenter
      NSFileCoordinator.addFilePresenter(presenter)
      landing = !recovered
      if recovered {
        setMode(.source)
        showComparison = true
      }
      if state.lastNote?.isOtherDocumentPath != true, let cached = try? await index.cached(),
        !cached.isEmpty
      {
        apply(
          LibrarySnapshot(
            notes: cached, folders: Array(Set(cached.map(\.folder).filter { !$0.isEmpty })).sorted()
          ))
      }
      refresh()
    } catch {
      if scoped { url.stopAccessingSecurityScopedResource() }
      notice = message(for: error)
    }
  }

  func disconnect(forget: Bool = false) async {
    guard !switching, let browser else { return }
    switching = true
    defer { switching = false }
    guard await flush() else { return }
    let key = libraryKey
    tearDown()
    preferences.defaults.removeObject(forKey: "lastBookmark")
    if forget {
      preferences.defaults.removeObject(forKey: key)
      do { try await browser.removeCache() } catch {
        notice = L("Could not erase the search index.") + " " + message(for: error)
      }
    }
  }

  func tearDown() {
    filePicker.cancel()
    historyRequest = nil
    otherDocument = nil
    showWorkbookName = false
    MermaidRenderer.shared.clear()
    if let watcher { NSFileCoordinator.removeFilePresenter(watcher) }
    watcher = nil
    releaseTask?.cancel()
    changeTask?.cancel()
    refreshTask?.cancel()
    refreshRequested = false
    indexing = false
    progress = nil
    session?.waitForRecovery()
    session = nil
    browser = nil
    access?.stopAccessingSecurityScopedResource()
    access = nil
    filter = .all
    state = VaultSettings()
    focusMode = false
    mode = .reading
    readingSnapshot = nil
    readingHeader = nil
    visual = nil
    fragment = nil
    landing = false
    snapshot = LibrarySnapshot()
    makeRows()
  }

  func scheduleRefresh() {
    guard browser != nil else { return }
    changeTask?.cancel()
    changeTask = Task { [weak self] in
      do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
      self?.refresh()
    }
  }

  func refresh() {
    guard let browser else { return }
    if indexing {
      refreshRequested = true
      return
    }
    indexing = true
    refreshTask = Task { [weak self] in
      guard let self else { return }
      do {
        if otherDocument == nil && !editor.isComposing && visual?.controller.isComposing != true {
          await session?.checkForExternalChange()
          if let session, mode == .visual && visual?.id != session.documentID {
            visual = VisualEditing(session: session)
          }
        }
        let library = try await browser.refresh { [weak self] done, total, first in
          Task { @MainActor in
            guard let self, self.browser === browser, self.indexing else { return }
            self.progress = "\(done) / \(total)"
            if let first, self.snapshot.notes.isEmpty,
              self.state.lastNote?.isOtherDocumentPath != true
            {
              self.apply(LibrarySnapshot(notes: first))
            }
          }
        }
        guard self.browser === browser else { return }
        if case .folder(let path) = filter, !library.folders.contains(path) { filter = .all }
        apply(library)
        if let spreadsheet, let file = rows.all[spreadsheet.path], !file.downloadRequired {
          await spreadsheet.reloadIfNeeded(modified: file.modified)
        }
        if let page, let file = rows.all[page.path] { page.update(modified: file.modified) }
      } catch is CancellationError { return } catch {
        if self.browser === browser { notice = message(for: error) }
      }
      guard self.browser === browser else { return }
      progress = nil
      indexing = false
      if refreshRequested {
        refreshRequested = false
        refresh()
      }
    }
  }

  private func releaseWhenIdle() {
    releaseTask?.cancel()
    releaseTask = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(6)) } catch { return }
      guard let self, !indexing, !switching, session?.dirty != true else { return }
      await browser?.releaseUnusedPages()
      guard !Task.isCancelled else { return }
      // Return unused allocator pages after bursts of work, leaving the visible notes intact.
      await Task.detached(priority: .utility) { _ = malloc_zone_pressure_relief(nil, 0) }.value
    }
  }

  private func apply(_ library: LibrarySnapshot) {
    snapshot = library
    releaseWhenIdle()
    makeRows()
    guard landing, !library.notes.isEmpty, otherDocument == nil, session?.isOpen == false else {
      return
    }
    let path =
      state.lastNote.flatMap { rows.all[$0]?.path } ?? rows.sections.first?.notes.first?.path
    guard let path else { return }
    landing = false
    Task { await select(path, auto: true) }
  }

  func setLibraryOptions(_ options: LibraryOptions) {
    state.setOptions(options, for: filter)
    persist()
    makeRows()
  }

  func toggleFolderExpansion(_ path: String) {
    if state.expandedFolders.remove(path) == nil { state.expandedFolders.insert(path) }
    persist()
  }

  private func revealAncestors(of path: String) {
    var folder = (path as NSString).deletingLastPathComponent
    while !folder.isEmpty {
      state.expandedFolders.insert(folder)
      folder = (folder as NSString).deletingLastPathComponent
    }
  }

  private func makeRows() {
    rows = BrowserRows(
      snapshot: snapshot, filter: filter, pins: state.pins, options: state.options(for: filter))
  }
  private func persist() {
    preferences.defaults.set(try? JSONEncoder().encode(state), forKey: libraryKey)
  }

  private func saved(_ document: VaultDocument) {
    guard let browser else { return }
    state.visit(document.path)
    persist()
    Task {
      do {
        let updated = try await browser.update(document)
        guard self.browser === browser else { return }
        apply(updated)
      } catch { notice = L("Saved, but the index was not updated.") + " " + message(for: error) }
    }
  }

  /// What `togglePin` does to the file now.
  func pinTitle(_ path: String) -> String {
    state.pins.contains(path)
      ? L("Unpin")
      : path.isWorkbookPath
        ? L("Pin Spreadsheet") : path.isWebPagePath ? L("Pin Web Page") : L("Pin Note")
  }

  func togglePin(_ path: String) {
    if state.pins.remove(path) == nil { state.pins.insert(path) }
    persist()
    makeRows()
  }

  func selectScope(_ scope: FolderScope) async {
    guard !switching else { return }
    switching = true
    let ready = await flush()
    switching = false
    guard ready else { return }
    landing = false
    filter = scope
    revealAncestors(of: scope.path)
    state.currentFolder = scope.path.isEmpty ? nil : scope.path
    persist()
    makeRows()
    if let current, shows(current) { return }
    if let path = rows.sections.first?.notes.first?.path {
      await select(path)
    } else {
      otherDocument = nil
      session?.close()
      setMode(.reading)
    }
  }

  private func shows(_ path: String) -> Bool {
    filter.contains(path, note: rows.all[path], pins: state.pins)
  }

  /// Shows the notes with a tag. With `extending`, adds it to or takes it from the shown tags.
  func selectTag(_ name: String, extending: Bool = false) {
    let name = rows.tags.first { $0.name.lowercased() == name.lowercased() }?.name ?? name
    var names = [name]
    if extending, case .tags(let shown) = filter {
      let rest = shown.filter { $0.lowercased() != name.lowercased() }
      names = rest.count == shown.count ? shown + [name] : rest
    }
    Task { await selectScope(names.isEmpty ? .all : .tags(names)) }
  }

  /// The sections the list column shows, in order.
  var visibleSections: [NoteSection] {
    guard state.options(for: filter).layout == .attachments else { return rows.sections }
    return rows.sections.compactMap { section in
      let attached = section.notes.filter { !$0.attachments.isEmpty }
      return attached.isEmpty ? nil : NoteSection(id: section.id, notes: attached)
    }
  }

  func selectFromList(_ path: String) {
    mainWindow?.makeFirstResponder(nil)
    listTarget = path
    guard listTask == nil else { return }
    // A key held down asks for rows faster than they open, so only the latest one counts.
    listTask = Task {
      while let target = listTarget {
        listTarget = nil
        browsingList = true
        await select(target)
        browsingList = false
      }
      listTask = nil
    }
  }

  func moveListSelection(_ delta: Int) {
    let paths = visibleSections.flatMap { $0.notes.map(\.path) }
    guard !paths.isEmpty else { return }
    guard let from = listTarget ?? current, let index = paths.firstIndex(of: from) else {
      selectFromList(delta > 0 ? paths[0] : paths[paths.count - 1])
      return
    }
    let next = min(paths.count - 1, max(0, index + delta))
    if next != index { selectFromList(paths[next]) }
  }

  func select(_ path: String, fragment: String? = nil, auto: Bool = false) async {
    guard !switching, let session else { return }
    landing = false
    search = nil
    switching = true
    defer { switching = false }
    guard await flush() else { return }
    if path.isWorkbookPath {
      if spreadsheet?.path == path { return }
      do {
        let workbook = try await SpreadsheetSession.open(vault: session.vault, path: path)
        guard self.session === session else { return }
        workbook.focusesOnOpen = !browsingList
        showWorkbook(workbook)
      } catch VaultError.downloadRequired {
        if !auto {
          do {
            try session.vault.requestDownload(path)
            notice = L(
              "iCloud Drive is downloading the document. Choose it again when that is done.")
          } catch { notice = message(for: error) }
        }
      } catch { notice = message(for: error) }
      return
    }
    if path.isWebPagePath {
      if page?.path != path { await openPage(path, vault: session.vault, auto: auto) }
      return
    }
    if current != path || session.issue != nil {
      let vault = session.vault
      do {
        let mode = fragment == nil ? preferences.defaultMode : .reading
        let (document, parsed, visual) = try await Task.detached(priority: .userInitiated) {
          let document = try vault.read(path)
          return (
            document, mode == .reading ? ReadingDocument(document.text) : nil,
            mode == .visual ? VisualDocument(document.text) : nil
          )
        }.value
        guard self.session === session else { return }
        if !shows(path) {
          filter = .all
          state.currentFolder = nil
          makeRows()
        }
        otherDocument = nil
        session.open(document)
        setMode(mode, parsed: visual, takesFocus: false)
        readingHeader = nil
        readingSnapshot = parsed.map {
          ReadingSnapshot(documentID: session.documentID, text: document.text, document: $0)
        }
        state.visit(path)
        persist()
      } catch VaultError.unsupportedEncoding {
        do {
          let preview = try await Task.detached { try vault.readOnlyPreview(path) }.value
          readOnlyPreview = ReadOnlyPreview(path: path, text: preview)
        } catch { notice = message(for: error) }
        return
      } catch VaultError.downloadRequired {
        if auto { return }
        do {
          try vault.requestDownload(path)
          notice = L("iCloud Drive is downloading the document. Choose it again when that is done.")
        } catch { notice = message(for: error) }
        return
      } catch {
        if !auto { notice = message(for: error) }
        return
      }
    }
    if let fragment {
      setMode(.reading)
      self.fragment = fragment
    }
  }

  private func openPage(_ path: String, vault: Vault, auto: Bool) async {
    do {
      let page = try await Task.detached { try WebPage.Source(vault: vault, path: path) }.value
      guard session?.vault.identifier == vault.identifier else { return }
      session?.close()
      setMode(.reading)
      readingSnapshot = nil
      readingHeader = nil
      otherDocument = .page(WebPage(page, access: state.pageAccess[path] ?? PageAccess()))
      // An attached page can be opened from a link without being in any list.
      if rows.all[path] != nil, !shows(path) {
        filter = .all
        state.currentFolder = nil
        makeRows()
      }
      state.visit(path)
      persist()
      releaseWhenIdle()
    } catch VaultError.downloadRequired {
      if auto { return }
      do {
        try vault.requestDownload(path)
        notice = L("iCloud Drive is downloading the document. Choose it again when that is done.")
      } catch { notice = message(for: error) }
    } catch { if !auto { notice = message(for: error) } }
  }

  func setPageAccess(_ access: PageAccess) {
    guard let page else { return }
    page.access = access
    state.pageAccess[page.path] = access == PageAccess() ? nil : access
    persist()
  }

  func newNote() async {
    guard !switching else { return }
    guard let session else {
      chooseVault()
      return
    }
    switching = true
    defer { switching = false }
    guard await flush() else { return }
    landing = false
    if filter.path.isEmpty, filter != .all {
      filter = .all
      makeRows()
    }
    otherDocument = nil
    session.new(in: filter.path)
    setMode(.visual)
    if let first = visual?.document.blocks.first { visual?.focus(first.id) }
  }

  func createWorkbook(named name: String) async {
    guard !switching, let session else { return }
    let file = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let stem = file.lowercased().hasSuffix(".xlsx") ? String(file.dropLast(5)) : file
    guard !stem.isEmpty, stem.utf8.count < 245, !stem.hasPrefix("."), !stem.hasPrefix("~$"),
      stem.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\:").union(.controlCharacters))
        == nil
    else {
      notice = L("Enter a valid workbook name.")
      return
    }
    let path = (filter.path.isEmpty ? "" : filter.path + "/") + stem + ".xlsx"
    switching = true
    defer { switching = false }
    guard await flush() else { return }
    do {
      let sheet = try await SpreadsheetSession.create(vault: session.vault, path: path)
      guard self.session === session else { return }
      showWorkbook(sheet)
      refresh()
    } catch { notice = message(for: error) }
  }

  private func showWorkbook(_ sheet: SpreadsheetSession) {
    landing = false
    session?.close()
    setMode(.reading)
    readingSnapshot = nil
    readingHeader = nil
    otherDocument = .spreadsheet(sheet)
    if !shows(sheet.path) {
      filter = .all
      state.currentFolder = nil
      makeRows()
    }
    sheet.didSave = { [weak self] _ in self?.scheduleRefresh() }
    state.visit(sheet.path)
    persist()
    releaseWhenIdle()
  }

  func recoverWorkbook(asCopy: Bool) async {
    guard let spreadsheet, !switching else { return }
    switching = true
    defer { switching = false }
    do {
      let recovered =
        try await
        (asCopy
        ? spreadsheet.saveAsCopy()
        : SpreadsheetSession.open(vault: spreadsheet.vault, path: spreadsheet.path))
      guard self.spreadsheet === spreadsheet else { return }
      showWorkbook(recovered)
      refresh()
    } catch { notice = message(for: error) }
  }

  func addFolder(_ name: String) async {
    guard let vault, !name.isEmpty, !name.contains("/"), !name.contains(":") else {
      notice = L("Enter a valid folder name.")
      return
    }
    let path = filter.path.isEmpty ? name : filter.path + "/" + name
    do {
      try await Task.detached { try vault.createFolder(path) }.value
      await selectScope(.folder(path))
      refresh()
    } catch { notice = message(for: error) }
  }

  func follow(_ target: String) {
    guard let vault else { return }
    if target.hasPrefix(NoteOutline.tagScheme) {
      return selectTag(String(target.dropFirst(NoteOutline.tagScheme.count)))
    }
    if let url = URL(string: target), let scheme = url.scheme?.lowercased(),
      ["https", "http", "mailto"].contains(scheme)
    {
      NSWorkspace.shared.open(url)
      return
    }
    let from = current ?? ""
    let (name, fragment) = NoteResolver.split(target)
    if name.isOtherDocumentPath, let url = attachmentURL(name: name, from: from, vault: vault) {
      let prefix = vault.root.path + "/"
      guard url.path.hasPrefix(prefix) else { return }
      let path = String(url.path.dropFirst(prefix.count)).precomposedStringWithCanonicalMapping
      Task { await select(path) }
      return
    }
    let options = NoteResolver(snapshot.notes).resolve(target, from: from)
    if options.count == 1 {
      Task { await select(options[0], fragment: fragment) }
    } else if options.count > 1 {
      linkChoice = LinkChoice(target: target, paths: options)
    } else if let url = attachmentURL(name: name, from: from, vault: vault) {
      if Self.imageTypes.contains(url.pathExtension.lowercased()) {
        showImage(url)
      } else {
        NSWorkspace.shared.activateFileViewerSelecting([url])
      }
    } else {
      notice = L("The linked note or attachment was not found.")
    }
  }

  static let imageTypes = NoteAttachment.imageTypes

  /// Opens an image together with the other images of the note it belongs to.
  func showImage(_ url: URL, in path: String? = nil) {
    var urls = [URL]()
    if let vault, let source = path ?? session?.path {
      for name in rows.all[source]?.attachments ?? [] {
        let file = NoteResolver.split(name).path
        guard Self.imageTypes.contains((file as NSString).pathExtension.lowercased()),
          let image = attachmentURL(name: file, from: source, vault: vault), !urls.contains(image)
        else { continue }
        urls.append(image)
      }
    }
    gallery = ImageGallery(urls: urls, showing: url)
  }

  func attachmentURL(name: String, from source: String, vault: Vault) -> URL? {
    for origin in [source, ""] {
      guard let relative = NoteResolver.relativePath(name, from: origin),
        let url = try? vault.validateAttachmentPath(relative),
        (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
      else { continue }
      return url
    }
    guard let match = snapshot.attachments.uniquePath(named: name),
      let url = try? vault.validateAttachmentPath(match),
      (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
    else { return nil }
    return url
  }

  func attach() {
    guard let session, session.isOpen, !reading else { return }
    let id = session.documentID
    Task {
      do {
        guard let url = try await filePicker.choose(.attachment), self.session === session else {
          return
        }
        await acceptAttachments([NSItemProvider(object: url as NSURL)], documentID: id)
      } catch { notice = message(for: error) }
    }
  }

  func toggleTask(atLine line: Int) {
    guard reading, !switching, let session, session.isOpen, line > 0,
      let snapshot = readingSnapshot, snapshot.documentID == session.documentID,
      snapshot.text.utf8.elementsEqual(session.text.utf8),
      snapshot.document.records.contains(where: {
        if case .list(_, .some, let origin, _, _) = $0.block { return origin == line }
        return false
      })
    else { return }
    let source = session.text as NSString
    var location = 0
    for _ in 1..<line {
      guard location < source.length else { return }
      location = NSMaxRange(source.lineRange(for: NSRange(location: location, length: 0)))
    }
    guard location < source.length else { return }
    let range = source.lineRange(for: NSRange(location: location, length: 0))
    let pattern = #"^[ \t]*(?:[-+*]|[0-9]+[.)])[ \t]+\[([ xX])\]"#
    guard let regex = try? NSRegularExpression(pattern: pattern, options: .anchorsMatchLines),
      let match = regex.firstMatch(in: session.text, range: range)
    else { return }
    let state = match.range(at: 1)
    session.edit(
      source.replacingCharacters(in: state, with: source.substring(with: state) == " " ? "x" : " "))
  }

  func setMode(
    _ next: DocumentMode, at block: Int? = nil, parsed: VisualDocument? = nil,
    takesFocus: Bool = true
  ) {
    editor.commitComposition()
    visual?.controller.commitComposition()
    if next != .visual { visual = nil }
    fragment = nil
    // Reading and visual editing have the same layout, so switching keeps the place.
    carriedOffset =
      takesFocus && block == nil && mode != next && mode != .source && next != .source
      ? pageOffset : nil
    if mode != next { releaseWhenIdle() }
    mode = next
    if next != .reading {
      readingSnapshot = nil
      readingHeader = nil
    }
    guard let session, session.isOpen else { return }
    if next == .visual {
      if visual?.id != session.documentID {
        visual = VisualEditing(session: session, document: parsed)
      }
      if let block { visual?.focus(block) }
    } else if next == .source, takesFocus {
      Task { @MainActor in
        await Task.yield()
        if self.mode == .source { self.editor.focus() }
      }
    }
  }

  func performEditor(_ edit: EditorAction) {
    switch edit {
    case .find, .findNext, .findPrevious:
      if mode != .source {
        setMode(.source)
        Task { @MainActor in
          try? await Task.sleep(for: .milliseconds(50))
          guard self.mode == .source else { return }
          self.editor.focus()
          self.editor.perform(edit)
        }
      } else {
        editor.perform(edit)
      }
    default:
      if mode == .reading {
        setMode(.visual)
        return
      }
      if let visual {
        visual.perform(edit)
      } else {
        editor.focus()
        editor.perform(edit)
      }
    }
  }

  func perform(_ action: FolioAction) {
    switch action {
    case .preferences: openSettings()
    case .openVault: chooseVault()
    case .newVault: chooseNewVault()
    case .openNote: chooseFile()
    case .newNote: Task { await newNote() }
    case .newWorkbook:
      if vault == nil { chooseVault() } else { showWorkbookName = true }
    case .save: Task { await flush() }
    case .history: Task { await showHistory() }
    case .pin: if let current { togglePin(current) }
    case .quick: search = .quick
    case .recent: search = .recent
    case .vaultSearch: search = .vault
    case .folderSearch: search = .folders
    case .folders:
      if focusMode {
        focusMode = false
        preferences.showFolders = true
      } else {
        preferences.showFolders.toggle()
      }
    case .focus: focusMode.toggle()
    case .preview: setMode(reading ? .visual : .reading)
    case .source: setMode(mode == .source ? .visual : .source)
    default:
      if let spreadsheet {
        if action == .bold { spreadsheet.toggleBold() }
        if action == .italic { spreadsheet.toggleItalic() }
      } else if let edit = action.editorAction {
        performEditor(edit)
      }
    }
  }
}
