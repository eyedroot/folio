import AppKit
import FolioCore
import FolioStrings

/// Only visible panes own editors. An inactive tab reopens the current disk version.
struct DocumentTab: Identifiable {
  let id = UUID()
  var path: String?
  var mode: DocumentMode = .reading
  var offset: CGFloat = 0
  var sourceSelection: NSRange?
  var draftFolder: String?
}

extension Workspace {
  var library: Workspace { libraryOwner ?? self }
  var focusedPane: Workspace { rightFocused ? rightPane ?? self : self }
  var split: Bool { !isNoteWindow && library.rightPane != nil }
  var showsTabs: Bool { !isNoteWindow && (split || tabs.count > 1) }
  var currentTab: DocumentTab { tabs[tabIndex] }
  var canChangeTabs: Bool {
    !isNoteWindow && session != nil && !switching && !changingTabs && !library.switching
      && !editor.isComposing && visual?.controller.isComposing != true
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

  private func transition(to target: DocumentTab) async {
    guard let session, canChangeTabs else { return }
    if let path = target.path, focusOtherEditor(of: path) { return }
    changingTabs = true
    defer { changingTabs = false }
    let selection = mode == .source ? editor.selection : nil
    let previousOffset = pageOffset
    guard await leaveDocument(), self.session === session, !session.dirty, !session.saving,
      !switching
    else { return }
    tabs[tabIndex].path = current
    tabs[tabIndex].mode = mode
    tabs[tabIndex].offset = previousOffset
    tabs[tabIndex].sourceSelection = selection
    tabs[tabIndex].draftFolder = session.isOpen && current == nil ? session.folder : nil
    mainWindow?.makeFirstResponder(nil)
    if let path = target.path {
      await select(path, opening: .folio, restoringTab: true)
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
      for index in pane.tabs.indices where index != pane.tabIndex {
        if let path = pane.tabs[index].path {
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
      guard saved, activeVault === item, destination.takeNote(from: self) else { return }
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

  private func takeNote(from source: Workspace) -> Bool {
    guard let session, let origin = source.session,
      origin.vault.identifier == session.vault.identifier,
      !session.dirty, !session.saving, !origin.dirty, !origin.saving,
      !source.editor.isComposing, source.visual?.controller.isComposing != true
    else { return false }
    if let document = origin.savedDocument {
      let selection = source.mode == .source ? source.editor.selection : nil
      clearDocument()
      session.open(document)
      setMode(source.mode, parsed: source.visual?.document, takesFocus: false)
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
      takeNote(from: pane)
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
