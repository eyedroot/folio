import AppKit
import FolioCore
import FolioStrings

struct NoteListSelection {
  // nil follows the open document. An empty set means the last selected row was deselected.
  private(set) var paths: Set<String>?
  private(set) var anchor: String?
  private(set) var lead: String?

  func targets(current: String?, clicked: String? = nil) -> Set<String> {
    let selected = paths ?? current.map { [$0] } ?? []
    if let clicked, !selected.contains(clicked) { return [clicked] }
    return selected
  }

  mutating func click(
    _ path: String, current: String?, order: [String], modifiers: NSEvent.ModifierFlags
  ) {
    guard modifiers.contains(.shift) || modifiers.contains(.command) else {
      self = NoteListSelection()
      return
    }
    guard let end = order.firstIndex(of: path) else { return }
    let initial = current.flatMap { order.contains($0) ? $0 : nil }
    var selected = targets(current: initial)
    if modifiers.contains(.shift) {
      let start = (anchor ?? initial).flatMap { order.firstIndex(of: $0) } ?? end
      if !modifiers.contains(.command) { selected.removeAll() }
      selected.formUnion(order[min(start, end)...max(start, end)])
      anchor = order[start]
      lead = path
    } else {
      if !selected.insert(path).inserted { selected.remove(path) }
      lead = selected.contains(path) ? path : order.last(where: selected.contains)
      anchor = lead
    }
    paths = selected
  }

  mutating func selectAll(_ order: [String], current: String?) {
    paths = Set(order)
    anchor = current.flatMap { paths?.contains($0) == true ? $0 : nil } ?? order.first
    lead = anchor
  }

  mutating func apply(_ move: VaultMove) {
    guard let paths else { return }
    self.paths = Set(paths.map(move.relocated))
    lead = lead.map(move.relocated)
    anchor = anchor.map(move.relocated)
  }

  mutating func retainVisible(_ visible: (String) -> Bool) {
    guard let paths else { return }
    let remaining = paths.filter(visible)
    self.paths = remaining
    if let lead, !remaining.contains(lead) { self.lead = nil }
    if let anchor, !remaining.contains(anchor) { self.anchor = self.lead }
  }
}

extension Workspace {
  func trashTitle(count: Int) -> String {
    count > 1
      ? L("Move to Trash (\(count.formatted(.number.locale(Language.locale))))")
      : L("Move to Trash")
  }

  var listCursor: String? { listSelection.paths == nil ? focusedPane.current : listSelection.lead }
  var listOrder: [String] { visibleSections.flatMap { $0.notes.map(\.path) } }
  var listSelectionCount: Int { listSelection.paths?.count ?? 0 }

  func isSelectedInList(_ path: String) -> Bool {
    listSelection.paths?.contains(path) ?? (focusedPane.current == path)
  }

  func selectedDocuments(clicked: String? = nil) -> [NoteSummary] {
    let targets = listSelection.targets(current: focusedPane.current, clicked: clicked)
    guard !targets.isEmpty, state.options(for: filter).layout != .attachments else { return [] }
    if targets.count == 1, let path = targets.first, let note = rows.all[path],
      filter.contains(path, note: note, pins: state.pins)
    {
      return [note]
    }
    return visibleSections.flatMap { $0.notes.filter { targets.contains($0.path) } }
  }

  func clickInList(_ path: String, modifiers: NSEvent.ModifierFlags) {
    guard !switching else { return }
    if path.vaultFileKind == .markdown,
      modifiers.intersection([.command, .shift, .option, .control]) == .command
    {
      let item = activeVault
      Task {
        guard activeVault === item else { return }
        await openNoteWindow(path)
      }
      return
    }
    guard !modifiers.isDisjoint(with: [.command, .shift]) else {
      selectFromList(path)
      return
    }
    mainWindow?.makeFirstResponder(nil)
    listSelection.click(path, current: focusedPane.current, order: listOrder, modifiers: modifiers)
    if listSelectionCount == 1, let path = listCursor, focusedPane.current != path {
      selectFromList(path, automatic: true)
    }
  }

  func selectAllInList() {
    guard !switching, !focusMode, state.options(for: filter).layout != .attachments else { return }
    mainWindow?.makeFirstResponder(nil)
    listSelection.selectAll(listOrder, current: focusedPane.current)
  }
}

extension Workspace {
  var listAcceptsCommands: Bool {
    guard !switching, !focusMode, search == nil, gallery == nil, session != nil,
      mainWindow?.attachedSheet == nil, state.options(for: filter).layout != .attachments
    else { return false }
    let responder = mainWindow?.firstResponder
    return !(responder is NSTextView) && leavesArrowsToList(responder)
  }

  var canTrashSelection: Bool {
    guard listAcceptsCommands, !openingListItem else { return false }
    if let paths = listSelection.paths { return !paths.isEmpty }
    guard let current = focusedPane.current, let note = rows.all[current] else { return false }
    return filter.contains(current, note: note, pins: state.pins)
  }

  func handleListCommand(_ event: NSEvent) -> Bool {
    guard listAcceptsCommands else { return false }
    let flags = event.modifierFlags.intersection([.command, .option, .shift, .control])
    if flags.isEmpty, event.keyCode == 53, listSelection.paths != nil {
      listSelection = NoteListSelection()
      return true
    }
    if flags == .command, event.keyCode == 0 {
      selectAllInList()
      return true
    }
    if flags == .command, event.keyCode == 6, let item = activeVault,
      let undo = item.latestUndo
    {
      if !event.isARepeat { Task { await undoMove(in: item, id: undo.id) } }
      return true
    }
    return false
  }

  func exitFocusModeIfPossible() -> Bool {
    guard focusMode, search == nil, gallery == nil, mainWindow?.attachedSheet == nil,
      !editor.isComposing, !editor.isShowingSlashMenu,
      visual?.controller.isComposing != true, visual?.controller.isShowingSlashMenu != true,
      visual?.showLink != true, NSEvent.pressedMouseButtons == 0
    else { return false }
    let field = mainWindow?.firstResponder as? NSTextView
    guard field?.hasMarkedText() != true else { return false }
    if let reader = pdf, reader.showsFind {
      reader.closeFind()
      return true
    }
    if let scroll = field?.enclosingScrollView, scroll.isFindBarVisible {
      scroll.isFindBarVisible = false
      return true
    }
    guard field?.isFieldEditor != true else { return false }
    focusMode = false
    return true
  }
}
