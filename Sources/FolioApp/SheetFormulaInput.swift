import AppKit
import FolioSheets
import FolioStrings
import SwiftUI

// The field editor asks its field for an undo manager. The workbook only accepts complete edits.
@MainActor final class SheetCellField: NSTextField {
  private let typing = UndoManager()
  override var undoManager: UndoManager? { typing }

  override init(frame: NSRect) {
    super.init(frame: frame)
    isBordered = false
    focusRingType = .none
    usesSingleLineMode = true
    font = .systemFont(ofSize: 13)
    setAccessibilityLabel(L("Cell contents"))
  }

  required init?(coder: NSCoder) { nil }
}

struct SheetFormulaInput: NSViewRepresentable {
  let session: SpreadsheetSession
  let value: String

  func makeNSView(context: Context) -> SheetCellField {
    let field = SheetCellField(frame: .zero)
    field.drawsBackground = false
    field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    field.setContentHuggingPriority(.defaultLow, for: .horizontal)
    field.setAccessibilityIdentifier("sheet-formula")
    return field
  }

  func updateNSView(_ field: SheetCellField, context: Context) {
    if session.formulaField !== field { session.formulaField = field }
    field.placeholderString = L("Value or =formula")
    if field.currentEditor() == nil && !field.stringValue.utf8.elementsEqual(value.utf8) {
      field.stringValue = value
    }
  }

  static func dismantleNSView(_ field: SheetCellField, coordinator: ()) {
    field.delegate = nil
  }
}

struct SheetReferencePick {
  let range: NSRange
  let anchor: CellAddress
  let target: CellAddress
  let axis: SheetAxis?

  @MainActor func isCurrent(in text: NSTextView) -> Bool {
    text.selectedRange() == NSRange(location: NSMaxRange(range), length: 0)
  }

  @MainActor static func insertionRange(
    in text: NSTextView, previous: SheetReferencePick?
  ) -> NSRange? {
    let value = text.string as NSString
    let selection = text.selectedRange()
    guard !text.hasMarkedText(), value.hasPrefix("="), selection.location > 0,
      selection.location <= value.length, NSMaxRange(selection) <= value.length
    else { return nil }
    if let previous, previous.isCurrent(in: text) { return previous.range }
    let prefix = value.substring(to: selection.location).trimmingCharacters(in: .whitespaces)
    guard prefix.filter({ $0 == "\"" }).count.isMultiple(of: 2),
      let before = prefix.last, "=+-*/^&(<>,:".contains(before)
    else { return nil }
    let suffix = value.substring(from: NSMaxRange(selection)).trimmingCharacters(in: .whitespaces)
    if let after = suffix.first, !"+-*/^&%)<>=,:".contains(after) { return nil }
    return selection
  }
}

extension SheetGridDocument {
  var activeText: NSTextView? {
    guard let text = window?.firstResponder as? NSTextView,
      text === editor?.currentEditor() || text === session.formulaField?.currentEditor()
    else { return nil }
    return text
  }

  func refreshReferences(in text: NSTextView?) {
    pickedReference = nil
    if let text, !text.hasMarkedText(), text.string.hasPrefix("=") {
      references = FormulaReferences.tokens(in: text.string)
    } else {
      references.removeAll(keepingCapacity: false)
    }
    needsDisplay = true
  }

  @discardableResult
  func pickReference(
    _ address: CellAddress, extending: Bool, in text: NSTextView,
    axis: SheetAxis? = nil
  ) -> Bool {
    guard let range = SheetReferencePick.insertionRange(in: text, previous: pickedReference) else {
      return false
    }
    let anchor =
      extending && pickedReference?.axis == axis && pickedReference?.isCurrent(in: text) == true
      ? pickedReference?.anchor ?? address : address
    let first = CellAddress(
      row: min(anchor.row, address.row), column: min(anchor.column, address.column))
    let last = CellAddress(
      row: max(anchor.row, address.row), column: max(anchor.column, address.column))
    let label: String
    switch axis {
    case .columns:
      label = "\(CellAddress.columnLabel(first.column)):\(CellAddress.columnLabel(last.column))"
    case .rows: label = "\(first.row + 1):\(last.row + 1)"
    case nil: label = first == last ? first.description : "\(first):\(last)"
    }
    if (text.string as NSString).substring(with: range) != label {
      text.insertText(label, replacementRange: range)
    }
    pickedReference = SheetReferencePick(
      range: NSRange(location: range.location, length: label.utf16.count),
      anchor: anchor, target: address, axis: axis)
    return true
  }

  func moveReference(_ command: Selector, in text: NSTextView) -> Bool {
    let row: Int
    let column: Int
    switch command {
    case #selector(NSResponder.moveLeft(_:)), #selector(NSResponder.moveLeftAndModifySelection(_:)):
      row = 0
      column = -1
    case #selector(NSResponder.moveRight(_:)),
      #selector(NSResponder.moveRightAndModifySelection(_:)):
      row = 0
      column = 1
    case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.moveUpAndModifySelection(_:)):
      row = -1
      column = 0
    case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveDownAndModifySelection(_:)):
      row = 1
      column = 0
    default: return false
    }
    guard SheetReferencePick.insertionRange(in: text, previous: pickedReference) != nil else {
      return false
    }
    let origin =
      pickedReference?.isCurrent(in: text) == true
      ? pickedReference?.target ?? session.selection : session.selection
    let target = CellAddress(row: origin.row + row, column: origin.column + column)
    guard target.isValid else { return true }
    let extend = [
      #selector(NSResponder.moveLeftAndModifySelection(_:)),
      #selector(NSResponder.moveRightAndModifySelection(_:)),
      #selector(NSResponder.moveUpAndModifySelection(_:)),
      #selector(NSResponder.moveDownAndModifySelection(_:)),
    ].contains(command)
    if extend && pickedReference == nil { pickReference(origin, extending: false, in: text) }
    pickReference(target, extending: extend, in: text)
    (enclosingScrollView?.superview as? SheetGridContainer)?.revealReference(target)
    return true
  }

  var canToggleReferenceLock: Bool {
    guard let text = activeText, !text.hasMarkedText() else { return false }
    return FormulaReferences.toggleAbsolute(in: text.string, at: text.selectedRange().location)
      != nil
  }

  @discardableResult
  func toggleReferenceLock() -> Bool {
    guard let text = activeText, !text.hasMarkedText(),
      let replacement = FormulaReferences.toggleAbsolute(
        in: text.string, at: text.selectedRange().location)
    else { return false }
    text.insertText(replacement.text, replacementRange: replacement.range)
    return true
  }

  func drawReferences(in dirtyRect: NSRect) {
    let colors: [NSColor] = [.systemBlue, .systemOrange, .systemPurple, .systemPink]
    for (index, reference) in references.prefix(128).enumerated() {
      let last = reference.last ?? reference.first
      let firstRow = min(reference.first.row, last.row)
      let firstColumn = min(reference.first.column, last.column)
      guard firstRow < metrics.rowCount, firstColumn < metrics.columnCount else { continue }
      let end = CellAddress(
        row: min(max(reference.first.row, last.row), metrics.rowCount - 1),
        column: min(max(reference.first.column, last.column), metrics.columnCount - 1))
      let rect = metrics.selectionRect(
        from: CellAddress(row: firstRow, column: firstColumn), to: end)
      guard rect.intersects(dirtyRect) else { continue }
      let color = colors[index % colors.count]
      color.withAlphaComponent(0.08).setFill()
      rect.fill()
      color.setStroke()
      let outline = NSBezierPath(rect: rect.insetBy(dx: 1, dy: 1))
      outline.lineWidth = 1.5
      outline.setLineDash([5, 3], count: 2, phase: 0)
      outline.stroke()
    }
  }
}
