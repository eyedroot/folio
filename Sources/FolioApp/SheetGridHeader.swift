import AppKit
import FolioSheets
import FolioStrings

@MainActor final class SheetGridHeader: NSView {
  let axis: SheetAxis
  unowned let grid: SheetGridDocument
  var scrollOffset: CGFloat = 0

  init(axis: SheetAxis, grid: SheetGridDocument) {
    self.axis = axis
    self.grid = grid
    super.init(frame: .zero)
    // Unclipped views receive dirty rectangles that reach over their neighbors.
    clipsToBounds = true
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityLabel(axis == .rows ? L("Row") : L("Column"))
    toolTip = axis == .rows ? L("Row Height") : L("Column Width")
  }

  required init?(coder: NSCoder) { nil }
  override var isFlipped: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  private var container: SheetGridContainer? {
    grid.enclosingScrollView?.superview as? SheetGridContainer
  }

  private var isComposing: Bool {
    (window?.firstResponder as? NSTextView)?.hasMarkedText() == true
  }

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
        if grid.session.selectedAxis != .rows,
          (min(anchor.column, selected.column)...max(anchor.column, selected.column)).contains(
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
        let y = metrics.rowOffset(row) - scrollOffset
        let height = metrics.height(of: row)
        let rect = NSRect(x: 0, y: y, width: bounds.width, height: height)
        if grid.session.selectedAxis != .columns,
          (min(anchor.row, selected.row)...max(anchor.row, selected.row)).contains(row)
        {
          grid.accent.withAlphaComponent(0.15).setFill()
          rect.fill()
        }
        (String(row + 1) as NSString).draw(
          with: NSRect(
            x: 3, y: y + (height - font.ascender + font.descender) / 2,
            width: max(0, bounds.width - 6), height: min(height, 18)),
          options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
        lines.move(to: NSPoint(x: 0, y: y + height))
        lines.line(to: NSPoint(x: bounds.width, y: y + height))
      }
      lines.move(to: NSPoint(x: bounds.width - 0.5, y: dirtyRect.minY))
      lines.line(to: NSPoint(x: bounds.width - 0.5, y: dirtyRect.maxY))
    }
    lines.stroke()
  }

  override func resetCursorRects() {
    super.resetCursorRects()
    guard grid.session.supportsFormatting else { return }
    let metrics = grid.metrics
    switch axis {
    case .columns:
      let visible = metrics.visibleColumns(
        in: NSRect(x: scrollOffset, y: 0, width: bounds.width, height: 1))
      for column in visible {
        let x = metrics.offsets[column + 1] - scrollOffset
        addCursorRect(
          NSRect(x: x - 4, y: 0, width: 8, height: bounds.height), cursor: .resizeLeftRight)
      }
    case .rows:
      let visible = metrics.visibleRows(
        in: NSRect(x: 0, y: scrollOffset, width: 1, height: bounds.height))
      for row in visible {
        let y = metrics.rowOffset(row + 1) - scrollOffset
        addCursorRect(
          NSRect(x: 0, y: y - 4, width: bounds.width, height: 8), cursor: .resizeUpDown)
      }
    }
  }

  private func coordinate(_ point: NSPoint) -> CGFloat {
    (axis == .columns ? point.x : point.y) + scrollOffset
  }

  private func index(at coordinate: CGFloat) -> Int? {
    let metrics = grid.metrics
    let limit = axis == .columns ? metrics.width : metrics.height
    guard coordinate.isFinite, limit > 0 else { return nil }
    let value = max(0, min(limit.nextDown, coordinate))
    let point = axis == .columns ? NSPoint(x: value, y: 0) : NSPoint(x: 0, y: value)
    guard let address = metrics.address(at: point) else { return nil }
    return axis == .columns ? address.column : address.row
  }

  private func boundary(at coordinate: CGFloat) -> Int? {
    guard let index = index(at: coordinate) else { return nil }
    let metrics = grid.metrics
    let start = axis == .columns ? metrics.offsets[index] : metrics.rowOffset(index)
    let end = axis == .columns ? metrics.offsets[index + 1] : metrics.rowOffset(index + 1)
    if index > 0, abs(coordinate - start) <= 4 { return index - 1 }
    if abs(coordinate - end) <= 4 { return index }
    return nil
  }

  override func mouseDown(with event: NSEvent) {
    guard !isComposing, let window else { return }
    let point = convert(event.locationInWindow, from: nil)
    let start = coordinate(point)
    guard let index = index(at: start) else { return }
    if grid.session.supportsFormatting, let edge = boundary(at: start) {
      window.makeFirstResponder(grid)
      if axis == .columns, event.clickCount > 1 {
        let selected = grid.session.selectedIndices(.columns)
        let range =
          grid.session.selectedAxis == .columns && selected.contains(edge)
          ? selected : edge...edge
        grid.autoFitColumns(range)
      } else {
        resize(edge, from: start, in: window)
      }
      return
    }
    let text = grid.activeText
    let extend = event.modifierFlags.contains(.shift)
    func reference(_ index: Int, extending: Bool) -> Bool {
      guard let text else { return false }
      let address =
        axis == .rows ? CellAddress(row: index, column: 0) : CellAddress(row: 0, column: index)
      return grid.pickReference(address, extending: extending, in: text, axis: axis)
    }
    let picking = reference(index, extending: extend)
    if !picking {
      window.makeFirstResponder(grid)
      grid.session.selectHeader(axis, index: index, extending: extend)
      container?.selectionChanged()
    }
    while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
      if next.type == .leftMouseUp { break }
      let point = convert(next.locationInWindow, from: nil)
      scrollWhileSelecting(point)
      guard let target = self.index(at: coordinate(point)) else { continue }
      if picking {
        _ = reference(target, extending: true)
      } else {
        grid.session.selectHeader(axis, index: target, extending: true)
        container?.selectionChanged()
      }
    }
  }

  private func resize(_ index: Int, from start: CGFloat, in window: NSWindow) {
    let original = axis == .columns ? grid.metrics.width(of: index) : grid.metrics.height(of: index)
    var changed: Double?
    while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
      if next.type == .leftMouseUp { break }
      let point = convert(next.locationInWindow, from: nil)
      let delta = coordinate(point) - start
      if axis == .columns {
        let points = max(46, min(original + delta, 550))
        let width = Double((points - 8) / 7)
        changed = width
        container?.previewColumn(index, width: width)
      } else {
        let height = Double(max(16, min(original + delta, 400)))
        changed = height
        container?.previewRow(index, height: height)
      }
    }
    if let changed {
      if axis == .columns {
        grid.session.resizeColumn(index, width: changed)
      } else {
        grid.session.resizeRow(index, height: changed)
      }
    }
  }

  private func scrollWhileSelecting(_ point: NSPoint) {
    guard let scroll = grid.enclosingScrollView else { return }
    let position = axis == .columns ? point.x : point.y
    let length = axis == .columns ? bounds.width : bounds.height
    let amount = max(-24, min(24, position < 0 ? position : max(0, position - length)))
    guard amount != 0 else { return }
    var origin = scroll.contentView.bounds.origin
    if axis == .columns { origin.x += amount } else { origin.y += amount }
    let bounds = NSRect(origin: origin, size: scroll.contentView.bounds.size)
    scroll.contentView.scroll(to: scroll.contentView.constrainBoundsRect(bounds).origin)
    scroll.reflectScrolledClipView(scroll.contentView)
  }

  override func menu(for event: NSEvent) -> NSMenu? {
    guard !isComposing else { return nil }
    let point = convert(event.locationInWindow, from: nil)
    guard let index = index(at: coordinate(point)) else { return nil }
    let session = grid.session
    let axis = self.axis
    let selected = session.selectedIndices(axis)
    window?.makeFirstResponder(grid)
    if session.selectedAxis != axis {
      if session.selectedAxis == nil, selected.contains(index) {
        session.selectHeader(axis, index: selected.lowerBound)
        session.selectHeader(axis, index: selected.upperBound, extending: true)
      } else {
        session.selectHeader(axis, index: index)
      }
    } else if !selected.contains(index) {
      session.selectHeader(axis, index: index)
    }
    container?.selectionChanged()
    let count = session.selectedIndices(axis).count
    let menu = NSMenu()
    menu.autoenablesItems = false
    func add(_ title: String, symbol: String, enabled: Bool, action: @escaping () -> Void) {
      let item = TableMenuItem(title, symbol: symbol) { [weak self] in
        guard let self, !self.isComposing else { return }
        self.window?.makeFirstResponder(self.grid)
        action()
        self.container?.selectionChanged()
      }
      item.isEnabled = enabled
      menu.addItem(item)
    }
    add(
      axis == .rows ? L("Add Row Above") : L("Add Column to the Left"),
      symbol: "plus", enabled: session.supportsSheetStructure
    ) {
      session.changeSelection(axis, inserting: true)
    }
    add(
      axis == .rows ? L("Add Row Below") : L("Add Column to the Right"),
      symbol: "plus", enabled: session.supportsSheetStructure
    ) {
      session.changeSelection(axis, inserting: true, after: true)
    }
    add(
      axis == .rows ? L("Delete Rows (\(count))") : L("Delete Columns (\(count))"),
      symbol: "trash", enabled: session.supportsSheetStructure
    ) {
      session.changeSelection(axis, inserting: false)
    }
    menu.addItem(.separator())
    add(L("Clear Contents"), symbol: "delete.left", enabled: true) { session.clearSelection() }
    if axis == .columns {
      add(
        L("AutoFit Column Width"), symbol: "arrow.left.and.right",
        enabled: session.supportsFormatting
      ) {
        [weak grid] in
        grid?.autoFitColumns(session.selectedIndices(.columns))
      }
    }
    add(L("Reset"), symbol: "arrow.counterclockwise", enabled: session.supportsFormatting) {
      session.resetSize(axis)
    }
    return menu
  }
}
