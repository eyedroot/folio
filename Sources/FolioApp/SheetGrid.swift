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
  private var knownSheet = -1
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
    if knownSheet != sheetIndex {
      grid.endEditingForSheetChange()
      knownSheet = sheetIndex
      knownRevision = -1
      columnExtent = SheetGridMetrics.minimumColumns
      rowExtent = SheetGridMetrics.minimumRows
      scroll.contentView.scroll(to: .zero)
      scroll.reflectScrolledClipView(scroll.contentView)
    }
    if knownRevision != revision {
      knownRevision = revision
      let usedColumn = session.sheet.cells.keys.lazy.map(\.column).max() ?? 0
      let usedRow = session.sheet.cells.keys.lazy.map(\.row).max() ?? 0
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
    updateHeaders()
    if knownSelection != selection {
      knownSelection = selection
      grid.revealSelection()
    }
    if knownFocus == -1, !session.focusesOnOpen { knownFocus = focus }
    if knownFocus != focus {
      knownFocus = focus
      DispatchQueue.main.async { [weak self] in
        guard let self, let window = self.window else { return }
        window.makeFirstResponder(self.grid)
      }
    }
  }

  func selectionChanged() {
    grid.needsDisplay = true
    updateHeaders()
  }

  func previewColumn(_ column: Int, width: Double) {
    rebuildMetrics(preview: [column: width])
  }

  private func rebuildMetrics(preview: [Int: Double] = [:]) {
    let widths = grid.session.sheet.columnWidths.merging(preview) { $1 }
    let metrics = SheetGridMetrics(
      columnCount: columnExtent, rowCount: rowExtent, columnWidths: widths)
    grid.metrics = metrics
    grid.frame.size = NSSize(width: metrics.width, height: metrics.height)
    grid.updateEditorFrame()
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
