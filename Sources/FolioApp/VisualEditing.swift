import AppKit
import FolioCore
import FolioEditor
import FolioStrings
import Observation

enum DocumentMode: String, CaseIterable, Identifiable {
  case reading, visual, source
  var id: Self { self }
  var title: String {
    switch self {
    case .reading: L("Reading")
    case .visual: L("Visual Editing")
    case .source: L("Markdown Source")
    }
  }
  var symbol: String {
    switch self {
    case .reading: "book"
    case .visual: "pencil"
    case .source: "chevron.left.forwardslash.chevron.right"
    }
  }
}

@MainActor @Observable
final class VisualEditing {
  let controller = RichTextController()
  let undo = UndoManager()
  let id: String
  private let session: NoteSession
  private(set) var document: VisualDocument
  private(set) var activeBlock: Int?
  var scrollTarget: Int?
  var showLink = false
  /// Blocks below a folded heading. The arrow keys pass over them.
  @ObservationIgnored var hiddenBlocks: Set<Int> = []
  @ObservationIgnored private var fieldIDs: [CellID: Int] = [:]
  @ObservationIgnored private var mediaWidths: [Int: CGFloat] = [:]
  private struct CellID: Hashable {
    let block: Int
    let row: Int
    let column: Int
  }

  init(session: NoteSession, document: VisualDocument? = nil) {
    self.session = session
    id = session.documentID
    self.document = document ?? VisualDocument(session.text)
    if let path = session.path { self.document.showFileTitle(path.noteStem) }
    undo.levelsOfUndo = 80
  }

  func fieldID(_ block: Int, row: Int, column: Int) -> Int {
    let key = CellID(block: block, row: row, column: column)
    if let id = fieldIDs[key] { return id }
    let next = -(fieldIDs.count + 1)
    fieldIDs[key] = next
    return next
  }

  func focusBlock(_ block: Int) { activeBlock = block }

  func clearTableFocus(in window: NSWindow?) {
    guard let activeBlock,
      document.blocks.contains(where: { $0.id == activeBlock && $0.table != nil }),
      !controller.isComposing, let window, window.makeFirstResponder(nil)
    else { return }
    self.activeBlock = nil
    controller.clearFocus()
  }

  func setMediaWidth(_ width: CGFloat?, for block: Int) {
    mediaWidths[block] = width
  }

  func nearbyWidths(for block: Int) -> [CGFloat] {
    let blocks = document.blocks
    guard let origin = blocks.firstIndex(where: { $0.id == block }) else { return [] }
    var widths: [CGFloat] = []
    for distance in 1..<blocks.count {
      for index in [origin - distance, origin + distance] where blocks.indices.contains(index) {
        let neighbor = blocks[index]
        let stored: CGFloat?
        switch neighbor.kind {
        case .image: stored = neighbor.imageWidth.map { CGFloat($0) }
        case .table: stored = neighbor.tableFormat.width.map { CGFloat($0) }
        default: continue
        }
        if let width = mediaWidths[neighbor.id] ?? stored { widths.append(width) }
      }
    }
    return widths
  }

  func move(from block: Int, forward: Bool) {
    guard var index = document.blocks.firstIndex(where: { $0.id == block }) else { return }
    while true {
      index += forward ? 1 : -1
      guard document.blocks.indices.contains(index) else { return }
      let next = document.blocks[index]
      if hiddenBlocks.contains(next.id) { continue }
      switch next.kind {
      case .image, .separator: continue
      case .table:
        guard let table = next.table else { continue }
        focusBlock(next.id)
        scrollTarget = next.id
        let point = TableCell(forward ? 0 : table.rowCount - 1, forward ? 0 : table.columnCount - 1)
        let entry = next.tableFormat.span(at: point).origin
        let field = fieldID(next.id, row: entry.row, column: entry.column)
        controller.focus(id: field, offset: forward ? 0 : nil)
      default: focus(next.id, offset: forward ? 0 : nil)
      }
      return
    }
  }

  func moveCell(_ block: Int, row: Int, column: Int, forward: Bool) {
    guard let current = document.blocks.first(where: { $0.id == block }), let table = current.table
    else { return }
    let step = forward ? 1 : -1
    let start = current.tableFormat.span(at: TableCell(row, column)).origin
    var index = start.row * table.columnCount + start.column + step
    while index >= 0 && index < table.rowCount * table.columnCount {
      let cell = TableCell(index / table.columnCount, index % table.columnCount)
      if current.tableFormat.span(at: cell).origin == cell {
        controller.focus(id: fieldID(block, row: cell.row, column: cell.column))
        return
      }
      index += step
    }
    if forward && document.blocks.last?.id == block {
      writeAtEnd()
    } else {
      move(from: block, forward: forward)
    }
  }

  func focus(_ block: Int, offset: Int? = nil) {
    focusBlock(block)
    scrollTarget = block
    let target =
      document.blocks.first(where: { $0.id == block })?.table != nil
      ? fieldID(block, row: 0, column: 0) : block
    Task { @MainActor [weak self] in
      await Task.yield()
      guard let self, self.activeBlock == block else { return }
      self.controller.focus(id: target, offset: offset)
    }
  }

  private func install(_ next: VisualDocument, title: String) {
    guard id == session.documentID else { return }
    var next = next
    if let path = session.path { next.showFileTitle(path.noteStem) }
    let text = next.markdown
    let previous = document
    document = next
    guard !text.utf8.elementsEqual(session.text.utf8) else { return }
    undo.registerUndo(withTarget: self) { target in
      MainActor.assumeIsolated { target.install(previous, title: title) }
    }
    undo.setActionName(title)
    session.edit(text)
  }

  func edit(_ block: Int, title: String = L("Edit Text"), _ body: (inout VisualBlock) -> Void) {
    var next = document
    next.update(block, body)
    install(next, title: title)
  }

  /// Text typed by the user, which may turn the paragraph into another kind of block.
  func type(_ block: Int, _ value: String) {
    guard let old = document.blocks.first(where: { $0.id == block }) else { return }
    var before = old
    var next = document
    next.update(block) { $0.setContent(value) }
    if next.formCallout(block) {
      install(next, title: L("Callout"))
      focus(block, offset: 0)
      return
    }
    guard !before.applyTypedMarker(),
      var changed = next.blocks.first(where: { $0.id == block }), changed.applyTypedMarker()
    else { return install(next, title: L("Edit Text")) }
    // Undo first brings back the marker that was typed.
    install(next, title: L("Edit Text"))
    if changed.content.contains(where: \.isNewline) {
      let index = document.blocks.firstIndex { $0.id == block }
      next = VisualDocument(next.markdown)
      install(next, title: L("Paragraph Style"))
      if let index, next.blocks.indices.contains(index) { focus(next.blocks[index].id, offset: 0) }
      return
    }
    next.update(block) { $0 = changed }
    let caret = controller.selection?.location ?? 0
    install(next, title: L("Paragraph Style"))
    focus(block, offset: max(0, caret - (value.utf16.count - changed.content.utf16.count)))
  }

  func indentList(_ id: Int, deeper: Bool) {
    var next = document
    if next.indentList(id, deeper: deeper) {
      install(next, title: deeper ? L("Indent") : L("Outdent"))
    }
  }

  func split(_ id: Int, _ left: String, _ right: String) {
    if let block = document.blocks.first(where: { $0.id == id }), case .quote = block.kind {
      // The field still shows the paragraph whose typed marker has just made it a quote.
      let marker = max(0, left.count + right.count - block.content.count)
      let first = String(left.dropFirst(marker))
      type(id, first + "\n" + right)
      if document.blocks.contains(where: { $0.id == id && $0.kind.isQuote }) {
        focus(id, offset: RichTextController.displayLength(first) + 1)
      }
      return
    }
    var next = document
    if right.isEmpty, let target = next.applyTypedLine(id, left) {
      install(next, title: L("Insert Block"))
      if let table = next.blocks.first(where: { $0.id == target })?.table {
        focusBlock(target)
        controller.focusOnMount(
          id: fieldID(target, row: min(1, table.rowCount - 1), column: 0), offset: 0)
      } else {
        focus(target, offset: 0)
      }
      return
    }
    let target = next.split(id, left: left, right: right)
    install(next, title: L("Split Paragraph"))
    if target == id {
      controller.focusOnMount(id: target, offset: 0)
    } else {
      focus(target, offset: 0)
    }
  }

  func join(_ id: Int) {
    guard let index = document.blocks.firstIndex(where: { $0.id == id }) else { return }
    let prior = index == 0 ? "" : document.blocks[index - 1].content
    var next = document
    guard let target = next.joinPrevious(id) else { return }
    install(next, title: L("Join Paragraphs"))
    if target != id, let previous = document.blocks.first(where: { $0.id == target }),
      let table = previous.table
    {
      let end = previous.tableFormat.span(at: TableCell(table.rowCount - 1, table.columnCount - 1))
        .origin
      focusBlock(previous.id)
      controller.focus(id: fieldID(previous.id, row: end.row, column: end.column))
      return
    }
    focus(target, offset: target == id ? 0 : RichTextController.displayLength(prior))
  }

  func writeAtEnd() {
    guard id == session.documentID, !controller.isComposing else { return }
    let target = document.paragraphAtEnd()
    focus(target, offset: 0)
  }

  func writeBelowTable(_ block: Int) {
    guard !controller.isComposing, let index = document.blocks.firstIndex(where: { $0.id == block })
    else { return }
    if index == document.blocks.count - 1 { return writeAtEnd() }
    let next = document.blocks[index + 1]
    if case .paragraph = next.kind, next.content.isEmpty {
      focus(next.id, offset: 0)
    } else {
      insertBlock("", after: block)
    }
  }

  func insertBlock(_ markdown: String, after block: Int? = nil) {
    controller.commitComposition()
    var next = document
    let inserted = next.insert(markdown, after: block ?? activeBlock)
    install(next, title: L("Insert Block"))
    focus(inserted)
  }

  func pasteAttachmentBlocks(_ links: [String], replacing command: NSRange? = nil) -> Bool {
    guard let id = activeBlock, let block = document.blocks.first(where: { $0.id == id }) else {
      return false
    }
    // Splitting a table cell, fenced code or callout would move text outside its container.
    guard block.isSimple else {
      controller.insert(links.joined(separator: " "))
      return true
    }
    guard let (left, right) = controller.fragments(replacing: command) else { return false }
    var next = document
    guard let target = next.pasteAttachments(links, into: id, left: left, right: right) else {
      return false
    }
    install(next, title: command == nil ? L("Paste") : L("Insert Image"))
    focus(target, offset: 0)
    return true
  }

  func insertCommandBlock(_ markdown: String) {
    let raw = markdown.replacingOccurrences(of: "\n", with: document.newline)
    guard let id = activeBlock else { return insertBlock(raw) }
    var next = document
    let inserted: Int
    if let block = next.insert(raw, atEmptyParagraph: id) {
      inserted = block
    } else {
      inserted = next.insert(raw, after: id)
      if let block = next.blocks.first(where: { $0.id == inserted }), !block.holdsText {
        _ = next.insert("", after: inserted)
      }
    }
    install(next, title: L("Insert Block"))
    guard let index = next.blocks.firstIndex(where: { $0.id == inserted }) else { return }
    if next.blocks[index].table != nil {
      focusBlock(inserted)
      scrollTarget = inserted
      controller.focusOnMount(id: fieldID(inserted, row: 0, column: 0), offset: 0)
    } else if next.blocks[index].holdsText {
      focus(inserted, offset: 0)
    } else if next.blocks.indices.contains(index + 1) {
      // An embed can retain the active paragraph. Refocusing it later moves the caret
      // ahead of text the user has already typed.
      let following = next.blocks[index + 1].id
      if following == id && controller.currentID == id {
        scrollTarget = id
      } else {
        focus(following, offset: 0)
      }
    }
  }

  func pasteBlock(_ text: String, into id: Int) -> Bool {
    var next = document
    guard next.pasteBlock(text, into: id) else {
      return pasteBlocks(text, into: id)
    }
    install(next, title: L("Paste Block"))
    controller.focusOnMount(id: id)
    return true
  }

  /// Several lines pasted into an empty paragraph become the blocks they describe.
  private func pasteBlocks(_ text: String, into id: Int) -> Bool {
    guard let index = document.blocks.firstIndex(where: { $0.id == id }),
      case .paragraph = document.blocks[index].kind, document.blocks[index].content.isEmpty
    else { return false }
    var next = document
    next.update(id) { $0.setContent(text.trimmingCharacters(in: .newlines)) }
    let parsed = VisualDocument(next.markdown)
    install(parsed, title: L("Paste"))
    let last = index + parsed.blocks.count - next.blocks.count
    guard parsed.blocks.indices.contains(last) else { return true }
    let block = parsed.blocks[last]
    if block.holdsText, block.table == nil {
      focus(block.id)
    } else {
      insertBlock("", after: block.id)
    }
    return true
  }

  func insertDiagram() {
    insertBlock(
      ["```mermaid", "flowchart LR", "    A[\(L("Start"))] --> B[\(L("Done"))]", "```"].joined(
        separator: document.newline))
  }

  func insertTable() {
    controller.commitComposition()
    insertCommandBlock(
      ["| \(L("Item")) | \(L("Details")) |", "| --- | --- |", "|  |  |"].joined(separator: "\n"))
  }

  func insertLink(_ address: String) {
    let destination = address.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !destination.isEmpty else { return }
    let label = controller.selectedText.isEmpty ? destination : controller.selectedText
    let escaped = label.replacingOccurrences(of: "]", with: "\\]")
    let encoded = destination.replacingOccurrences(of: " ", with: "%20")
      .replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
    controller.insert("[\(escaped)](\(encoded))")
  }

  func perform(_ action: EditorAction) {
    guard !controller.isComposing, let id = activeBlock ?? document.blocks.first?.id else { return }
    let style: BlockStyle
    switch action {
    case .heading(let level): style = .heading(level)
    case .paragraph: style = .body
    case .bulletList: style = .bullet
    case .numberedList: style = .numbered
    case .checkbox:
      if let current = document.blocks.first(where: { $0.id == id }),
        case .list(_, .some, _, _, _) = current.kind
      {
        style = .body
      } else {
        style = .task
      }
    case .indent: style = .indent
    case .outdent: style = .outdent
    case .quote: style = .quote
    case .codeBlock: style = .code
    case .link:
      if controller.currentID == nil { controller.focus(id: id) }
      showLink = true
      return
    default:
      if controller.currentID == nil { controller.focus(id: id) }
      controller.perform(action)
      return
    }
    guard let current = document.blocks.first(where: { $0.id == id }) else { return }
    if !current.isSimple {
      if style == .code {
        insertBlock(["```", "", "```"].joined(separator: document.newline))
      } else {
        insertBlock("")
      }
      return
    }
    if case .list = current.kind, style == .indent || style == .outdent {
      indentList(id, deeper: style == .indent)
      return
    }
    let caret = controller.selection?.location
    edit(id, title: L("Paragraph Style")) { $0.changeStyle(style) }
    focus(id, offset: caret)
  }
}
