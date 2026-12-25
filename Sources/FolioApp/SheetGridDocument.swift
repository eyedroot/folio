import AppKit
import FolioSheets
import FolioStrings

// The field editor asks its field for an undo manager. Sharing the workbook's would mix keystrokes
// into cell history, and that manager rejects registrations made outside an explicit group.
@MainActor private final class SheetCellField: NSTextField {
  private let typing = UndoManager()
  override var undoManager: UndoManager? { typing }
}

// A backing store the size of the whole sheet costs hundreds of megabytes. Only this view draws,
// and it stays the size of the viewport while the document view scrolls beneath it.
@MainActor final class SheetGridCanvas: NSView {
  weak var grid: SheetGridDocument?
  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func draw(_ dirtyRect: NSRect) { grid?.drawCells(in: dirtyRect) }

  func cover(_ visible: NSRect) {
    if frame != visible {
      frame = visible
      setBoundsOrigin(visible.origin)
    }
    needsDisplay = true
  }
}

@MainActor final class SheetGridDocument: NSView, NSTextFieldDelegate {
  var session: SpreadsheetSession
  var accent: NSColor
  var metrics = SheetGridMetrics(columnCount: 26, rowCount: 200, columnWidths: [:])
  let canvas = SheetGridCanvas()
  private var editor: NSTextField?
  private var editingAddress: CellAddress?
  private var editingSheet: Int?
  private var dismissingEditor = false

  init(session: SpreadsheetSession, accent: NSColor) {
    self.session = session
    self.accent = accent
    super.init(frame: .zero)
    clipsToBounds = true
    canvas.grid = self
    canvas.clipsToBounds = true
    canvas.setAccessibilityElement(false)
    addSubview(canvas)
    setAccessibilityElement(true)
    setAccessibilityRole(.table)
    setAccessibilityLabel(L("Workbook cells"))
    setAccessibilityHelp(L("Move with the arrow keys. Type or double-click to edit."))
  }

  required init?(coder: NSCoder) { nil }
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  override var undoManager: UndoManager? { session.undo }

  override var needsDisplay: Bool {
    didSet { if needsDisplay { canvas.needsDisplay = true } }
  }

  func drawCells(in dirtyRect: NSRect) {
    NSColor.textBackgroundColor.setFill()
    dirtyRect.fill()
    let visibleRows = metrics.visibleRows(in: dirtyRect)
    let visibleColumns = metrics.visibleColumns(in: dirtyRect)
    guard !visibleRows.isEmpty, !visibleColumns.isEmpty else { return }
    let selected = metrics.selectionRect(from: session.anchor, to: session.selection)
    if selected.intersects(dirtyRect) {
      accent.withAlphaComponent(0.075).setFill()
      selected.fill()
    }
    NSColor.separatorColor.setStroke()
    let lines = NSBezierPath()
    lines.lineWidth = 0.5
    for column in visibleColumns.lowerBound...visibleColumns.upperBound {
      let x = metrics.offsets[column] + 0.25
      lines.move(to: NSPoint(x: x, y: dirtyRect.minY))
      lines.line(to: NSPoint(x: x, y: dirtyRect.maxY))
    }
    for row in visibleRows.lowerBound...visibleRows.upperBound {
      let y = CGFloat(row) * SheetGridMetrics.rowHeight + 0.25
      lines.move(to: NSPoint(x: dirtyRect.minX, y: y))
      lines.line(to: NSPoint(x: dirtyRect.maxX, y: y))
    }
    lines.stroke()
    for row in visibleRows {
      for column in visibleColumns {
        let address = CellAddress(row: row, column: column)
        guard address != editingAddress else { continue }
        let value = session.display(at: address)
        guard !value.isEmpty else { continue }
        draw(value, at: address)
      }
    }
    if selected.intersects(dirtyRect) {
      accent.setStroke()
      let border = NSBezierPath(rect: selected.insetBy(dx: 1, dy: 1))
      border.lineWidth = 2
      border.stroke()
    }
    let active = metrics.cellRect(session.selection)
    if active.intersects(dirtyRect) && session.anchor != session.selection {
      accent.setStroke()
      let border = NSBezierPath(rect: active.insetBy(dx: 1, dy: 1))
      border.lineWidth = 2
      border.stroke()
    }
  }

  private func draw(_ string: String, at address: CellAddress) {
    let format = session.format(at: address)
    var font = NSFont.systemFont(ofSize: 13, weight: format.bold ? .semibold : .regular)
    if format.italic { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byTruncatingTail
    switch format.alignment {
    case .left: paragraph.alignment = .left
    case .center: paragraph.alignment = .center
    case .right: paragraph.alignment = .right
    case .automatic:
      if case .number = session.values[address] {
        paragraph.alignment = .right
      } else {
        paragraph.alignment = .left
      }
    }
    let rect = metrics.cellRect(address).insetBy(dx: 7, dy: 4)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(rect: metrics.cellRect(address).insetBy(dx: 1, dy: 1)).addClip()
    (string as NSString).draw(
      with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
      attributes: [.font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph])
    NSGraphicsContext.restoreGraphicsState()
  }

  override func mouseDown(with event: NSEvent) {
    guard let address = metrics.address(at: convert(event.locationInWindow, from: nil)) else {
      return
    }
    window?.makeFirstResponder(self)
    session.select(address, extending: event.modifierFlags.contains(.shift))
    selectionChanged()
    if event.clickCount > 1 {
      beginEditing(replace: false)
      return
    }
    guard let window else { return }
    while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
      if next.type == .leftMouseUp { break }
      autoscroll(with: next)
      let point = convert(next.locationInWindow, from: nil)
      let clamped = NSPoint(
        x: max(0, min(metrics.width.nextDown, point.x)),
        y: max(0, min(metrics.height.nextDown, point.y)))
      if let target = metrics.address(at: clamped), target != session.selection {
        session.select(target, extending: true)
        selectionChanged()
      }
    }
  }

  override func keyDown(with event: NSEvent) {
    let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    if !mods.intersection([.command, .control]).isEmpty {
      super.keyDown(with: event)
      return
    }
    let extend = mods.contains(.shift)
    switch event.keyCode {
    case 123: move(row: 0, column: -1, extending: extend)
    case 124: move(row: 0, column: 1, extending: extend)
    case 125: move(row: 1, column: 0, extending: extend)
    case 126: move(row: -1, column: 0, extending: extend)
    case 48: move(row: 0, column: extend ? -1 : 1)
    case 36, 76: move(row: extend ? -1 : 1, column: 0)
    case 51, 117:
      session.clearSelection()
      selectionChanged()
    case 53:
      session.cancelFormula()
      selectionChanged()
    default:
      guard let chars = event.characters, !chars.isEmpty,
        !chars.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
      else {
        super.keyDown(with: event)
        return
      }
      beginEditing(replace: true)
      if let text = window?.firstResponder as? NSTextView { text.keyDown(with: event) }
    }
  }

  override func insertTab(_ sender: Any?) { move(row: 0, column: 1) }
  override func insertBacktab(_ sender: Any?) { move(row: 0, column: -1) }
  override func insertNewline(_ sender: Any?) { move(row: 1, column: 0) }
  override func deleteBackward(_ sender: Any?) {
    session.clearSelection()
    selectionChanged()
  }
  override func deleteForward(_ sender: Any?) {
    session.clearSelection()
    selectionChanged()
  }

  @objc func copy(_ sender: Any?) {
    let text = session.copySelection()
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)
  }

  @objc func cut(_ sender: Any?) {
    copy(sender)
    session.clearSelection()
    selectionChanged()
  }

  override func selectAll(_ sender: Any?) {
    session.selectUsedRange()
    selectionChanged()
  }

  @objc func paste(_ sender: Any?) {
    guard let text = NSPasteboard.general.string(forType: .string) else { return }
    session.paste(text)
    selectionChanged()
  }

  override func becomeFirstResponder() -> Bool {
    setAccessibilityValue(
      session.selection.description + ", " + session.display(at: session.selection))
    NSAccessibility.post(element: self, notification: .valueChanged)
    needsDisplay = true
    return true
  }

  private func move(row: Int, column: Int, extending: Bool = false) {
    session.move(rows: row, columns: column, extending: extending)
    selectionChanged()
  }

  private func selectionChanged() {
    needsDisplay = true
    scrollToSelection()
    (enclosingScrollView?.superview as? SheetGridContainer)?.selectionChanged()
    setAccessibilityValue(
      session.selection.description + ", " + session.display(at: session.selection))
    NSAccessibility.post(element: self, notification: .valueChanged)
  }

  func revealSelection() {
    scrollToSelection()
  }

  private func scrollToSelection() {
    let rect = metrics.cellRect(session.selection)
    if !rect.isEmpty { scrollToVisible(rect.insetBy(dx: -2, dy: -2)) }
  }

  func beginEditing(replace: Bool) {
    guard editingAddress == nil, let window else { return }
    let field = SheetCellField(frame: metrics.cellRect(session.selection).insetBy(dx: 1, dy: 1))
    field.isBordered = false
    field.drawsBackground = true
    field.backgroundColor = .textBackgroundColor
    field.focusRingType = .none
    field.font = .systemFont(ofSize: 13)
    field.delegate = self
    field.stringValue = replace ? "" : session.formula
    editingAddress = session.selection
    editingSheet = session.activeSheet
    editor = field
    addSubview(field)
    if replace { session.formula = "" }
    window.makeFirstResponder(field)
    if !replace, let text = window.firstResponder as? NSTextView {
      text.setSelectedRange(NSRange(location: (text.string as NSString).length, length: 0))
    }
    needsDisplay = true
  }

  func updateEditorFrame() {
    guard let editor, let editingAddress else { return }
    editor.frame = metrics.cellRect(editingAddress).insetBy(dx: 1, dy: 1)
  }

  func endEditingForSheetChange() {
    guard editor != nil else { return }
    dismissingEditor = true
    editor?.delegate = nil
    editor?.removeFromSuperview()
    editor = nil
    editingAddress = nil
    editingSheet = nil
    dismissingEditor = false
    needsDisplay = true
  }

  func controlTextDidChange(_ notification: Notification) {
    guard let editor, editingSheet == session.activeSheet, editingAddress == session.selection
    else { return }
    session.formula = editor.stringValue
  }

  func controlTextDidEndEditing(_ notification: Notification) {
    guard !dismissingEditor else { return }
    endEditing(cancel: false, focusGrid: false)
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    guard !textView.hasMarkedText() else { return false }
    if selector == #selector(NSResponder.cancelOperation(_:)) {
      endEditing(cancel: true, focusGrid: true)
      return true
    }
    if selector == #selector(NSResponder.insertNewline(_:)) {
      endEditing(cancel: false, focusGrid: true)
      move(row: 1, column: 0)
      return true
    }
    if selector == #selector(NSResponder.insertTab(_:)) {
      endEditing(cancel: false, focusGrid: true)
      move(row: 0, column: 1)
      return true
    }
    if selector == #selector(NSResponder.insertBacktab(_:)) {
      endEditing(cancel: false, focusGrid: true)
      move(row: 0, column: -1)
      return true
    }
    return false
  }

  private func endEditing(cancel: Bool, focusGrid: Bool) {
    guard let editor else { return }
    dismissingEditor = true
    if editingSheet == session.activeSheet && editingAddress == session.selection {
      if cancel {
        session.cancelFormula()
      } else {
        session.formula = editor.stringValue
        session.commitFormula()
      }
    }
    editor.delegate = nil
    if focusGrid { window?.makeFirstResponder(self) }
    editor.removeFromSuperview()
    self.editor = nil
    editingAddress = nil
    editingSheet = nil
    dismissingEditor = false
    selectionChanged()
  }
}
