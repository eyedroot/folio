import AppKit
import FolioCore
import FolioStrings

/// Only visible panes own editors. An inactive tab reopens the current disk version.
struct DocumentTab: Identifiable {
  let id = UUID()
  var path: String?
  var mode: DocumentMode = .reading
  var offset: CGFloat = 0
  var pdfPage: Int?
  var sourceSelection: NSRange?
  var draftFolder: String?
  var backHistory: [String] = []
  var forwardHistory: [String] = []
}

extension Workspace {
  var library: Workspace { libraryOwner ?? self }
  var focusedPane: Workspace { rightFocused ? rightPane ?? self : self }
  var split: Bool { !isNoteWindow && library.rightPane != nil }
  var showsTabs: Bool { !isNoteWindow && (split || tabs.count > 1) }
  var usesTabShortcuts: Bool { !isNoteWindow && tabs.count > 1 }
  var currentTab: DocumentTab { tabs[tabIndex] }
  var canGoBack: Bool { !currentTab.backHistory.isEmpty }
  var canGoForward: Bool { !currentTab.forwardHistory.isEmpty }
  var canNavigateHistory: Bool {
    canChangeTabs && !library.openingAuxiliary && !library.openingListItem
  }

  func navigateHistory(back: Bool) async {
    guard canNavigateHistory, let previous = current else { return }
    let tab = currentTab
    guard let path = (back ? tab.backHistory : tab.forwardHistory).last else { return }
    await select(path, opening: .folio, navigatingHistory: true)
    guard currentTab.id == tab.id, current == path,
      (back ? currentTab.backHistory : currentTab.forwardHistory).last == path
    else { return }
    if back {
      tabs[tabIndex].backHistory.removeLast()
      tabs[tabIndex].forwardHistory.append(previous)
    } else {
      tabs[tabIndex].forwardHistory.removeLast()
      tabs[tabIndex].backHistory.append(previous)
    }
  }

  var canChangeTabs: Bool {
    !isNoteWindow && session != nil && !switching && !changingTabs && !library.switching
      && !editor.isComposing && visual?.controller.isComposing != true
      && (mainWindow?.firstResponder as? NSTextView)?.hasMarkedText() != true
      && mainWindow?.attachedSheet == nil
  }

  func focusPane() {
    guard !isNoteWindow else { return }
    let right = library.rightPane === self
    guard library.rightFocused != right else { return }
    if (mainWindow?.firstResponder as? NSTextView)?.hasMarkedText() != true {
      mainWindow?.makeFirstResponder(nil)
    }
    library.rightFocused = right
    library.listSelection = NoteListSelection()
  }

  func path(for tab: DocumentTab) -> String? {
    tab.id == currentTab.id ? current : tab.path
  }

  func canMoveTab(_ tab: DocumentTab) -> Bool {
    if currentTab.id == tab.id { return current != nil || session?.isOpen == true }
    return tab.path != nil || tab.draftFolder != nil
  }

  func newTab(opening path: String? = nil) async {
    guard canChangeTabs, !library.openingAuxiliary else { return }
    focusPane()
    if let path {
      if focusOtherEditor(of: path) || path == current { return }
      if let open = tabs.first(where: { self.path(for: $0) == path }) {
        await selectTab(open.id)
        return
      }
    }
    await transition(to: DocumentTab(path: path, mode: preferences.defaultMode))
  }

  func selectTab(_ id: UUID) async {
    guard canChangeTabs, !library.openingAuxiliary, let tab = tabs.first(where: { $0.id == id })
    else { return }
    focusPane()
    guard tab.id != currentTab.id else { return }
    await transition(to: tab)
  }

  private func snapshotTab() -> DocumentTab {
    var tab = currentTab
    tab.path = current
    tab.mode = mode
    tab.offset = pageOffset
    tab.pdfPage = pdf?.pageNumber
    tab.sourceSelection = mode == .source ? editor.selection : nil
    tab.draftFolder = session?.isOpen == true && current == nil ? session?.folder : nil
    return tab
  }

  func moveTab(_ id: UUID, to destination: TabDestination, at point: NSPoint? = nil) async {
    let root = library
    guard let item = activeVault, canChangeTabs, !root.openingAuxiliary, !root.openingListItem,
      showsTabs, tabs.contains(where: { $0.id == id && canMoveTab($0) }),
      destination == .window || !split || (destination == .right) == (self === root)
    else { return }
    let previous = currentTab.id
    if previous != id { await selectTab(id) }
    guard currentTab.id == id, activeVault === item, canChangeTabs,
      !root.openingAuxiliary, !root.openingListItem
    else { return }
    if destination == .left && !split {
      await splitKeepingCurrentOnLeft(item: item, previous: previous)
      return
    }

    let target: Workspace
    switch destination {
    case .window: target = root.makeAuxiliary(item: item, window: true)
    case .right: target = root.rightPane ?? root.makeAuxiliary(item: item, window: false)
    case .left: target = root
    }
    guard target.isNoteWindow || target.canChangeTabs else { return }
    do {
      root.openingAuxiliary = true
      defer { root.openingAuxiliary = false }
      guard await leaveDocument(), await target.leaveDocument(), activeVault === item,
        currentTab.id == id, !hasPendingEdits, !target.hasPendingEdits, !switching,
        !target.switching
      else { return }
      let moved = snapshotTab()
      let replaced = target.snapshotTab()
      var visualDocument: VisualDocument?
      if target.isNoteWindow, reading, let session, session.isOpen {
        let revision = session.revision
        visualDocument = await Task.detached(priority: .userInitiated) { [text = session.text] in
          VisualDocument(text)
        }.value
        guard revision == session.revision, !hasPendingEdits, activeVault === item else { return }
      }
      guard target.takeDocument(from: self, parsed: visualDocument) else { return }
      if destination == .window {
        let detached = NoteEditorWindow(model: target)
        root.noteWindows.append(detached)
        detached.present(near: point)
      } else {
        if replaced.path != nil || replaced.draftFolder != nil {
          target.tabs[target.tabIndex] = replaced
          if let path = moved.path, let index = target.tabs.firstIndex(where: { $0.path == path }) {
            target.tabIndex = index
            target.tabs[index] = moved
          } else {
            target.tabs.append(moved)
            target.tabIndex = target.tabs.count - 1
          }
        } else {
          target.tabs[target.tabIndex] = moved
        }
        if destination == .right { root.rightPane = target }
      }
    }
    if previous != id { await selectTab(previous) }
    await closeTab(id)
    if destination != .window, root.rightPane === target || root === target { target.focusPane() }
  }

  private func splitKeepingCurrentOnLeft(item: OpenVault, previous: UUID) async {
    let remaining = tabs.filter { $0.id != currentTab.id }
    guard !remaining.isEmpty else { return }
    let index = remaining.firstIndex(where: { $0.id == previous }) ?? max(0, tabIndex - 1)
    let other = remaining[index]
    let pane = makeAuxiliary(item: item, window: false)
    openingAuxiliary = true
    defer { openingAuxiliary = false }
    await pane.transition(to: other)
    guard activeVault === item, pane.currentTab.id == other.id else {
      notice = pane.notice
      return
    }
    pane.tabs = remaining
    pane.tabIndex = index
    let kept = currentTab
    tabIndex = 0
    tabs = [kept]
    rightPane = pane
    focusPane()
  }

  private func transition(to target: DocumentTab) async {
    guard let session, canChangeTabs else { return }
    if let path = target.path, focusOtherEditor(of: path) { return }
    changingTabs = true
    defer { changingTabs = false }
    guard await leaveDocument(), self.session === session, !session.dirty, !session.saving,
      !switching
    else { return }
    tabs[tabIndex] = snapshotTab()
    mainWindow?.makeFirstResponder(nil)
    if let path = target.path {
      await select(
        path, fragment: target.pdfPage.map { "page=\($0)" }, opening: .folio, restoringTab: true)
      guard self.session === session, current == path, !session.dirty else { return }
      if session.isOpen {
        if target.mode != mode { setMode(target.mode, takesFocus: false) }
        carriedOffset = target.offset
        pendingSourceSelection = target.sourceSelection
      }
    } else {
      clearDocument()
      if let folder = target.draftFolder {
        session.new(in: folder)
        setMode(.visual)
      }
    }
    library.listSelection = NoteListSelection()
    if let index = tabs.firstIndex(where: { $0.id == target.id }) {
      tabIndex = index
    } else {
      tabs.append(target)
      tabIndex = tabs.count - 1
    }
  }

  func closeTab(_ id: UUID) async {
    guard canChangeTabs, !library.openingAuxiliary,
      let index = tabs.firstIndex(where: { $0.id == id })
    else { return }
    if tabs.count == 1 {
      if let owner = libraryOwner {
        await owner.closeRightPane()
      } else if let rightPane {
        await closeLeftPane(keeping: rightPane)
      }
      return
    }
    if id == currentTab.id {
      let candidates = tabs[..<index].reversed() + Array(tabs[(index + 1)...])
      if let next = candidates.first(where: { tab in
        guard let path = tab.path else { return true }
        return !library.auxiliaryEditors.contains { $0 !== self && $0.current == path }
          && libraryOwner?.current != path
      }) {
        await selectTab(next.id)
        guard currentTab.id != id else { return }
      } else {
        guard await leaveDocument(), session?.dirty != true, currentTab.id == id else { return }
        clearDocument()
        tabIndex = index == 0 ? 1 : index - 1
        tabs[tabIndex] = DocumentTab()
      }
    }
    guard let removed = tabs.firstIndex(where: { $0.id == id }) else { return }
    if removed < tabIndex { tabIndex -= 1 }
    tabs.remove(at: removed)
  }

  func updateTabPaths(_ change: (String) -> String?) {
    for pane in [self, rightPane].compactMap({ $0 }) {
      for index in pane.tabs.indices {
        pane.tabs[index].backHistory = pane.tabs[index].backHistory.compactMap(change)
        pane.tabs[index].forwardHistory = pane.tabs[index].forwardHistory.compactMap(change)
        if index != pane.tabIndex, let path = pane.tabs[index].path {
          pane.tabs[index].path = change(path)
        }
      }
    }
  }

  func openFromLibrary(_ path: String, automatic: Bool = false, revealFolder: Bool = false) async {
    guard !openingAuxiliary, !focusedPane.changingTabs else { return }
    let pane =
      path.vaultFileKind == .markdown && !preferences.opensExternally(path)
      ? focusedPane : self
    pane.focusPane()
    search = nil
    if let tab = pane.tabs.first(where: { pane.path(for: $0) == path }),
      tab.id != pane.currentTab.id
    {
      await pane.selectTab(tab.id)
      return
    }
    await pane.select(path, auto: automatic, revealFolder: revealFolder)
  }

  func focusOtherEditor(of path: String) -> Bool {
    if let window = library.noteWindows.first(where: {
      $0.model !== self && $0.model.current == path
    }) {
      window.present()
      return true
    }
    if let other = libraryOwner == nil ? rightPane : libraryOwner,
      !isNoteWindow, other.current == path
    {
      other.focusPane()
      return true
    }
    return false
  }

  func openOnRight(_ path: String) async {
    guard libraryOwner == nil, let item = activeVault, canChangeTabs, !openingAuxiliary,
      path.vaultFileKind == .markdown, !focusOtherEditor(of: path)
    else { return }
    if current == path {
      let destination = rightPane ?? makeAuxiliary(item: item, window: false)
      if destination.current != nil || destination.session?.isOpen == true {
        let old = destination.currentTab.id
        await destination.newTab()
        guard destination.currentTab.id != old, self.current == path, activeVault === item else {
          return
        }
      }
      openingAuxiliary = true
      let saved = await leaveDocument()
      openingAuxiliary = false
      guard saved, activeVault === item, destination.takeDocument(from: self) else { return }
      rightPane = destination
      focusPane()
      if tabs.count > 1 { await closeTab(currentTab.id) }
      return
    }
    if let rightPane {
      if rightPane.current == nil && rightPane.session?.isOpen != true {
        await rightPane.select(path, opening: .folio)
      } else {
        await rightPane.newTab(opening: path)
      }
      if rightPane.current == path { rightPane.focusPane() }
      return
    }
    openingAuxiliary = true
    defer { openingAuxiliary = false }
    let pane = makeAuxiliary(item: item, window: false)
    await pane.select(path, opening: .folio)
    guard activeVault === item else { return }
    guard pane.current == path, current != path else {
      notice = pane.notice
      return
    }
    mainWindow?.makeFirstResponder(nil)
    rightPane = pane
    pane.focusPane()
  }

  private func takeDocument(from source: Workspace, parsed: VisualDocument? = nil) -> Bool {
    guard let session, let origin = source.session,
      origin.vault.identifier == session.vault.identifier,
      !hasPendingEdits, !source.hasPendingEdits
    else { return false }
    if moveOtherDocument(from: source) { return true }
    if let document = origin.savedDocument {
      let selection = source.mode == .source ? source.editor.selection : nil
      clearDocument()
      session.open(document)
      setMode(
        isNoteWindow && source.reading ? .visual : source.mode,
        parsed: parsed ?? source.visual?.document, takesFocus: false)
      carriedOffset = source.pageOffset
      pendingSourceSelection = selection
    } else if origin.isOpen && origin.path == nil {
      clearDocument()
      session.new(in: origin.folder)
      setMode(.visual)
    } else if !origin.isOpen {
      clearDocument()
    } else {
      return false
    }
    source.clearDocument()
    return true
  }

  private func closeLeftPane(keeping pane: Workspace) async {
    guard pane.canChangeTabs else { return }
    openingAuxiliary = true
    defer { openingAuxiliary = false }
    guard await leaveDocument(), await pane.leaveDocument(), rightPane === pane,
      takeDocument(from: pane)
    else { return }
    tabs = pane.tabs
    tabIndex = pane.tabIndex
    pane.tearDown()
    rightPane = nil
    rightFocused = false
  }

  func closeRightPane() async {
    guard let pane = rightPane, pane.canChangeTabs, !openingAuxiliary else { return }
    openingAuxiliary = true
    defer { openingAuxiliary = false }
    guard await pane.leaveDocument(), rightPane === pane, pane.session?.dirty != true else {
      pane.focusPane()
      return
    }
    pane.tearDown()
    rightPane = nil
    rightFocused = false
    listSelection = NoteListSelection()
  }
}
