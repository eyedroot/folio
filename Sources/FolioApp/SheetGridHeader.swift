import AppKit
import FolioSheets

@MainActor final class SheetGridHeader: NSView {
  enum Axis { case rows, columns }
  let axis: Axis
  unowned let grid: SheetGridDocument
  var scrollOffset: CGFloat = 0

  init(axis: Axis, grid: SheetGridDocument) {
    self.axis = axis
    self.grid = grid
    super.init(frame: .zero)
    // Unclipped views receive dirty rectangles that reach over their neighbors.
    clipsToBounds = true
    setAccessibilityElement(false)
  }

  required init?(coder: NSCoder) { nil }
  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.controlBackgroundColor.setFill()
    dirtyRect.fill()
    let metrics = grid.metrics
    let selected = grid.session.selection
    let anchor = grid.session.anchor
    NSColor.separatorColor.setStroke()
    let lines = NSBezierPath()
    lines.lineWidth = 0.5
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineBreakMode = .byTruncatingTail
    let font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
    let attrs: [NSAttributedString.Key: Any] = [
      .font: font, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: paragraph,
    ]
    switch axis {
    case .columns:
      let visible = metrics.visibleColumns(
        in: NSRect(x: scrollOffset + dirtyRect.minX, y: 0, width: dirtyRect.width, height: 1))
      for column in visible {
        let x = metrics.offsets[column] - scrollOffset
        let width = metrics.width(of: column)
        let rect = NSRect(x: x, y: 0, width: width, height: bounds.height)
        if (min(anchor.column, selected.column)...max(anchor.column, selected.column)).contains(
          column)
        {
          grid.accent.withAlphaComponent(0.15).setFill()
          rect.fill()
        }
        (CellAddress.columnLabel(column) as NSString).draw(
          with: rect.insetBy(dx: 4, dy: 5),
          options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
        lines.move(to: NSPoint(x: x + width, y: 0))
        lines.line(to: NSPoint(x: x + width, y: bounds.height))
      }
      lines.move(to: NSPoint(x: dirtyRect.minX, y: bounds.height - 0.5))
      lines.line(to: NSPoint(x: dirtyRect.maxX, y: bounds.height - 0.5))
    case .rows:
      let visible = metrics.visibleRows(
        in: NSRect(x: 0, y: scrollOffset + dirtyRect.minY, width: 1, height: dirtyRect.height))
      for row in visible {
        let y = CGFloat(row) * SheetGridMetrics.rowHeight - scrollOffset
        let rect = NSRect(x: 0, y: y, width: bounds.width, height: SheetGridMetrics.rowHeight)
        if (min(anchor.row, selected.row)...max(anchor.row, selected.row)).contains(row) {
          grid.accent.withAlphaComponent(0.15).setFill()
          rect.fill()
        }
        (String(row + 1) as NSString).draw(
          with: rect.insetBy(dx: 3, dy: 5),
          options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
        lines.move(to: NSPoint(x: 0, y: y + SheetGridMetrics.rowHeight))
        lines.line(to: NSPoint(x: bounds.width, y: y + SheetGridMetrics.rowHeight))
      }
      lines.move(to: NSPoint(x: bounds.width - 0.5, y: dirtyRect.minY))
      lines.line(to: NSPoint(x: bounds.width - 0.5, y: dirtyRect.maxY))
    }
    lines.stroke()
  }

  override func resetCursorRects() {
    super.resetCursorRects()
    guard case .columns = axis else { return }
    let visible = grid.metrics.visibleColumns(
      in: NSRect(x: scrollOffset, y: 0, width: bounds.width, height: 1))
    for column in visible {
      let x = grid.metrics.offsets[column + 1] - scrollOffset
      addCursorRect(
        NSRect(x: x - 3, y: 0, width: 6, height: bounds.height), cursor: .resizeLeftRight)
    }
  }

  override func mouseDown(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    switch axis {
    case .columns:
      let x = point.x + scrollOffset
      let metrics = grid.metrics
      guard
        let address = metrics.address(at: NSPoint(x: max(0, min(metrics.width.nextDown, x)), y: 0))
      else { return }
      var column = address.column
      if abs(metrics.offsets[column] - x) < 4 && column > 0 { column -= 1 }
      let boundary = metrics.offsets[column + 1]
      guard abs(boundary - x) < 5, let window else {
        grid.session.select(
          CellAddress(row: grid.session.selection.row, column: address.column),
          extending: event.modifierFlags.contains(.shift))
        (grid.enclosingScrollView?.superview as? SheetGridContainer)?.selectionChanged()
        grid.window?.makeFirstResponder(grid)
        return
      }
      let original = metrics.width(of: column)
      var resized: Double?
      while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
        if next.type == .leftMouseUp { break }
        let current = convert(next.locationInWindow, from: nil).x + scrollOffset
        let points = max(46, min(original + current - x, 550))
        let width = Double((points - 8) / 7)
        resized = width
        (grid.enclosingScrollView?.superview as? SheetGridContainer)?.previewColumn(
          column, width: width)
      }
      if let resized { grid.session.resizeColumn(column, width: resized) }
    case .rows:
      let y = point.y + scrollOffset
      guard let address = grid.metrics.address(at: NSPoint(x: 0, y: y)) else { return }
      grid.session.select(
        CellAddress(row: address.row, column: grid.session.selection.column),
        extending: event.modifierFlags.contains(.shift))
      (grid.enclosingScrollView?.superview as? SheetGridContainer)?.selectionChanged()
      grid.window?.makeFirstResponder(grid)
    }
  }
}
