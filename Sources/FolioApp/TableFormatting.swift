import FolioCore
import FolioStrings
import SwiftUI

extension TableHeader {
  var title: String {
    switch self {
    case .horizontal: L("First Row")
    case .vertical: L("First Column")
    case .both: L("First Row and Column")
    case .none: L("No Headers")
    }
  }
}

extension TableFill {
  var title: String {
    switch self {
    case .red: L("Red")
    case .orange: L("Orange")
    case .yellow: L("Yellow")
    case .green: L("Green")
    case .blue: L("Blue")
    case .purple: L("Purple")
    case .pink: L("Pink")
    case .gray: L("Gray")
    }
  }

  var color: Color {
    switch self {
    case .red: .red
    case .orange: .orange
    case .yellow: .yellow
    case .green: .green
    case .blue: .blue
    case .purple: .purple
    case .pink: .pink
    case .gray: .gray
    }
  }
}

extension TableSpan {
  var rowRange: Range<Int> { origin.row..<(origin.row + rows) }
  var columnRange: Range<Int> { origin.column..<(origin.column + columns) }
  var cells: [TableCell] {
    rowRange.flatMap { row in columnRange.map { TableCell(row, $0) } }
  }

  func contains(_ cell: TableCell) -> Bool {
    rowRange.contains(cell.row) && columnRange.contains(cell.column)
  }

  func encompassing(_ other: TableSpan) -> TableSpan {
    let start = TableCell(
      min(origin.row, other.origin.row), min(origin.column, other.origin.column))
    return TableSpan(
      origin: start,
      rows: max(rowRange.upperBound, other.rowRange.upperBound) - start.row,
      columns: max(columnRange.upperBound, other.columnRange.upperBound) - start.column)
  }
}

extension TableFormat {
  func merging(_ span: TableSpan, rows: Int, columns: Int) -> TableFormat? {
    guard span.rows > 1 || span.columns > 1, span.rows > 0, span.columns > 0,
      span.origin.row >= 0, span.origin.column >= 0, span.rows <= rows - span.origin.row,
      span.columns <= columns - span.origin.column, !merges.contains(span)
    else { return nil }
    var next = self
    for old in merges
    where span.rowRange.overlaps(old.rowRange) && span.columnRange.overlaps(old.columnRange) {
      guard span.encompassing(old) == span else { return nil }
      next.unmerge(at: old.origin)
    }
    next.merge(span)
    return next.merges.contains(span) ? next : nil
  }

  func filling(_ selection: TableSpan, with fill: TableFill?) -> TableFormat {
    var result = self
    for cell in selection.cells { result.setFill(fill, at: cell) }
    return result
  }

  func visibleSpans(rows: Int, columns: Int) -> [TableSpan] {
    var spans = [TableSpan]()
    for row in 0..<rows {
      for column in 0..<columns {
        let cell = TableCell(row, column)
        let area = span(at: cell)
        if area.origin == cell { spans.append(area) }
      }
    }
    return spans
  }
}

enum TableCommand: Equatable {
  case addRowAbove, addRowBelow, addColumnLeft, addColumnRight
  case deleteRows, deleteColumns
  case merge, mergeRight, mergeDown, unmerge
  case fill(TableFill?)
  case align(MediaAlignment?)

  var symbol: String {
    switch self {
    case .addRowAbove: "rectangle.topthird.inset.filled"
    case .addRowBelow: "rectangle.bottomthird.inset.filled"
    case .addColumnLeft: "rectangle.leftthird.inset.filled"
    case .addColumnRight: "rectangle.rightthird.inset.filled"
    case .deleteRows, .deleteColumns: "trash"
    case .merge: "arrow.down.right.and.arrow.up.left"
    case .unmerge: "arrow.up.left.and.arrow.down.right"
    case .mergeRight: "arrow.right.to.line"
    case .mergeDown: "arrow.down.to.line"
    case .fill(let color): color == nil ? "slash.circle" : "circle.fill"
    case .align(let alignment): alignment?.symbol ?? "arrow.uturn.backward"
    }
  }
}

struct TableSelection {
  let area: TableSpan
  let format: TableFormat
  let rowCount: Int
  let columnCount: Int

  var fillState: (color: TableFill?, uniform: Bool) {
    let color = format.fill(at: area.origin)
    let uniform = area.rowRange.allSatisfy { row in
      area.columnRange.allSatisfy { format.fill(at: TableCell(row, $0)) == color }
    }
    return (color, uniform)
  }

  func title(_ command: TableCommand) -> String {
    switch command {
    case .addRowAbove: L("Add Row Above")
    case .addRowBelow: L("Add Row Below")
    case .addColumnLeft: L("Add Column to the Left")
    case .addColumnRight: L("Add Column to the Right")
    case .deleteRows:
      area.rows == 1
        ? L("Delete Row")
        : L("Delete Rows (\(area.rows.formatted(.number.locale(Language.locale))))")
    case .deleteColumns:
      area.columns == 1
        ? L("Delete Column")
        : L("Delete Columns (\(area.columns.formatted(.number.locale(Language.locale))))")
    case .merge: L("Merge Cells")
    case .mergeRight: L("Merge Right")
    case .mergeDown: L("Merge Down")
    case .unmerge: L("Unmerge Cells")
    case .fill: L("Cell Color")
    case .align: L("Cell alignment")
    }
  }

  func isAligned(_ alignment: MediaAlignment?) -> Bool {
    guard canPerform(.align(alignment)) else { return false }
    return area.rowRange.allSatisfy { row in
      area.columnRange.allSatisfy { format.alignment(at: TableCell(row, $0)) == alignment }
    }
  }

  func canPerform(_ command: TableCommand) -> Bool {
    guard area.rows > 0, area.columns > 0, area.origin.row >= 0, area.origin.column >= 0,
      area.rowRange.upperBound <= rowCount, area.columnRange.upperBound <= columnCount
    else { return false }
    switch command {
    case .deleteRows: return area.rows < rowCount
    case .deleteColumns: return area.columns < columnCount
    case .merge, .mergeRight, .mergeDown: return merged(command) != nil
    case .unmerge: return format.merges.contains { area.encompassing($0) == area }
    case .align(let alignment): return format.canAlign(area, to: alignment)
    default: return true
    }
  }

  private func merged(_ command: TableCommand) -> TableFormat? {
    let span = TableSpan(
      origin: area.origin, rows: area.rows + (command == .mergeDown ? 1 : 0),
      columns: area.columns + (command == .mergeRight ? 1 : 0))
    return format.merging(span, rows: rowCount, columns: columnCount)
  }

  func apply(_ command: TableCommand, to block: inout VisualBlock) -> TableCell? {
    guard let table = block.table, table.rowCount == rowCount, table.columnCount == columnCount,
      block.tableFormat == format, canPerform(command)
    else { return nil }
    var row = area.origin.row
    var column = area.origin.column
    switch command {
    case .addRowAbove, .addRowBelow:
      if command == .addRowBelow { row = area.rowRange.upperBound }
      block.addTableRow(at: row)
    case .addColumnLeft, .addColumnRight:
      if command == .addColumnRight { column = area.columnRange.upperBound }
      block.addTableColumn(at: column)
    case .deleteRows:
      block.deleteTableRows(area.rowRange)
      row = min(row, rowCount - area.rows - 1)
    case .deleteColumns:
      block.deleteTableColumns(area.columnRange)
      column = min(column, columnCount - area.columns - 1)
    case .merge, .mergeDown, .mergeRight:
      guard let next = merged(command) else { return nil }
      block.setTableFormat(next)
    case .unmerge:
      var next = format
      for span in format.merges where area.encompassing(span) == area {
        next.unmerge(at: span.origin)
      }
      block.setTableFormat(next)
    case .fill(let fill):
      block.setTableFormat(format.filling(area, with: fill))
      return nil
    case .align(let alignment):
      var next = format
      for row in area.rowRange {
        for column in area.columnRange { next.setAlignment(alignment, at: TableCell(row, column)) }
      }
      block.setTableFormat(next)
      return nil
    }
    return block.tableFormat.span(at: TableCell(row, column)).origin
  }
}
