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
  @ObservationIgnored weak var libraryOwner: Workspace?
  var isNoteWindow = false
  var noteWindows: [NoteEditorWindow] = []
  var rightPane: Workspace?
  var rightFocused = false
  var draggingNote: String?
  var draggingTab: TabDrag?
  var openingAuxiliary = false
  var tabs = [DocumentTab()]
  var tabIndex = 0
  var changingTabs = false
  @ObservationIgnored var pendingSourceSelection: NSRange?
  let preferences: Preferences
  let successToast = SuccessToast()
  @ObservationIgnored var trashFile: DocumentChanges.Trash = { vault, file in try vault.trash(file)
  }
  let editor = EditorController()
  let support: URL
  let history: NoteHistory
  let isolated: Bool
  let updates: Updates
  @ObservationIgnored var pageOffset: CGFloat = 0
  @ObservationIgnored var carriedOffset: CGFloat?
  @ObservationIgnored private var sourceFocusID: String?
  private(set) var session: NoteSession?
  private enum OtherDocument {
    case spreadsheet(SpreadsheetSession)
    case page(WebPage)
    case preview(DocumentPreview)
  }
  /// Shown in place of the note in `session`. Only one can be open.
  private var otherDocument: OtherDocument?
  var spreadsheet: SpreadsheetSession? {
    if case .spreadsheet(let sheet) = otherDocument { sheet } else { nil }
  }
  var page: WebPage? { if case .page(let page) = otherDocument { page } else { nil } }
  var preview: DocumentPreview? {
    if case .preview(let preview) = otherDocument { preview } else { nil }
  }
  var pdf: PDFReader? { preview?.pdf }
  @ObservationIgnored var launchFile: (URL) -> Bool = { NSWorkspace.shared.open($0) }
  @ObservationIgnored var chooseImage: () async throws -> URL?
  var imageInsertion: AttachmentInsertion?
  var showWorkbookName = false
  private(set) var browser: VaultBrowser?
  private(set) var snapshot = LibrarySnapshot()
  func relatedNotes(for path: String) -> [NoteSummary] {
    snapshot.relatedNotes[path] ?? []
  }
  private(set) var rows = BrowserRows(snapshot: LibrarySnapshot(), filter: .all, pins: [])
  var listSelection = NoteListSelection()
  private(set) var filter: FolderScope = .all
  // Finding a note again should reveal both rows even when neither selection changed.
  private(set) var scopeReselection = 0
  private(set) var openVaults: [OpenVault] = []
  private(set) var activeVault: OpenVault?
  private(set) var state: VaultSettings {
    get { activeVault?.settings ?? VaultSettings() }
    set { activeVault?.settings = newValue }
  }
  private(set) var switching = false
  private(set) var pendingFolder: PendingFolderChange?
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
  var fileAction: FileAction?
  var confirmDiscard = false
  var confirmForget = false
  @ObservationIgnored var openSettings: () -> Void = {}
  @ObservationIgnored weak var mainWindow: NSWindow?
  @ObservationIgnored weak var paneRegion: NSView?
  @ObservationIgnored private var changingPaths = false
  @ObservationIgnored private var lastUpdate: Task<Void, Never>?
  @ObservationIgnored private var listingRevision = 0
  @ObservationIgnored private var refreshTask: Task<Void, Never>?
  @ObservationIgnored private var releaseTask: Task<Void, Never>?
  @ObservationIgnored private var wakeTask: Task<Void, Never>?
  @ObservationIgnored private var changeTask: Task<Void, Never>?
  @ObservationIgnored private var nameTask: Task<Void, Never>?
  @ObservationIgnored private var refreshRequested = false
  @ObservationIgnored private var landing = false
  /// While the user walks through the list, an opened spreadsheet leaves the arrow keys to it.
  @ObservationIgnored var browsingList = false
  @ObservationIgnored private var listTarget: (path: String, automatic: Bool)?
  @ObservationIgnored private var listTask: Task<Void, Never>?
  var openingListItem: Bool { listTask != nil }

  init(
    preferences: Preferences,
    support: URL = URL.applicationSupportDirectory.appending(path: "Folio"), isolated: Bool = false
  ) {
    self.preferences = preferences
    self.support = support
    history = NoteHistory(directory: support.appending(path: "History"))
    self.isolated = isolated
    updates = Updates(defaults: preferences.defaults)
    chooseImage = { [filePicker] in try await filePicker.choose(.image) }
    editor.onMount = { [weak self] in self?.focusMountedSource($0) }
    editor.onAttachment = { [weak self] in self?.insertAttachments($0) }
  }

  func makeAuxiliary(item: OpenVault, window: Bool, draftID: UUID = UUID()) -> Workspace {
    let pane = Workspace(preferences: preferences, support: support, isolated: isolated)
    pane.libraryOwner = self
    pane.isNoteWindow = window
    pane.mainWindow = window ? nil : mainWindow
    pane.activeVault = item
    pane.browser = browser
    pane.snapshot = snapshot
    pane.rows = rows
    pane.filter = filter
    let session = NoteSession(
      vault: item.vault, recoveryDirectory: support.appending(path: "Recovery"),
      additionalDraftID: draftID)
    pane.session = session
    session.didSave = { [weak pane] document in
      guard let pane, pane.activeVault != nil else { return }
      pane.scheduleFileName()
      pane.libraryOwner?.saved(document, fromAuxiliary: true)
    }
    return pane
  }

  func moveOtherDocument(from source: Workspace) -> Bool {
    guard let document = source.otherDocument else { return false }
    clearDocument()
    source.otherDocument = nil
    otherDocument = document
    spreadsheet?.didSave = { [weak self] _ in self?.library.scheduleRefresh() }
    return true
  }

  func clearDocument() {
    guard session?.dirty != true, session?.saving != true else { return }
    landing = false
    otherDocument = nil
    session?.close()
    setMode(.reading)
    readingSnapshot = nil
    readingHeader = nil
    pageOffset = 0
    carriedOffset = nil
    pendingSourceSelection = nil
    listSelection = NoteListSelection()
  }

  var vault: Vault? { session?.vault }
  var current: String? { spreadsheet?.path ?? page?.path ?? preview?.path ?? session?.path }
  var name: String { activeVault?.name ?? "Folio" }
  var recents: [NoteSummary] {
    state.recent.filter { $0 != current }.compactMap { rows.all[$0] }
  }

  func restore() async {
    guard openVaults.isEmpty else { return }
    let defaults = preferences.defaults
    let last = defaults.data(forKey: "lastBookmark")
    let bookmarks = defaults.array(forKey: "openBookmarks") as? [Data] ?? last.map { [$0] } ?? []
    var selected: OpenVault?
    for data in bookmarks {
      do {
        var stale = false
        let url = try URL(
          resolvingBookmarkData: data, options: [.withoutUI, .withSecurityScope],
          relativeTo: nil, bookmarkDataIsStale: &stale)
        let item = try OpenVault(url: url, history: history, defaults: defaults, isolated: isolated)
        guard !openVaults.contains(where: { $0.id == item.id }) else { continue }
        register(item)
        if data == last { selected = item }
      } catch {
        notice = L("The previous vault cannot be accessed. Choose the folder again.")
      }
    }
    guard let item = selected ?? openVaults.first else { return }
    await activate(item)
    for other in openVaults where other !== activeVault { other.refreshFolders() }
  }

  private func register(_ item: OpenVault) {
    openVaults.append(item)
    item.settingsChanged = { [weak self, weak item] in
      guard let self, let item, self.activeVault === item else { return }
      self.preferences.useStyle(of: item)
      self.makeRows()
    }
    item.watch { [weak self, weak item] in
      guard let self, let item, self.openVaults.contains(where: { $0 === item }) else { return }
      if self.activeVault === item { self.scheduleRefresh() } else { item.refreshFolders() }
    }
  }

  private func rememberOpenVaults() {
    guard !isolated else { return }
    let defaults = preferences.defaults
    let bookmarks = openVaults.compactMap(\.bookmark)
    defaults.set(activeVault?.bookmark, forKey: "lastBookmark")
    defaults.set(openVaults.count > 1 ? bookmarks : nil, forKey: "openBookmarks")
    if let activeVault, activeVault.bookmark == nil {
      notice = L("The vault is open, but you will have to choose it again next time.")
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
    showSuccess(L("Vault created"))
  }

  func chooseFile() {
    Task {
      do {
        guard let url = try await filePicker.choose(.note, directory: vault?.root) else { return }
        let file = url.resolvingSymlinksInPath()
        if let item = openVaults.filter({ file.path.hasPrefix($0.vault.root.path + "/") })
          .max(by: { $0.vault.root.path.count < $1.vault.root.path.count })
        {
          await activate(item)
          guard activeVault === item, !showComparison else { return }
          await select(String(file.path.dropFirst(item.vault.root.path.count + 1)))
          return
        }
        await chooseContainingVault(for: file)
      } catch {
        notice = L("The note cannot be opened. Choose the file or folder again.")
      }
    }
  }

  func chooseContainingVault(for url: URL) async {
    let file = url.resolvingSymlinksInPath()
    do {
      let alert = NSAlert()
      alert.messageText = L("Open the folder with this file as a vault?")
      alert.informativeText = L("Folio lists notes and supported documents in this folder.")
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
      await connect(root)
      guard vault?.root.resolvingSymlinksInPath().path == root.resolvingSymlinksInPath().path,
        !showComparison
      else { return }
      await select(String(file.path.dropFirst(prefix.count)))
    } catch {
      notice = L("The note cannot be opened. Choose the file or folder again.")
    }
  }

  /// Saves the open document before another one replaces it.
  func leaveDocument() async -> Bool {
    guard await flush() else { return false }
    await matchFileNameToTitle()
    return true
  }

  /// Renames a note whose file was named after its previous title. While the user is still in the
  /// note, `switching` stays off because it would interrupt typing.
  private func matchFileNameToTitle(typing: Bool = false) async {
    nameTask?.cancel()
    guard let session, let item = activeVault, let path = session.path,
      session.nameForTitle != nil, historyRequest == nil, await canRename(path, in: item),
      !(typing && switching), self.session === session, session.path == path,
      let stem = session.nameForTitle, let move = await session.rename(toStem: stem)
    else { return }
    renamed(move, in: item)
  }

  /// A note that others link to by name keeps its file name, because Folio does not edit the links.
  private func canRename(_ path: String, in item: OpenVault) async -> Bool {
    if let libraryOwner { return await libraryOwner.canRename(path, in: item) }
    let file = item.vault.root.appending(path: path).path
    guard let browser, !changingPaths,
      !openVaults.contains(where: { $0 !== item && file.hasPrefix($0.vault.root.path + "/") })
    else { return false }
    await lastUpdate?.value
    return (try? await browser.isLinkTarget(path)) == false && !changingPaths
  }

  private func renamed(_ move: VaultMove, in item: OpenVault) {
    if let libraryOwner {
      libraryOwner.renamed(move, in: item)
      return
    }
    updateTabPaths(move.relocated)
    item.settings.apply(move)
    item.persist(in: preferences.defaults)
    guard activeVault === item else { return }
    listingRevision += 1
    snapshot.notes = snapshot.notes.map { $0.relocated(by: move) }
    listSelection.apply(move)
    makeRows()
    refresh()
  }

  private func scheduleFileName() {
    nameTask?.cancel()
    nameTask = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
      guard let self, !switching, !editor.isComposing, visual?.controller.isComposing != true
      else { return }
      nameTask = nil
      await matchFileNameToTitle(typing: true)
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
    guard !switching, page == nil, preview == nil, let session, let path = current else { return }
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
    } else {
      try await session.restore(entry, from: history)
      guard self.session === session else { return }
      readingSnapshot = nil
      readingHeader = nil
      setMode(.reading)
    }
    showSuccess(L("Revision restored"), symbol: "clock.arrow.circlepath")
  }

  func connect(_ url: URL, preferred: String? = nil) async {
    guard !switching else { return }
    do {
      let item = try OpenVault(
        url: url, history: history, defaults: preferences.defaults, isolated: isolated)
      let existing = openVaults.first { $0.id == item.id }
      await activate(existing ?? item, preferred: preferred)
    } catch { notice = message(for: error) }
  }

  func selectVault(_ item: OpenVault, folder: String? = nil) async {
    guard openVaults.contains(where: { $0 === item }) else { return }
    await activate(item, folder: folder)
  }

  private func activate(_ item: OpenVault, preferred: String? = nil, folder: String? = nil) async {
    guard !switching, !openingAuxiliary, !changingTabs else { return }
    if activeVault === item {
      if let preferred {
        await select(preferred)
      } else if let folder {
        await selectScope(.folder(folder))
      }
      return
    }
    switching = true
    defer { switching = false }
    let root = item.vault
    do {
      guard FileManager.default.isReadableFile(atPath: root.root.path) else {
        throw VaultError.notFound
      }
      let next = NoteSession(vault: root, recoveryDirectory: support.appending(path: "Recovery"))
      let recovered = try await next.recoverIfNeeded()
      guard await leaveAllDocuments() else { return }
      if indexing || changeTask != nil { activeVault?.refreshFolders() }
      await lastUpdate?.value
      guard readyToDetach else { return }
      detachEditor()
      if !openVaults.contains(where: { $0 === item }) {
        register(item)
        if openVaults.count == 2 { preferences.showFolders = true }
      }
      item.cancelScan()
      item.isExpanded = true
      activeVault = item
      preferences.useStyle(of: item)
      let cache =
        isolated
        ? support.appending(path: "Index/\(item.id)") : NoteIndex.directory(for: root)
      let index = VaultBrowser(vault: root, cache: cache)
      browser = index
      session = next
      if let preferred {
        state.lastNote = preferred
        state.currentFolder = nil
      } else if let folder {
        state.currentFolder = folder
      }
      filter = state.currentFolder.map(FolderScope.folder) ?? .all
      revealAncestors(of: filter.path)
      if folder != nil { persist() }
      next.didSave = { [weak self, weak next] doc in
        guard let self, self.session === next else { return }
        self.saved(doc)
      }
      rememberOpenVaults()
      landing = !recovered
      if recovered {
        setMode(.source)
        showComparison = true
      }
      if state.lastNote?.isOtherDocumentPath != true, let cached = try? await index.cached(),
        !cached.isEmpty, browser === index
      {
        apply(
          LibrarySnapshot(
            notes: cached, folders: Array(Set(cached.map(\.folder).filter { !$0.isEmpty })).sorted()
          ), partial: true)
      }
      if browser === index {
        await recoverAdditionalDrafts(in: item)
        refresh()
      }
    } catch { notice = message(for: error) }
  }

  func closeVault(_ item: OpenVault) async {
    guard !switching else { return }
    if item === activeVault {
      await disconnect()
    } else {
      item.close()
      openVaults.removeAll { $0 === item }
      rememberOpenVaults()
    }
  }

  func disconnect(forget: Bool = false) async {
    guard !switching, !openingAuxiliary, !changingTabs, let browser, let closing = activeVault
    else { return }
    if let next = openVaults.first(where: { $0 !== closing }) {
      await activate(next)
      guard activeVault === next else { return }
    } else {
      switching = true
      defer { switching = false }
      guard await leaveAllDocuments() else { return }
      await lastUpdate?.value
      guard readyToDetach else { return }
      detachEditor()
    }
    if openVaults.count == 1 { wakeTask?.cancel() }
    closing.close()
    openVaults.removeAll { $0 === closing }
    rememberOpenVaults()
    if forget {
      preferences.defaults.removeObject(forKey: closing.settingsKey)
      preferences.defaults.removeObject(forKey: closing.settingsKey + ".sync")
      do { try await browser.removeCache() } catch {
        notice = L("Could not erase the search index.") + " " + message(for: error)
      }
    }
  }

  func tearDown() {
    wakeTask?.cancel()
    detachEditor()
    for item in openVaults { item.close() }
    openVaults = []
  }

  private func detachEditor() {
    rightPane?.tearDown()
    rightPane = nil
    rightFocused = false
    for window in noteWindows { window.finishClosing() }
    noteWindows = []
    draggingNote = nil
    draggingTab = nil
    tabs = [DocumentTab()]
    tabIndex = 0
    pendingSourceSelection = nil
    listSelection = NoteListSelection()
    filePicker.cancel()
    imageInsertion = nil
    historyRequest = nil
    otherDocument = nil
    showWorkbookName = false
    if libraryOwner == nil { MermaidRenderer.shared.clear() }
    listTarget = nil
    listTask?.cancel()
    listTask = nil
    search = nil
    gallery = nil
    linkChoice = nil
    readOnlyPreview = nil
    showLinks = false
    showComparison = false
    confirmForget = false
    confirmDiscard = false
    newFolder = false
    fileAction = nil
    successToast.clear()
    carriedOffset = nil
    pageOffset = 0
    releaseTask?.cancel()
    changeTask?.cancel()
    changeTask = nil
    nameTask?.cancel()
    refreshTask?.cancel()
    lastUpdate = nil
    refreshRequested = false
    indexing = false
    progress = nil
    session?.waitForRecovery()
    session = nil
    browser = nil
    activeVault = nil
    if libraryOwner == nil { preferences.useStyle(of: nil) }
    filter = .all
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

  func refreshOnActivation() {
    for item in openVaults { item.retrySettingsSync() }
    scheduleRefresh()
    for item in openVaults where item !== activeVault { item.refreshFolders() }
  }

  func refreshAfterWake() {
    guard !openVaults.isEmpty else { return }
    wakeTask?.cancel()
    refreshOpenVaults()
    // iCloud may deliver changes in batches after the Mac wakes.
    wakeTask = Task { [weak self] in
      for delay in [3, 7] {
        do { try await Task.sleep(for: .seconds(delay)) } catch { return }
        guard !Task.isCancelled else { return }
        self?.refreshOpenVaults(rechecking: true)
      }
    }
  }

  private func refreshOpenVaults(rechecking: Bool = false) {
    for item in openVaults { item.retrySettingsSync() }
    changeTask?.cancel()
    changeTask = nil
    refresh(rechecking: rechecking)
    for item in openVaults where item !== activeVault { item.refreshFolders() }
  }

  func scheduleRefresh() {
    guard browser != nil else { return }
    changeTask?.cancel()
    changeTask = Task { [weak self] in
      do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
      self?.changeTask = nil
      self?.refresh()
    }
  }

  func refresh(rechecking: Bool = false) {
    if let libraryOwner {
      libraryOwner.refresh(rechecking: rechecking)
      return
    }
    guard !changingPaths, let browser else { return }
    if indexing {
      refreshRequested = true
      return
    }
    indexing = true
    let previousListing = listingRevision
    refreshTask = Task { [weak self] in
      guard let self else { return }
      do {
        if otherDocument == nil && !editor.isComposing && visual?.controller.isComposing != true {
          await session?.checkForExternalChange()
          if let session, mode == .visual && visual?.id != session.documentID {
            visual = VisualEditing(session: session)
          }
        }
        for pane in auxiliaryEditors
        where !pane.switching && !pane.editor.isComposing
          && pane.visual?.controller.isComposing != true
        {
          await pane.session?.checkForExternalChange()
          if let session = pane.session,
            pane.mode == .visual && pane.visual?.id != session.documentID
          {
            pane.visual = VisualEditing(session: session)
          }
        }
        let library = try await browser.refresh { [weak self] done, total, first in
          Task { @MainActor in
            guard let self, self.browser === browser, self.indexing,
              self.listingRevision == previousListing
            else { return }
            self.progress = "\(done) / \(total)"
            if let first, self.snapshot.notes.isEmpty,
              self.state.lastNote?.isOtherDocumentPath != true
            {
              self.apply(LibrarySnapshot(notes: first), partial: true)
            }
          }
        }
        guard self.browser === browser else { return }
        if listingRevision == previousListing {
          if case .folder(let path) = filter, !library.folders.contains(path) { filter = .all }
          if rechecking, !landing, snapshot.notes == library.notes,
            snapshot.folders == library.folders, snapshot.unavailable == library.unavailable
          {
            snapshot.attachments = library.attachments
            snapshot.relatedNotes = library.relatedNotes
            releaseWhenIdle()
          } else {
            apply(library)
          }
        } else {
          refreshRequested = true
        }
        for pane in [self] + auxiliaryEditors {
          if let spreadsheet = pane.spreadsheet, let file = rows.all[spreadsheet.path],
            !file.downloadRequired
          {
            await spreadsheet.reloadIfNeeded(modified: file.modified)
          }
          if let page = pane.page, let file = rows.all[page.path] {
            page.update(modified: file.modified)
          }
          if let preview = pane.preview, let previous = preview.modified,
            let file = rows.all[preview.path],
            previous != file.modified, !file.downloadRequired, !pane.switching
          {
            await pane.reloadPreview(preview)
          }
        }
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

  private func apply(_ library: LibrarySnapshot, partial: Bool = false) {
    snapshot = library
    releaseWhenIdle()
    makeRows()
    if !partial {
      activeVault?.folders = library.folders
      activeVault?.folderCounts = rows.folderCounts
    }
    guard landing, !library.notes.isEmpty, otherDocument == nil, session?.isOpen == false else {
      return
    }
    let last = state.lastNote.flatMap { shows($0) ? rows.all[$0]?.path : nil }
    if partial, state.lastNote != nil, last == nil { return }
    guard let path = last ?? rows.sections.first?.notes.first?.path else { return }
    Task { [weak self, weak session] in
      guard let self, let session, self.session === session, self.landing else { return }
      await self.select(path, auto: true)
    }
  }

  func setLibraryOptions(_ options: LibraryOptions) {
    if state.options(for: filter).layout != options.layout { listSelection = NoteListSelection() }
    state.setOptions(options, for: filter)
    persist()
    makeRows()
  }

  func toggleFolderExpansion(_ path: String, in item: OpenVault? = nil) {
    guard let target = item ?? activeVault else { return }
    if target.settings.expandedFolders.remove(path) == nil {
      target.settings.expandedFolders.insert(path)
    }
    target.persist(in: preferences.defaults)
  }

  func toggleTags() {
    state.tagsExpanded.toggle()
    persist()
  }

  var folderTreeRows: [FolderTreeRow] {
    let multiple = openVaults.count > 1
    return openVaults.flatMap { item in
      let pending = pendingFolder?.vaultID == item.id ? pendingFolder : nil
      let folders = pending?.folders ?? (item === activeVault ? snapshot.folders : item.folders)
      var result: [FolderTreeRow] = []
      if multiple {
        result.append(
          FolderTreeRow(path: "", depth: 0, hasChildren: !folders.isEmpty, vaultID: item.id))
        guard item.isExpanded || pending != nil else { return result }
      }
      result += visibleFolderRows(
        folders, expanded: pending?.expanded ?? item.settings.expandedFolders, vaultID: item.id,
        depth: multiple ? 1 : 0, folderOrder: item.settings.folderOrder)
      return result
    }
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
    for pane in auxiliaryEditors {
      pane.snapshot = snapshot
      pane.rows = rows
      pane.filter = filter
    }
    if listSelection.paths != nil {
      let visible = rows
      let scope = filter
      let pins = state.pins
      listSelection.retainVisible { path in
        guard let note = visible.all[path] else { return false }
        return scope.contains(path, note: note, pins: pins)
      }
    }
  }
  private func persist() {
    activeVault?.persist(in: preferences.defaults)
  }

  private func saved(_ document: VaultDocument, fromAuxiliary: Bool = false) {
    guard let browser else { return }
    if !fromAuxiliary {
      scheduleFileName()
      state.visit(document.path)
      persist()
    }
    let previous = lastUpdate
    let previousListing = listingRevision
    lastUpdate = Task {
      await previous?.value
      do {
        var updated = try await browser.update(document)
        guard self.browser === browser, self.listingRevision == previousListing else { return }
        // A single-note update reuses the index's last full scan, which may predate a new folder.
        updated.folders = snapshot.folders
        apply(updated)
      } catch { notice = L("Saved, but the index was not updated.") + " " + message(for: error) }
    }
  }

  /// What `togglePin` does to the file now.
  func pinTitle(_ path: String) -> String {
    if state.pins.contains(path) { return L("Unpin") }
    switch path.vaultFileKind {
    case .workbook: return L("Pin Spreadsheet")
    case .webPage: return L("Pin Web Page")
    case .pdf: return L("Pin PDF")
    case .markdown: return L("Pin Note")
    default: return L("Pin File")
    }
  }

  func togglePin(_ path: String, announces: Bool = true) {
    if let libraryOwner { return libraryOwner.togglePin(path, announces: announces) }
    if state.pins.remove(path) == nil { state.pins.insert(path) }
    persist()
    makeRows()
    if announces {
      let pinned = state.pins.contains(path)
      showSuccess(
        pinned ? L("Item pinned") : L("Item unpinned"), symbol: pinned ? "pin.fill" : "pin.slash")
    }
  }

  func selectScope(_ scope: FolderScope) async {
    if let libraryOwner { return await libraryOwner.selectScope(scope) }
    guard !switching, !openingAuxiliary, !changingTabs else { return }
    switching = true
    let ready = await flush()
    switching = false
    focusPane()
    guard ready else { return }
    listSelection = NoteListSelection()
    landing = false
    applyScope(scope)
    if let current, shows(current) { return }
    if let path = rows.sections.first?.notes.first?.path {
      await select(path, auto: true)
    } else {
      otherDocument = nil
      session?.close()
      setMode(.reading)
    }
  }

  private func applyScope(_ scope: FolderScope) {
    if filter == scope { scopeReselection += 1 }
    filter = scope
    if !scope.path.isEmpty { activeVault?.isExpanded = true }
    revealAncestors(of: scope.path)
    state.currentFolder = scope.path.isEmpty ? nil : scope.path
    persist()
    makeRows()
  }

  private func recordVisit(_ path: String, scope: FolderScope?, listed: Bool = true) {
    if let libraryOwner {
      if !isNoteWindow { libraryOwner.recordVisit(path, scope: scope, listed: listed) }
      return
    }
    state.visit(path)
    if let scope {
      applyScope(scope)
    } else if listed && !shows(path) {
      applyScope(.all)
    } else {
      persist()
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

  func selectFromList(_ path: String, automatic: Bool = false) {
    guard !openingAuxiliary, !focusedPane.changingTabs else { return }
    mainWindow?.makeFirstResponder(nil)
    listSelection = NoteListSelection()
    listTarget = (path, automatic)
    guard listTask == nil else { return }
    // A key held down asks for rows faster than they open, so only the latest one counts.
    listTask = Task {
      while let target = listTarget {
        listTarget = nil
        browsingList = true
        await openFromLibrary(target.path, automatic: target.automatic)
        browsingList = false
      }
      listTask = nil
    }
  }

  func moveListSelection(_ delta: Int, extending: Bool = false) {
    let paths = listOrder
    guard !paths.isEmpty else { return }
    guard let from = listTarget?.path ?? listCursor, let index = paths.firstIndex(of: from) else {
      selectFromList(delta > 0 ? paths[0] : paths[paths.count - 1], automatic: true)
      return
    }
    let next = min(paths.count - 1, max(0, index + delta))
    if extending {
      clickInList(paths[next], modifiers: .shift)
    } else if next != index || listSelection.paths != nil {
      selectFromList(paths[next], automatic: true)
    }
  }

  func select(
    _ path: String, fragment: String? = nil, auto: Bool = false,
    opening: FileOpening = .preference, source: String? = nil, revealFolder: Bool = false,
    restoringTab: Bool = false, navigatingHistory: Bool = false
  ) async {
    guard !switching, !changingTabs || restoringTab, let session else { return }
    let previous = current
    let tabID = currentTab.id
    defer {
      if !restoringTab, !navigatingHistory, currentTab.id == tabID, let previous,
        let current, previous != current
      {
        if tabs[tabIndex].backHistory.count >= 200 { tabs[tabIndex].backHistory.removeFirst() }
        tabs[tabIndex].backHistory.append(previous)
        tabs[tabIndex].forwardHistory.removeAll()
      }
    }
    if library.openingAuxiliary && (libraryOwner == nil || library.rightPane === self) { return }
    if let libraryOwner,
      (isNoteWindow && current != nil && path != current)
        || (path.isOtherDocumentPath && !restoringTab && current != path)
    {
      libraryOwner.mainWindow?.makeKeyAndOrderFront(nil)
      libraryOwner.focusPane()
      await libraryOwner.select(
        path, fragment: fragment, auto: auto, opening: opening, source: source,
        revealFolder: revealFolder)
      return
    }
    if opening != .defaultApp && focusOtherEditor(of: path) {
      search = nil
      return
    }
    focusPane()
    listSelection = NoteListSelection()
    landing = false
    search = nil
    switching = true
    defer { switching = false }
    guard await leaveDocument() else { return }
    if opening == .defaultApp || (opening == .preference && preferences.opensExternally(path)) {
      if auto {
        showPreview(.external, path: path, source: nil)
      } else {
        await openInDefaultApp(path, session: session)
      }
      return
    }
    let scope: FolderScope?
    if revealFolder {
      let folder = (path as NSString).deletingLastPathComponent
      scope = folder.isEmpty ? .all : .folder(folder)
    } else {
      scope = nil
    }
    if let kind = path.vaultFileKind, [.pdf, .json, .csv, .xls].contains(kind) {
      if let pdf, current == path, opening == .preference {
        if let number = PDFReader.page(in: fragment) { pdf.go(to: number) }
        if let scope { applyScope(scope) }
        return
      }
      await openPreview(
        path, fragment: fragment, session: session, source: source, auto: auto, scope: scope)
      return
    }
    if path.isWorkbookPath {
      if spreadsheet?.path == path {
        if let scope { applyScope(scope) }
        return
      }
      do {
        let workbook = try await SpreadsheetSession.open(vault: session.vault, path: path)
        guard self.session === session else { return }
        workbook.focusesOnOpen = !browsingList
        showWorkbook(workbook, scope: scope)
      } catch VaultError.downloadRequired {
        if !auto { requestDownload(path, in: session.vault) }
      } catch { notice = message(for: error) }
      return
    }
    if path.isWebPagePath {
      if page?.path == path {
        if let scope { applyScope(scope) }
      } else {
        await openPage(path, vault: session.vault, auto: auto, scope: scope)
      }
      return
    }
    if current != path || preview != nil || session.issue != nil {
      let vault = session.vault
      do {
        let mode: DocumentMode =
          isNoteWindow ? .visual : (fragment == nil ? preferences.defaultMode : .reading)
        let (document, parsed, visual) = try await Task.detached(priority: .userInitiated) {
          let document = try vault.read(path)
          return (
            document, mode == .reading ? ReadingDocument(document.text) : nil,
            mode == .visual ? VisualDocument(document.text) : nil
          )
        }.value
        guard self.session === session, !session.dirty, !session.saving,
          !focusOtherEditor(of: path)
        else { return }
        otherDocument = nil
        session.open(document)
        setMode(mode, parsed: visual, takesFocus: false)
        readingHeader = nil
        readingSnapshot = parsed.map {
          ReadingSnapshot(documentID: session.documentID, text: document.text, document: $0)
        }
        recordVisit(path, scope: scope)
      } catch VaultError.unsupportedEncoding {
        do {
          let preview = try await Task.detached { try vault.readOnlyPreview(path) }.value
          readOnlyPreview = ReadOnlyPreview(path: path, text: preview)
        } catch { notice = message(for: error) }
        return
      } catch VaultError.downloadRequired {
        if !auto { requestDownload(path, in: vault) }
        return
      } catch {
        if !auto { notice = message(for: error) }
        return
      }
    } else if let scope {
      applyScope(scope)
    }
    if let fragment {
      setMode(.reading)
      self.fragment = fragment
    }
  }

  private func openInDefaultApp(_ path: String, session: NoteSession) async {
    do {
      let url = try await Task.detached(priority: .userInitiated) { [vault = session.vault] in
        try vault.documentURL(path)
      }.value
      guard self.session === session, !Task.isCancelled else { return }
      if !launchFile(url) { notice = L("Could not open the file in the default app.") }
    } catch VaultError.downloadRequired {
      requestDownload(path, in: session.vault)
    } catch { notice = message(for: error) }
  }

  private func requestDownload(_ path: String, in vault: Vault) {
    do {
      try vault.requestDownload(path)
      notice = L("iCloud Drive is downloading the document. Choose it again when that is done.")
    } catch { notice = message(for: error) }
  }

  private func openPreview(
    _ path: String, fragment: String?, session: NoteSession, source: String?, auto: Bool,
    scope: FolderScope?
  ) async {
    do {
      let content = try await DocumentPreview.load(
        path: path, vault: session.vault, fragment: fragment)
      guard self.session === session, !Task.isCancelled else { return }
      showPreview(content, path: path, source: source, scope: scope)
    } catch VaultError.downloadRequired {
      if !auto { requestDownload(path, in: session.vault) }
    } catch is CancellationError {
      return
    } catch {
      if !auto {
        notice =
          (error as? CocoaError)?.code == .fileReadCorruptFile && path.isPDFPath
          ? L("Could not open the PDF.") : message(for: error)
      }
    }
  }

  private func showPreview(
    _ content: DocumentPreview.Content, path: String, source: String?, scope: FolderScope? = nil
  ) {
    let back = source == path ? nil : source
    let offset =
      preview?.path == path
      ? preview?.sourceOffset
      : back != nil && back == session?.path && reading ? pageOffset : nil
    session?.close()
    setMode(.reading)
    readingSnapshot = nil
    readingHeader = nil
    otherDocument = .preview(
      DocumentPreview(
        path: path, content: content, source: back, sourceOffset: offset,
        modified: rows.all[path]?.modified))
    recordVisit(path, scope: scope, listed: rows.all[path] != nil)
    releaseWhenIdle()
  }

  func returnFromPreview(_ item: DocumentPreview) async {
    guard preview?.id == item.id, let path = item.source else { return }
    await select(path, opening: .folio)
    if current == path, reading, let offset = item.sourceOffset { carriedOffset = offset }
  }

  private func reloadPreview(_ item: DocumentPreview) async {
    guard let vault, preview?.id == item.id, !switching else { return }
    if case .external = item.content { return }
    let fragment = item.pdf.map { "page=\($0.pageNumber)" }
    do {
      let content = try await DocumentPreview.load(
        path: item.path, vault: vault, fragment: fragment)
      guard preview?.id == item.id, !switching, !Task.isCancelled else { return }
      showPreview(content, path: item.path, source: item.source)
    } catch {
      if preview?.id == item.id, !Task.isCancelled { notice = message(for: error) }
    }
  }

  private func openPage(_ path: String, vault: Vault, auto: Bool, scope: FolderScope?) async {
    do {
      let page = try await Task.detached { try WebPage.Source(vault: vault, path: path) }.value
      guard session?.vault.identifier == vault.identifier else { return }
      session?.close()
      setMode(.reading)
      readingSnapshot = nil
      readingHeader = nil
      otherDocument = .page(WebPage(page, access: state.pageAccess[path] ?? PageAccess()))
      // An attached page can be opened from a link without being in any list.
      recordVisit(path, scope: scope, listed: rows.all[path] != nil)
      releaseWhenIdle()
    } catch VaultError.downloadRequired {
      if !auto { requestDownload(path, in: vault) }
    } catch { if !auto { notice = message(for: error) } }
  }

  func setPagePreview(_ size: PagePreviewSize?, for path: String) {
    state.pagePreviews[path] = size
    persist()
  }

  func setPageAccess(_ access: PageAccess) {
    guard let page else { return }
    page.access = access
    state.pageAccess[page.path] = access == PageAccess() ? nil : access
    persist()
  }

  func newNote() async {
    guard !switching, !changingTabs, !library.openingAuxiliary, !isNoteWindow else { return }
    focusPane()
    guard let session else {
      chooseVault()
      return
    }
    switching = true
    defer { switching = false }
    guard await leaveDocument() else { return }
    listSelection = NoteListSelection()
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
    guard await leaveDocument() else { return }
    do {
      let sheet = try await SpreadsheetSession.create(vault: session.vault, path: path)
      guard self.session === session else { return }
      showWorkbook(sheet)
      refresh()
      showSuccess(L("Spreadsheet created"), symbol: "tablecells")
    } catch { notice = message(for: error) }
  }

  private func showWorkbook(_ sheet: SpreadsheetSession, scope: FolderScope? = nil) {
    listSelection = NoteListSelection()
    landing = false
    session?.close()
    setMode(.reading)
    readingSnapshot = nil
    readingHeader = nil
    otherDocument = .spreadsheet(sheet)
    if rows.all[sheet.path] == nil {
      listingRevision += 1
      snapshot.notes.append(sheet.initialSummary)
      snapshot.otherFiles.append(sheet.initialSummary)
      makeRows()
      activeVault?.folderCounts = rows.folderCounts
      if indexing { refreshRequested = true }
    }
    sheet.didSave = { [weak self] _ in self?.scheduleRefresh() }
    recordVisit(sheet.path, scope: scope)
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
      if asCopy { showSuccess(L("Copy saved")) }
      refresh()
    } catch { notice = message(for: error) }
  }

  func changeTitle(of note: NoteSummary, to title: String, in item: OpenVault) async {
    let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !switching, activeVault === item, !note.path.isOtherDocumentPath, title != note.title,
      let session
    else { return }
    guard !blocksOpenEditor([note.path]) else { return }
    guard !title.isEmpty else {
      notice = L("Enter a valid name.")
      return
    }
    switching = true
    defer { switching = false }
    guard await flush(), self.session === session else { return }
    do {
      let (updated, stem) = try await Task.detached(priority: .userInitiated) {
        [vault = item.vault] in
        let lock = try vault.acquireEditLock(note.path)
        return try withExtendedLifetime(lock) {
          let original = try vault.read(note.path)
          guard NoteMetadata(text: original.text, path: note.path).title == note.title else {
            throw VaultError.conflict
          }
          let body = try NoteTitle.replacing(in: original.text, with: title)
          return (
            try vault.save(note.path, text: body, expectedVersion: original.version),
            Vault.fileStem(note.path, matching: original.text, changedTo: body)
          )
        }
      }.value
      guard self.session === session else { return }
      if current == note.path {
        session.open(updated)
        readingHeader = nil
        readingSnapshot = nil
        setMode(mode, takesFocus: false)
      }
      if let stem, await canRename(note.path, in: item), self.session === session {
        let move =
          current == note.path
          ? await session.rename(toStem: stem)
          : try await Task.detached(priority: .userInitiated) { [vault = item.vault] in
            try vault.renameNote(note.path, toStem: stem)
          }.value
        if let move { renamed(move, in: item) }
      }
      refresh()
      showSuccess(L("Title changed"))
    } catch VaultError.invalidPath {
      notice = L("The title cannot be changed safely. Edit the heading in the note.")
    } catch { notice = message(for: error) }
  }

  private func pauseScanningForFileChange() async {
    session?.waitForRecovery()
    changingPaths = true
    refreshRequested = false
    refreshTask?.cancel()
    await refreshTask?.value
    await lastUpdate?.value
    indexing = false
    progress = nil
  }

  func changeDocuments(
    _ files: [NoteSummary], in item: OpenVault, movingTo folder: String?
  ) async {
    guard item === activeVault, !files.isEmpty, !switching,
      Set(files.map(\.path)).count == files.count,
      files.allSatisfy({ rows.all[$0.path] != nil })
    else { return }
    if let folder, !folder.isEmpty, !snapshot.folders.contains(folder) { return }
    for other in openVaults where other !== item {
      let nested = other.vault.root.path + "/"
      guard nested.hasPrefix(item.vault.root.path + "/") else { continue }
      if files.contains(where: { item.vault.root.appending(path: $0.path).path.hasPrefix(nested) })
        || folder.map({ (item.vault.root.appending(path: $0).path + "/").hasPrefix(nested) })
          == true
      {
        notice = message(for: VaultError.locked)
        return
      }
    }
    await runDocumentChange(files, in: item, movingTo: folder, undo: nil)
  }

  func undoMove(in item: OpenVault, id: UUID? = nil) async {
    guard !switching, let entry = item.latestUndo, id == nil || id == entry.id else { return }
    switch entry.action {
    case .relocation(let move, let order):
      await relocate(
        in: item, source: move.destination, destination: move.source, undo: move,
        undoOrder: order)
    case .documents(let batch):
      guard item === activeVault else { return }
      await runDocumentChange([], in: item, movingTo: nil, undo: batch)
    }
  }

  private func runDocumentChange(
    _ files: [NoteSummary], in item: OpenVault, movingTo folder: String?, undo: DocumentUndo?
  ) async {
    guard let browser else { return }
    let affected = undo?.changes.compactMap(\.destination) ?? files.map(\.path)
    guard !blocksOpenEditor(affected) else { return }
    switching = true
    defer {
      switching = false
      changingPaths = false
    }
    guard await flush() else { return }
    await pauseScanningForFileChange()
    let original = current
    let oldMode = mode
    let order = listOrder
    let previous = item.settings
    let result: DocumentChanges
    if let undo {
      result = await DocumentChanges.undo(undo.changes, in: item.vault)
    } else {
      let modified = spreadsheet?.modified ?? (session?.isOpen == true ? session?.modified : nil)
      result = await DocumentChanges.perform(
        files, in: item.vault, to: folder, current: original, modified: modified, trash: trashFile)
    }
    guard activeVault === item else { return }
    let changed = result.completed
    let originals = Set(changed.map(\.original))
    if let error = result.error {
      let failedCount = (undo?.changes.count ?? files.count) - changed.count
      notice = [
        failedCount > 1 ? L("Files not changed: \(failedCount)") : nil,
        result.failedPath, message(for: error),
      ].compactMap { $0 }.joined(separator: "\n")
    }
    guard !changed.isEmpty else {
      changingPaths = false
      refresh()
      return
    }
    landing = false
    let removedPaths = undo == nil ? originals : Set(changed.compactMap(\.destination))
    let openedItemChanged = original.map(removedPaths.contains) == true
    updateTabPaths { path in
      guard removedPaths.contains(path) else { return path }
      let change = changed.first { undo == nil ? $0.original == path : $0.destination == path }
      return undo == nil ? change?.destination : change?.original
    }
    let restorePrevious = undo.flatMap { saved in
      saved.previous.flatMap { originals.contains($0) && current == saved.after ? $0 : nil }
    }
    if openedItemChanged {
      otherDocument = nil
      session?.close()
      setMode(.reading)
      readingHeader = nil
      readingSnapshot = nil
    }
    if var undo {
      item.finishUndo()
      undo.changes.removeAll { originals.contains($0.original) }
      if !undo.changes.isEmpty { item.recordUndo(.documents(undo)) }
    }
    item.settings.applyDocumentChanges(changed, restoring: undo?.settings)
    item.persist(in: preferences.defaults)
    let selectedBefore = listSelection.paths
    do {
      let next = try await browser.refresh { _, _, _ in }
      guard self.browser === browser else { return }
      apply(next)
    } catch {
      snapshot.notes.removeAll { removedPaths.contains($0.path) }
      snapshot.otherFiles.removeAll { removedPaths.contains($0.path) }
      makeRows()
      notice = message(for: error)
    }
    if openedItemChanged || restorePrevious != nil {
      let related = changed.first {
        undo == nil ? $0.original == original : $0.destination == original
      }
      let relocated = restorePrevious ?? (undo == nil ? related?.destination : related?.original)
      let nextOrder = listOrder
      let visible = Set(nextOrder)
      let index = original.flatMap { order.firstIndex(of: $0) } ?? 0
      let neighbor =
        order.dropFirst(index).first(where: visible.contains) ?? order.prefix(index).last(
          where: visible.contains) ?? nextOrder.first
      let target = relocated.flatMap { visible.contains($0) ? $0 : nil } ?? neighbor
      if let target {
        switching = false
        await select(target, auto: true, opening: target == relocated ? .folio : .preference)
        switching = true
        if target == relocated, session?.isOpen == true {
          setMode(undo?.previousMode ?? oldMode, takesFocus: false)
        }
      } else {
        listSelection = NoteListSelection()
      }
    }
    if let undo {
      if undo.changes.count > 1, restorePrevious != nil || openedItemChanged {
        listSelection.selectAll(listOrder.filter(originals.contains), current: current)
      }
      showSuccess(
        undo.isTrash ? L("Restored: \(changed.count)") : L("Move undone"),
        symbol: "arrow.uturn.backward")
    } else {
      let batch = DocumentUndo(
        changes: changed, settings: previous, previous: original,
        previousMode: oldMode, after: current)
      let undoID = item.recordUndo(.documents(batch))
      if let selection = selectedBefore, !selection.isDisjoint(with: originals) {
        let remaining = selection.subtracting(originals).union(changed.compactMap(\.destination))
        let visible = listOrder.filter(remaining.contains)
        if visible.count > 1 {
          listSelection.selectAll(visible, current: current)
        } else if visible.isEmpty {
          listSelection = NoteListSelection()
        }
      }
      let count = changed.count.formatted(.number.locale(Language.locale))
      let text: String
      if let folder {
        let target = folder.isEmpty ? item.name : (folder as NSString).lastPathComponent
        text = L("Moved \(count) to \(target)")
      } else {
        text = L("Moved to Trash: \(count)")
      }
      successToast.show(
        text, symbol: folder == nil ? "trash" : "folder",
        enabled: preferences.showSuccessMessages, duration: .seconds(8),
        undo: { [weak self, weak item] in
          guard let self, let item else { return }
          Task { await self.undoMove(in: item, id: undoID) }
        })
    }
    changingPaths = false
    scheduleRefresh()
  }

  func relocate(
    in item: OpenVault, source: String, destination: String, undo: VaultMove? = nil,
    relativeTo target: String? = nil, placement: FolderDrop.Placement = .inside,
    undoOrder: [FolderOrderUndo] = []
  ) async {
    guard !switching, openVaults.contains(where: { $0 === item }), source != destination else {
      return
    }
    let root = item.vault.root
    let sourcePath = root.appending(path: source).path
    let targetPath = root.appending(path: destination).path
    for other in openVaults where other !== item {
      let nested = other.vault.root.path
      guard nested.hasPrefix(root.path + "/") else { continue }
      if sourcePath == nested || sourcePath.hasPrefix(nested + "/")
        || nested.hasPrefix(sourcePath + "/") || targetPath == nested
        || targetPath.hasPrefix(nested + "/")
      {
        notice = message(for: VaultError.locked)
        return
      }
    }
    let active = item === activeVault
    if active && blocksOpenEditor([source]) { return }
    switching = true
    pendingFolder = PendingFolderChange(
      in: item, folders: active ? snapshot.folders : item.folders,
      source: source, destination: destination)
    defer {
      pendingFolder = nil
      switching = false
      if active {
        changingPaths = false
        refresh()
      }
    }
    if active {
      guard await flush() else { return }
      await pauseScanningForFileChange()
    }
    do {
      let move = try await Task.detached(priority: .userInitiated) { [vault = item.vault] in
        try vault.move(source, to: destination, expecting: undo)
      }.value
      guard openVaults.contains(where: { $0 === item }) else { return }
      pendingFolder = nil
      item.cancelScan()
      let sourceParent = (source as NSString).deletingLastPathComponent
      let parent = (destination as NSString).deletingLastPathComponent
      let previousOrder = item.settings.folderOrder
      let folders = active ? snapshot.folders : item.folders
      let siblings: [String]
      if target != nil {
        siblings = visibleFolderRows(
          folders, expanded: item.settings.expandedFolders, folderOrder: previousOrder
        ).map(\.path).filter { ($0 as NSString).deletingLastPathComponent == parent }
      } else {
        siblings = []
      }
      let restorable = undoOrder.filter { previousOrder[$0.parent] == $0.after }
      item.settings.apply(move)
      if let target, move.isDirectory, placement != .inside,
        (target as NSString).deletingLastPathComponent == parent,
        let index = siblings.firstIndex(of: target)
      {
        var order = siblings
        order.insert(destination, at: placement == .before ? index : index + 1)
        item.settings.folderOrder[parent] = order
      }
      for entry in restorable { item.settings.folderOrder[entry.parent] = entry.previous }
      let orderUndo = Set([sourceParent, parent]).compactMap { key -> FolderOrderUndo? in
        let previous = previousOrder[key]
        let after = item.settings.folderOrder[key]
        return previous == after
          ? nil : FolderOrderUndo(parent: key, previous: previous, after: after)
      }
      if move.isDirectory {
        if !active { item.applyFolderMove(move) }
        item.isExpanded = true
        var folder = parent
        while !folder.isEmpty {
          item.settings.expandedFolders.insert(folder)
          folder = (folder as NSString).deletingLastPathComponent
        }
      }
      item.persist(in: preferences.defaults)
      if active {
        updateTabPaths(move.relocated)
        listingRevision += 1
        if move.isDirectory {
          snapshot.folders = snapshot.folders.map(move.relocated)
          snapshot.attachments.applyFolderMove(move)
          item.folders = snapshot.folders
        }
        snapshot.notes = snapshot.notes.map { $0.relocated(by: move) }
        snapshot.otherFiles = snapshot.otherFiles.map { $0.relocated(by: move) }
        snapshot.updateRelatedNotes()
        if case .folder(let path) = filter { filter = .folder(move.relocated(path)) }
        listSelection.apply(move)
        makeRows()
        item.folderCounts = rows.folderCounts
        if let path = current, move.relocated(path) != path {
          let previousMode = mode
          otherDocument = nil
          session?.close()
          setMode(.reading)
          switching = false
          await select(move.relocated(path), auto: true)
          if session?.isOpen == true { setMode(previousMode, takesFocus: false) }
        } else if let session, session.isOpen, session.path == nil,
          move.relocated(session.folder) != session.folder
        {
          session.new(in: move.relocated(session.folder))
          setMode(.visual)
        }
      } else {
        item.refreshFolders()
      }
      if undo != nil {
        item.finishUndo()
        showSuccess(L("Move undone"), symbol: "arrow.uturn.backward")
      } else {
        let undoID = item.recordUndo(.relocation(move, orderUndo))
        let renamed = (source as NSString).deletingLastPathComponent == parent
        let target = parent.isEmpty ? item.name : (parent as NSString).lastPathComponent
        successToast.show(
          renamed ? L("Name changed") : L("Moved to \(target)"),
          symbol: renamed ? "pencil" : "folder", enabled: preferences.showSuccessMessages,
          duration: .seconds(7),
          undo: { [weak self, weak item] in
            guard let self, let item else { return }
            Task { await self.undoMove(in: item, id: undoID) }
          })
      }
    } catch { notice = message(for: error) }
  }

  func addFolder(_ name: String) async {
    guard !switching else { return }
    let name = name.precomposedStringWithCanonicalMapping
    guard let vault, let item = activeVault, !name.isEmpty, !name.hasPrefix("."),
      !name.contains("/"), !name.contains(":"), !name.contains("\0")
    else {
      notice = L("Enter a valid folder name.")
      return
    }
    let path = filter.path.isEmpty ? name : filter.path + "/" + name
    switching = true
    pendingFolder = PendingFolderChange(in: item, folders: snapshot.folders, destination: path)
    defer {
      switching = false
      pendingFolder = nil
    }
    do {
      try await Task.detached(priority: .userInitiated) { try vault.createFolder(path) }.value
      guard self.activeVault === item else { return }
      listingRevision += 1
      if !snapshot.folders.contains(path) { snapshot.folders.append(path) }
      item.folders = snapshot.folders
      item.isExpanded = true
      revealAncestors(of: path)
      if indexing { refreshRequested = true }
      pendingFolder = nil
      switching = false
      await selectScope(.folder(path))
      refresh()
      showSuccess(L("Folder created"), symbol: "folder.badge.plus")
    } catch { notice = message(for: error) }
  }

  func follow(_ target: String) {
    follow(target, from: current ?? "")
  }

  func chooseLinkedFile(_ path: String) {
    guard let choice = linkChoice, choice.paths.contains(path) else { return }
    linkChoice = nil
    openAttachment(path, fragment: NoteResolver.split(choice.target).fragment, from: current ?? "")
  }

  func follow(_ target: String, from source: String) {
    if isNoteWindow, let libraryOwner {
      libraryOwner.follow(target, from: source)
      return
    }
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
    let (name, fragment) = NoteResolver.split(target)
    if let url = URL(string: target), url.isFileURL,
      url.host().map({ $0.isEmpty || $0 == "localhost" }) ?? true,
      let path = vaultPath(url), path.vaultFileKind != nil
    {
      openAttachment(path, fragment: fragment, from: source)
      return
    }
    if let kind = name.vaultFileKind, kind != .markdown {
      if let url = attachmentURL(name: name, from: source, vault: vault), let path = vaultPath(url)
      {
        openAttachment(path, fragment: fragment, from: source)
      } else {
        let matches = snapshot.otherFiles.map(\.path).filter {
          ($0 as NSString).lastPathComponent.caseInsensitiveCompare(name) == .orderedSame
        }
        if matches.count > 1 {
          linkChoice = LinkChoice(target: target, paths: matches)
        } else {
          notice = L("The linked note or attachment was not found.")
        }
      }
      return
    }
    let options = NoteResolver(snapshot.notes).resolve(target, from: source)
    if options.count == 1 {
      Task { await select(options[0], fragment: fragment) }
    } else if options.count > 1 {
      linkChoice = LinkChoice(target: target, paths: options)
    } else if (name as NSString).pathExtension.isEmpty, !name.isEmpty,
      let url = attachmentURL(name: name + ".pdf", from: source, vault: vault),
      let path = vaultPath(url)
    {
      openAttachment(path, fragment: fragment, from: source)
    } else if let url = attachmentURL(name: name, from: source, vault: vault) {
      if Self.imageTypes.contains(url.pathExtension.lowercased()) {
        showImage(url, in: source)
      } else {
        NSWorkspace.shared.activateFileViewerSelecting([url])
      }
    } else {
      notice = L("The linked note or attachment was not found.")
    }
  }

  func vaultPath(_ url: URL) -> String? {
    guard let vault, url.isFileURL else { return nil }
    let prefix = vault.root.path.precomposedStringWithCanonicalMapping + "/"
    let path = url.path.precomposedStringWithCanonicalMapping
    guard path.hasPrefix(prefix) else { return nil }
    return String(path.dropFirst(prefix.count))
  }

  func openAttachment(_ path: String, fragment: String?, from source: String) {
    guard let session else { return }
    let back = current ?? (source.isEmpty ? nil : source)
    Task {
      guard self.session === session else { return }
      await select(path, fragment: fragment, source: back)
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
    let folder =
      source.isEmpty && session?.path == nil
      ? session?.folder ?? "" : (source as NSString).deletingLastPathComponent
    for origin in folder.isEmpty ? [""] : [folder, ""] {
      guard let relative = NoteResolver.relativePath(name, in: origin),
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
    guard next == .reading || preview == nil else { return }
    if let insertion = imageInsertion, next != mode || insertion.documentID != session?.documentID {
      imageInsertion = nil
    }
    editor.commitComposition()
    visual?.controller.commitComposition()
    if next != .visual { visual = nil }
    fragment = nil
    // Reading and visual editing have the same layout, so switching keeps the place.
    carriedOffset =
      takesFocus && block == nil && mode != next && mode != .source && next != .source
      ? pageOffset : nil
    let alreadyInSource = mode == .source
    sourceFocusID = nil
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
      if !alreadyInSource || !editor.focus() { sourceFocusID = session.documentID }
    }
  }

  func focusMountedSource(_ documentID: String) {
    if let range = pendingSourceSelection, mode == .source, session?.documentID == documentID {
      pendingSourceSelection = nil
      editor.restoreSelection(range)
    }
    guard sourceFocusID == documentID, mode == .source, session?.documentID == documentID else {
      return
    }
    if editor.focus() { sourceFocusID = nil }
  }

  func performEditor(_ edit: EditorAction) {
    if let json = preview?.json {
      json.perform(edit)
      return
    }
    if preview != nil {
      switch edit {
      case .find: pdf?.showFind()
      case .findNext: pdf?.find()
      case .findPrevious: pdf?.find(previous: true)
      default: break
      }
      return
    }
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
    case .preferences: library.openSettings()
    case .newTab: Task { await focusedPane.newTab() }
    case .tab1, .tab2, .tab3, .tab4, .tab5, .tab6, .tab7, .tab8, .tab9:
      guard let index = action.tabIndex, tabs.indices.contains(index), canChangeTabs else { return }
      let id = tabs[index].id
      Task { await selectTab(id) }
    case .openVault: chooseVault()
    case .newVault: chooseNewVault()
    case .openNote: chooseFile()
    case .newNote: Task { await focusedPane.newNote() }
    case .newWorkbook:
      if vault == nil { chooseVault() } else { showWorkbookName = true }
    case .save:
      guard !switching, let session, page == nil, preview == nil else { return }
      let id = spreadsheet?.id ?? session.documentID
      Task {
        guard self.session === session, id == (spreadsheet?.id ?? session.documentID),
          await flush(), self.session === session, id == (spreadsheet?.id ?? session.documentID),
          current != nil
        else { return }
        showSuccess(L("Saved"))
      }
    case .history: Task { await showHistory() }
    case .back, .forward: Task { await navigateHistory(back: action == .back) }
    case .pin: if let current { togglePin(current) }
    case .trash:
      guard canTrashSelection, let item = activeVault else { return }
      let targets = selectedDocuments()
      Task { await changeDocuments(targets, in: item, movingTo: nil) }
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
    case .preview: if !isNoteWindow { setMode(reading ? .visual : .reading) }
    case .source: setMode(mode == .source ? .visual : .source)
    case .absoluteReference: spreadsheet?.grid?.toggleReferenceLock()
    case .cellFormat:
      if let sheet = spreadsheet, let drawing = sheet.selectedDrawing {
        sheet.editDrawing(drawing.id)
      } else {
        spreadsheet?.showingFormat = true
      }
    case .pdfZoomIn, .pdfZoomOut:
      guard !switching, let pdf, pdf.canZoom else { return }
      pdf.zoom(inward: action == .pdfZoomIn)
    default:
      if let spreadsheet {
        guard spreadsheet.selectedDrawingID == nil else { return }
        if action == .bold { spreadsheet.toggleBold() }
        if action == .italic { spreadsheet.toggleItalic() }
      } else if let edit = action.editorAction {
        performEditor(edit)
      }
    }
  }
}
