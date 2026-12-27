import AppKit
import FolioSheets

@MainActor final class SheetFillHandle {
  private var preview: CellAddress?
  private let size: CGFloat = 7

  func cursorRect(in grid: SheetGridDocument) -> NSRect? {
    guard grid.activeText == nil, grid.session.selectedAxis == nil,
      grid.session.selectedDrawingID == nil
    else { return nil }
    let rect = grid.metrics.selectionRect(from: grid.session.anchor, to: grid.session.selection)
    guard !rect.isEmpty else { return nil }
    return NSRect(x: rect.maxX - size / 2, y: rect.maxY - size / 2, width: size, height: size)
  }

  func draw(in grid: SheetGridDocument, dirtyRect: NSRect) {
    guard let handle = cursorRect(in: grid) else { return }
    if let target = preview {
      let bounds = grid.metrics.selectionRect(from: grid.session.anchor, to: grid.session.selection)
      let filled = bounds.union(grid.metrics.cellRect(target))
      if filled.intersects(dirtyRect) {
        grid.accent.setStroke()
        let path = NSBezierPath(rect: filled.insetBy(dx: 1, dy: 1))
        path.lineWidth = 2
        path.stroke()
      }
    }
    if handle.intersects(dirtyRect) {
      NSColor.textBackgroundColor.setFill()
      handle.insetBy(dx: -1, dy: -1).fill()
      grid.accent.setFill()
      handle.fill()
    }
  }

  func mouseDown(with event: NSEvent, in grid: SheetGridDocument) -> Bool {
    guard let handle = cursorRect(in: grid),
      handle.insetBy(dx: -3, dy: -3).contains(grid.convert(event.locationInWindow, from: nil)),
      let window = grid.window
    else { return false }
    let first = grid.session.anchor
    let last = grid.session.selection
    var target: CellAddress?
    var cancelled = false
    while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .keyDown]) {
      if next.type == .keyDown {
        if next.keyCode == 53 {
          cancelled = true
          break
        }
        continue
      }
      if next.type == .leftMouseUp { break }
      grid.autoscroll(with: next)
      let point = grid.convert(next.locationInWindow, from: nil)
      let clamped = NSPoint(
        x: max(0, min(grid.metrics.width.nextDown, point.x)),
        y: max(0, min(grid.metrics.height.nextDown, point.y)))
      if let cell = grid.metrics.address(at: clamped) {
        target = Self.target(first: first, last: last, pointer: cell)
        preview = target
        grid.needsDisplay = true
        window.displayIfNeeded()
      }
    }
    preview = nil
    if !cancelled, let target { grid.session.fill(to: target) }
    grid.needsDisplay = true
    return true
  }

  static func target(first: CellAddress, last: CellAddress, pointer: CellAddress) -> CellAddress? {
    let minRow = min(first.row, last.row)
    let maxRow = max(first.row, last.row)
    let minColumn = min(first.column, last.column)
    let maxColumn = max(first.column, last.column)
    let rowDistance = pointer.row < minRow ? minRow - pointer.row : max(0, pointer.row - maxRow)
    let columnDistance =
      pointer.column < minColumn
      ? minColumn - pointer.column : max(0, pointer.column - maxColumn)
    guard rowDistance > 0 || columnDistance > 0 else { return nil }
    if rowDistance >= columnDistance {
      return CellAddress(row: pointer.row, column: minColumn)
    }
    return CellAddress(row: minRow, column: pointer.column)
  }
}

struct SheetFillSeries {
  private let initial: Double
  private let step: Double
  private let percent: Bool

  init?(length: Int, input: (Int) -> String?) {
    guard length >= 2, let first = input(0) else { return nil }
    let isPercent = first.hasSuffix("%")
    func number(at index: Int) -> Double? {
      guard let value = input(index), value.hasSuffix("%") == isPercent,
        let number = Double(value.dropLast(isPercent ? 1 : 0)), number.isFinite
      else { return nil }
      return number
    }
    guard let start = number(at: 0), let next = number(at: 1) else { return nil }
    let increment = next - start
    guard increment.isFinite, increment != 0 else { return nil }
    for offset in 2..<length {
      let expected = start + increment * Double(offset)
      guard let actual = number(at: offset), expected.isFinite,
        abs(actual - expected) <= 8 * max(actual.ulp, expected.ulp, start.ulp)
      else { return nil }
    }
    initial = start
    step = increment
    percent = isPercent
  }

  func value(at offset: Int) -> String? {
    let result = initial + step * Double(offset)
    guard result.isFinite else { return nil }
    return String(format: "%.15g", locale: Locale(identifier: "en_US_POSIX"), result)
      + (percent ? "%" : "")
  }
}
