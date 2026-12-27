import AppKit
import FolioSheets
import FolioStrings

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
  let drawingLayer = SheetDrawingLayer()
  let fillHandle = SheetFillHandle()
  private(set) var editor: SheetCellField?
  var references: [FormulaReference] = []
  var pickedReference: SheetReferencePick?
  private var editingAddress: CellAddress?
  private var editingSheet: UUID?
  private var dismissingEditor = false

  init(session: SpreadsheetSession, accent: NSColor) {
    self.session = session
    self.accent = accent
    super.init(frame: .zero)
    session.grid = self
    clipsToBounds = true
    canvas.grid = self
    canvas.clipsToBounds = true
    canvas.setAccessibilityElement(false)
    addSubview(canvas)
    setAccessibilityElement(true)
    registerForDraggedTypes([.fileURL, .png, .tiff])
    setAccessibilityRole(.table)
    setAccessibilityLabel(L("Workbook cells"))
    setAccessibilityHelp(L("Move with the arrow keys. Type or double-click to edit."))
  }

  required init?(coder: NSCoder) { nil }
  override var isFlipped: Bool { true }
  // NSWindow tries to focus the grid before mouseDown, which would commit a partial formula.
  override var acceptsFirstResponder: Bool {
    guard !dismissingEditor, let text = activeText else { return true }
    return !text.hasMarkedText()
      && SheetReferencePick.insertionRange(in: text, previous: pickedReference) == nil
  }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var undoManager: UndoManager? { session.undo }

  override var needsDisplay: Bool {
    didSet { if needsDisplay { canvas.needsDisplay = true } }
  }

  func drawCells(in dirtyRect: NSRect) {
    NSColor.textBackgroundColor.setFill()
    dirtyRect.fill()
    drawCellContents(in: dirtyRect, editing: editingAddress)
    var selected = metrics.selectionRect(from: session.anchor, to: session.selection)
    if session.selectedAxis == .rows {
      selected.origin.x = 0
      selected.size.width = metrics.width
    } else if session.selectedAxis == .columns {
      selected.origin.y = 0
      selected.size.height = metrics.height
    }
    if selected.intersects(dirtyRect) {
      accent.withAlphaComponent(0.075).setFill()
      selected.fill()
    }
    drawReferences(in: dirtyRect)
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
    fillHandle.draw(in: self, dirtyRect: dirtyRect)
    drawingLayer.draw(in: self, dirtyRect: dirtyRect)
  }

  func autoFitColumns(_ indices: ClosedRange<Int>) {
    guard session.supportsFormatting else { return }
    var widths = [Int: Double]()
    for address in session.sheet.cells.keys where indices.contains(address.column) {
      let title = session.display(at: address) as NSString
      let width = title.size(withAttributes: [.font: session.format(at: address).cellFont]).width
      widths[address.column] = max(widths[address.column] ?? 0, (ceil(width) + 10) / 7)
    }
    for index in indices where widths[index] == nil {
      widths[index] = (112 - 8) / 7.0
    }
    session.resizeColumns(widths)
  }

  override func resetCursorRects() {
    super.resetCursorRects()
    if let handle = fillHandle.cursorRect(in: self) {
      addCursorRect(handle.insetBy(dx: -3, dy: -3), cursor: .crosshair)
    }
  }

  override func mouseDown(with event: NSEvent) {
    guard let address = metrics.address(at: convert(event.locationInWindow, from: nil)) else {
      return
    }
    let extend = event.modifierFlags.contains(.shift)
    let text = activeText
    guard text?.hasMarkedText() != true else { return }
    let picking = text.map { pickReference(address, extending: extend, in: $0) } ?? false
    if !picking {
      if drawingLayer.mouseDown(with: event, in: self) { return }
      if fillHandle.mouseDown(with: event, in: self) { return }
      window?.makeFirstResponder(self)
      session.select(address, extending: extend)
      selectionChanged()
      if event.clickCount > 1 {
        beginEditing(replace: false)
        return
      }
    }
    guard let window else { return }
    while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
      if next.type == .leftMouseUp { break }
      autoscroll(with: next)
      let point = convert(next.locationInWindow, from: nil)
      let clamped = NSPoint(
        x: max(0, min(metrics.width.nextDown, point.x)),
        y: max(0, min(metrics.height.nextDown, point.y)))
      guard let target = metrics.address(at: clamped) else { continue }
      if picking, let text {
        if target != pickedReference?.target { pickReference(target, extending: true, in: text) }
      } else if target != session.selection {
        session.select(target, extending: true)
        selectionChanged()
      }
    }
  }

  override func keyDown(with event: NSEvent) {
    let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    if event.keyCode == 49, mods.intersection([.control, .command, .option, .shift]) == .control {
      session.selectHeader(.columns, index: session.selection.column)
      selectionChanged()
      return
    }
    if mods.contains(.command), mods.intersection([.option, .control]).isEmpty,
      (123...126).contains(event.keyCode)
    {
      jumpToEdge(key: event.keyCode, extending: mods.contains(.shift))
      return
    }
    if !mods.intersection([.command, .control]).isEmpty {
      super.keyDown(with: event)
      return
    }
    let extend = mods.contains(.shift)
    if var object = session.selectedDrawing {
      let step: CGFloat = extend ? 10 : 1
      switch event.keyCode {
      case 123: object.frame.origin.x = max(0, object.frame.minX - step)
      case 124: object.frame.origin.x += step
      case 125: object.frame.origin.y += step
      case 126: object.frame.origin.y = max(0, object.frame.minY - step)
      case 36, 76:
        session.editDrawing(object.id)
        return
      case 51, 117:
        session.removeDrawing()
        return
      case 53:
        session.selectedDrawingID = nil
        return
      default:
        super.keyDown(with: event)
        return
      }
      session.updateDrawing(object)
      scrollToVisible(object.frame)
      return
    }
    switch event.keyCode {
    case 49 where extend:
      session.selectHeader(.rows, index: session.selection.row)
      selectionChanged()
    case 120: beginEditing(replace: false)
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
    if session.selectedDrawing != nil {
      session.removeDrawing()
      return
    }
    session.clearSelection()
    selectionChanged()
  }
  override func deleteForward(_ sender: Any?) { deleteBackward(sender) }

  @objc func copy(_ sender: Any?) { session.copy(to: .general) }

  @objc func cut(_ sender: Any?) {
    if session.copy(to: .general, cut: true) { selectionChanged() }
  }

  override func selectAll(_ sender: Any?) {
    session.selectUsedRange()
    selectionChanged()
  }

  @objc func paste(_ sender: Any?) {
    if session.supportsDrawings,
      NSPasteboard.general.availableType(from: [SheetClipboard.drawingType, SheetClipboard.type])
        == nil,
      let source = SheetImageSource.read(from: .general)
    {
      Task { [weak session] in await session?.insertImage(source) }
    } else if session.paste(from: .general) {
      selectionChanged()
    }
  }

  func updateAccessibilitySelection() {
    let cell = session.display(at: session.selection)
    let label = cell.isEmpty ? session.selectionLabel : session.selectionLabel + ", " + cell
    guard accessibilityValue() as? String != label else { return }
    setAccessibilityValue(label)
    NSAccessibility.post(element: self, notification: .valueChanged)
  }

  override func becomeFirstResponder() -> Bool {
    updateAccessibilitySelection()
    needsDisplay = true
    return true
  }

  private func jumpToEdge(key: UInt16, extending: Bool) {
    let vertical = key == 125 || key == 126
    let positive = key == 124 || key == 125
    let current = session.selection
    let start = vertical ? current.row : current.column
    let step = positive ? 1 : -1
    let edge = positive ? (vertical ? CellAddress.rowCount : CellAddress.columnCount) - 1 : 0
    func address(_ number: Int) -> CellAddress {
      vertical
        ? CellAddress(row: number, column: current.column)
        : CellAddress(row: current.row, column: number)
    }
    let cells = session.sheet.cells
    var destination = edge
    if cells[current] != nil && cells[address(start + step)] != nil {
      destination = start + step
      while destination != edge && cells[address(destination + step)] != nil { destination += step }
    } else {
      for cell in cells.keys
      where vertical ? cell.column == current.column : cell.row == current.row {
        let number = vertical ? cell.row : cell.column
        if positive && number > start { destination = min(number, destination) }
        if !positive && number < start { destination = max(number, destination) }
      }
    }
    session.select(address(destination), extending: extending)
    selectionChanged()
  }

  private func move(row: Int, column: Int, extending: Bool = false) {
    session.move(rows: row, columns: column, extending: extending)
    selectionChanged()
  }

  func selectionChanged() {
    window?.invalidateCursorRects(for: self)
    needsDisplay = true
    scrollToSelection()
    (enclosingScrollView?.superview as? SheetGridContainer)?.selectionChanged()
    updateAccessibilitySelection()
  }

  func revealSelection() {
    scrollToSelection()
  }

  private func scrollToSelection() {
    var rect = metrics.cellRect(session.selection)
    guard !rect.isEmpty else { return }
    if session.selectedAxis == .columns {
      rect.origin.y = visibleRect.midY
      rect.size.height = 1
    } else if session.selectedAxis == .rows {
      rect.origin.x = visibleRect.midX
      rect.size.width = 1
    }
    scrollToVisible(rect.insetBy(dx: -2, dy: -2))
  }

  func beginEditing(replace: Bool) {
    guard editingAddress == nil, let window else { return }
    let field = SheetCellField(frame: metrics.cellRect(session.selection).insetBy(dx: 1, dy: 1))
    field.drawsBackground = true
    field.backgroundColor = .textBackgroundColor
    field.delegate = self
    field.stringValue = replace ? "" : session.formula
    editingAddress = session.selection
    editingSheet = session.sheet.id
    editor = field
    addSubview(field)
    if replace { session.formula = "" }
    window.makeFirstResponder(field)
    if !replace, let text = window.firstResponder as? NSTextView {
      text.setSelectedRange(NSRange(location: (text.string as NSString).length, length: 0))
      refreshReferences(in: text)
    }
    needsDisplay = true
  }

  func updateEditorFrame() {
    guard let editor, let editingAddress else { return }
    editor.frame = metrics.cellRect(editingAddress).insetBy(dx: 1, dy: 1)
  }

  func endEditingForSheetChange() {
    refreshReferences(in: nil)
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
    guard let field = notification.object as? SheetCellField,
      field === session.formulaField
        || (field === editor && editingSheet == session.sheet.id
          && editingAddress == session.selection)
    else { return }
    let text = field.currentEditor() as? NSTextView
    session.formula = text?.string ?? field.stringValue
    refreshReferences(in: text)
  }

  func controlTextDidEndEditing(_ notification: Notification) {
    guard !dismissingEditor, let field = notification.object as? SheetCellField else { return }
    if field === session.formulaField {
      refreshReferences(in: nil)
      session.commitFormula()
    } else if field === editor {
      endEditing(cancel: false, focusGrid: false)
    }
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    guard !textView.hasMarkedText() else { return false }
    let cancel = selector == #selector(NSResponder.cancelOperation(_:))
    let row: Int
    let column: Int
    switch selector {
    case #selector(NSResponder.cancelOperation(_:)):
      row = 0
      column = 0
    case #selector(NSResponder.insertNewline(_:)),
      #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
      row = NSApp.currentEvent?.modifierFlags.contains(.shift) == true ? -1 : 1
      column = 0
    case #selector(NSResponder.insertTab(_:)):
      row = 0
      column = 1
    case #selector(NSResponder.insertBacktab(_:)):
      row = 0
      column = -1
    default: return moveReference(selector, in: textView)
    }
    if !cancel && !session.commitFormula() { return true }
    if control === session.formulaField {
      if cancel { session.cancelFormula() }
      dismissingEditor = true
      refreshReferences(in: nil)
      window?.makeFirstResponder(self)
      dismissingEditor = false
      session.formulaField?.stringValue = session.formula
    } else {
      endEditing(cancel: cancel, focusGrid: true)
    }
    if !cancel { move(row: row, column: column) }
    return true
  }

  private func endEditing(cancel: Bool, focusGrid: Bool) {
    guard let editor else { return }
    refreshReferences(in: nil)
    dismissingEditor = true
    if editingSheet == session.sheet.id && editingAddress == session.selection {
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
