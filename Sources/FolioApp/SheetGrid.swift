import AppKit
import FolioSheets
import FolioStrings
import SwiftUI

struct SheetGrid: NSViewRepresentable {
  let session: SpreadsheetSession
  let accent: NSColor
  private let values: [CellAddress: SheetValue]
  private let revision: Int
  private let sheetIndex: Int
  private let selection: CellAddress
  private let anchor: CellAddress
  private let focus: Int

  init(session: SpreadsheetSession, accent: NSColor) {
    self.session = session
    self.accent = accent
    values = session.values
    revision = session.revision
    sheetIndex = session.activeSheet
    selection = session.selection
    anchor = session.anchor
    focus = session.gridFocus
  }

  func makeNSView(context: Context) -> SheetGridContainer {
    SheetGridContainer(session: session, accent: accent)
  }

  func updateNSView(_ container: SheetGridContainer, context: Context) {
    _ = values
    container.update(
      session: session, accent: accent, revision: revision, sheetIndex: sheetIndex,
      selection: selection, anchor: anchor, focus: focus)
  }
}

@MainActor final class SheetGridContainer: NSView {
  let scroll = NSScrollView()
  let grid: SheetGridDocument
  let columns: SheetGridHeader
  let rows: SheetGridHeader
  let corner = NSView()
  private var knownRevision = -1
  private var knownSheet: UUID?
  private var knownFocus = -1
  private var knownSelection: CellAddress?
  private var columnExtent = SheetGridMetrics.minimumColumns
  private var rowExtent = SheetGridMetrics.minimumRows

  init(session: SpreadsheetSession, accent: NSColor) {
    grid = SheetGridDocument(session: session, accent: accent)
    columns = SheetGridHeader(axis: .columns, grid: grid)
    rows = SheetGridHeader(axis: .rows, grid: grid)
    super.init(frame: .zero)
    setAccessibilityElement(false)
    scroll.hasVerticalScroller = true
    scroll.hasHorizontalScroller = true
    scroll.autohidesScrollers = true
    scroll.drawsBackground = false
    scroll.borderType = .noBorder
    scroll.documentView = grid
    scroll.contentView.postsBoundsChangedNotifications = true
    addSubview(scroll)
    addSubview(columns)
    addSubview(rows)
    addSubview(corner)
    corner.wantsLayer = true
    let selectAll = NSClickGestureRecognizer(target: self, action: #selector(selectAllCells))
    corner.addGestureRecognizer(selectAll)
    corner.toolTip = L("Select All")
    corner.setAccessibilityElement(true)
    corner.setAccessibilityRole(.button)
    corner.setAccessibilityLabel(L("Select All"))
    NotificationCenter.default.addObserver(
      self, selector: #selector(didScroll), name: NSView.boundsDidChangeNotification,
      object: scroll.contentView)
    setAccessibilityLabel(L("Spreadsheet"))
  }

  required init?(coder: NSCoder) { nil }

  override var isFlipped: Bool { true }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    colorCorner()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    colorCorner()
  }

  @objc private func selectAllCells() {
    guard grid.activeText?.hasMarkedText() != true else { return }
    window?.makeFirstResponder(grid)
    grid.selectAll(nil)
  }

  private func colorCorner() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      corner.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
    }
  }

  override func layout() {
    super.layout()
    let left = SheetGridMetrics.rowHeader
    let top = SheetGridMetrics.columnHeader
    scroll.frame = NSRect(
      x: left, y: top, width: max(0, bounds.width - left), height: max(0, bounds.height - top))
    columns.frame = NSRect(x: left, y: 0, width: max(0, bounds.width - left), height: top)
    rows.frame = NSRect(x: 0, y: top, width: left, height: max(0, bounds.height - top))
    corner.frame = NSRect(x: 0, y: 0, width: left, height: top)
    updateHeaders()
  }

  func update(
    session: SpreadsheetSession, accent: NSColor, revision: Int, sheetIndex: Int,
    selection: CellAddress, anchor: CellAddress, focus: Int
  ) {
    grid.session = session
    grid.accent = accent
    let changingSheet = knownSheet != session.sheet.id
    if changingSheet {
      grid.endEditingForSheetChange()
      knownSheet = session.sheet.id
      knownSelection = nil
      knownRevision = -1
      columnExtent = SheetGridMetrics.minimumColumns
      rowExtent = SheetGridMetrics.minimumRows
      scroll.contentView.scroll(to: .zero)
      scroll.reflectScrolledClipView(scroll.contentView)
    }
    if knownRevision != revision {
      knownRevision = revision
      let used = session.lastUsedCell
      let usedColumn = max(used.column, session.sheet.columnWidths.keys.max() ?? 0)
      let usedRow = max(used.row, session.sheet.rowHeights.keys.max() ?? 0)
      columnExtent = max(
        columnExtent, SheetGridMetrics.columnCount(used: usedColumn, selected: selection.column))
      rowExtent = max(rowExtent, SheetGridMetrics.rowCount(used: usedRow, selected: selection.row))
      rebuildMetrics()
    }
    let requiredColumns = SheetGridMetrics.columnCount(
      used: 0, selected: max(selection.column, anchor.column))
    let requiredRows = SheetGridMetrics.rowCount(used: 0, selected: max(selection.row, anchor.row))
    if requiredColumns > columnExtent || requiredRows > rowExtent {
      columnExtent = max(columnExtent, requiredColumns)
      rowExtent = max(rowExtent, requiredRows)
      rebuildMetrics()
    }
    grid.needsDisplay = true
    grid.updateEditorFrame()
    grid.updateAccessibilitySelection()
    updateHeaders()
    if knownSelection != selection {
      knownSelection = selection
      if changingSheet, let origin = session.scrollOrigin {
        let clip = scroll.contentView
        let proposed = NSRect(origin: origin, size: clip.bounds.size)
        clip.scroll(to: clip.constrainBoundsRect(proposed).origin)
        scroll.reflectScrolledClipView(clip)
      } else {
        grid.revealSelection()
      }
    }
    if knownFocus == -1, !session.focusesOnOpen { knownFocus = focus }
    if knownFocus != focus {
      knownFocus = focus
      DispatchQueue.main.async { [weak self] in
        guard let self, let window = self.window, self.grid.activeText == nil else { return }
        window.makeFirstResponder(self.grid)
      }
    }
  }

  func selectionChanged() {
    grid.updateAccessibilitySelection()
    grid.needsDisplay = true
    updateHeaders()
  }

  func revealReference(_ address: CellAddress) {
    if address.column >= columnExtent || address.row >= rowExtent {
      columnExtent = max(
        columnExtent, SheetGridMetrics.columnCount(used: 0, selected: address.column))
      rowExtent = max(rowExtent, SheetGridMetrics.rowCount(used: 0, selected: address.row))
      rebuildMetrics()
    }
    grid.scrollToVisible(grid.metrics.cellRect(address))
  }

  func previewColumn(_ column: Int, width: Double) {
    rebuildMetrics(preview: [column: width])
  }

  func previewRow(_ row: Int, height: Double) {
    rebuildMetrics(rowPreview: [row: height])
  }

  private func rebuildMetrics(preview: [Int: Double] = [:], rowPreview: [Int: Double] = [:]) {
    let widths = grid.session.sheet.columnWidths.merging(preview) { $1 }
    let heights = grid.session.sheet.rowHeights.merging(rowPreview) { $1 }
    var metrics = SheetGridMetrics(
      columnCount: columnExtent, rowCount: rowExtent, columnWidths: widths, rowHeights: heights)
    if !grid.session.sheet.drawings.isEmpty {
      let right = grid.session.sheet.drawings.map(\.frame.maxX).max() ?? 0
      let bottom = grid.session.sheet.drawings.map(\.frame.maxY).max() ?? 0
      if right > metrics.width || bottom > metrics.height {
        columnExtent = min(
          CellAddress.columnCount, columnExtent + Int(ceil(max(0, right - metrics.width) / 46)))
        rowExtent = min(
          CellAddress.rowCount, rowExtent + Int(ceil(max(0, bottom - metrics.height) / 16)))
        metrics = SheetGridMetrics(
          columnCount: columnExtent, rowCount: rowExtent, columnWidths: widths, rowHeights: heights)
      }
    }
    grid.metrics = metrics
    grid.frame.size = NSSize(width: metrics.width, height: metrics.height)
    grid.updateEditorFrame()
    grid.updateAccessibilitySelection()
    updateHeaders()
  }

  @objc private func didScroll() {
    let visible = scroll.contentView.bounds
    var extended = false
    if visible.maxX > grid.metrics.width - 250 && columnExtent < CellAddress.columnCount {
      columnExtent = min(CellAddress.columnCount, columnExtent + 20)
      extended = true
    }
    if visible.maxY > grid.metrics.height - 260 && rowExtent < CellAddress.rowCount {
      rowExtent = min(CellAddress.rowCount, rowExtent + 100)
      extended = true
    }
    if extended { rebuildMetrics() }
    updateHeaders()
  }

  private func updateHeaders() {
    let origin = scroll.contentView.bounds.origin
    grid.canvas.cover(scroll.contentView.bounds.intersection(grid.bounds))
    columns.scrollOffset = origin.x
    rows.scrollOffset = origin.y
    columns.needsDisplay = true
    rows.needsDisplay = true
  }
}
