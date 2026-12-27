import AppKit
import FolioSheets

struct SheetGridMetrics {
  static let rowHeight: CGFloat = 26
  static let rowHeader: CGFloat = 48
  static let columnHeader: CGFloat = 26
  static let minimumRows = 200
  static let minimumColumns = 26
  let rowCount: Int
  let columnCount: Int
  let offsets: [CGFloat]
  private let rowHeights: [Int: CGFloat]
  private let changedRows: [Int]
  private let rowAdjustments: [CGFloat]

  init(
    columnCount: Int, rowCount: Int, columnWidths: [Int: Double],
    rowHeights: [Int: Double] = [:]
  ) {
    self.columnCount = min(max(1, columnCount), CellAddress.columnCount)
    self.rowCount = min(max(1, rowCount), CellAddress.rowCount)
    var offsets: [CGFloat] = [0]
    offsets.reserveCapacity(self.columnCount + 1)
    for column in 0..<self.columnCount {
      let units = columnWidths[column]
      let width = units.map { $0.isFinite ? max(46, min(CGFloat($0) * 7 + 8, 550)) : 112 } ?? 112
      offsets.append(offsets[offsets.count - 1] + width)
    }
    self.offsets = offsets
    var heights: [Int: CGFloat] = [:]
    for (row, value) in rowHeights where (0..<self.rowCount).contains(row) && value.isFinite {
      let height = max(16, min(CGFloat(value), 400))
      if height != Self.rowHeight { heights[row] = height }
    }
    self.rowHeights = heights
    changedRows = heights.keys.sorted()
    var adjustments: [CGFloat] = [0]
    for row in changedRows {
      adjustments.append(adjustments[adjustments.count - 1] + heights[row]! - Self.rowHeight)
    }
    rowAdjustments = adjustments
  }

  static func columnCount(used: Int, selected: Int) -> Int {
    min(CellAddress.columnCount, max(minimumColumns, max(used, selected) + 21))
  }

  static func rowCount(used: Int, selected: Int) -> Int {
    min(CellAddress.rowCount, max(minimumRows, max(used, selected) + 101))
  }

  var width: CGFloat { offsets.last ?? 0 }
  var height: CGFloat { rowOffset(rowCount) }
  func width(of column: Int) -> CGFloat { offsets[column + 1] - offsets[column] }
  func height(of row: Int) -> CGFloat { rowHeights[row] ?? Self.rowHeight }

  func rowOffset(_ row: Int) -> CGFloat {
    let row = max(0, min(row, rowCount))
    var low = 0
    var high = changedRows.count
    while low < high {
      let middle = (low + high) / 2
      if changedRows[middle] < row { low = middle + 1 } else { high = middle }
    }
    return CGFloat(row) * Self.rowHeight + rowAdjustments[low]
  }

  private func row(at y: CGFloat) -> Int? {
    guard y >= 0, y < height, y.isFinite else { return nil }
    var low = 0
    var high = rowCount
    while low + 1 < high {
      let middle = (low + high) / 2
      if rowOffset(middle) <= y { low = middle } else { high = middle }
    }
    return low
  }

  private func column(at x: CGFloat) -> Int? {
    guard x >= 0, x < width, x.isFinite else { return nil }
    var low = 0
    var high = columnCount
    while low + 1 < high {
      let middle = (low + high) / 2
      if offsets[middle] <= x { low = middle } else { high = middle }
    }
    return low
  }

  func address(at point: NSPoint) -> CellAddress? {
    guard let row = row(at: point.y), let column = column(at: point.x)
    else { return nil }
    return CellAddress(row: row, column: column)
  }

  func cellRect(_ address: CellAddress) -> NSRect {
    guard (0..<rowCount).contains(address.row), (0..<columnCount).contains(address.column)
    else { return .zero }
    return NSRect(
      x: offsets[address.column], y: rowOffset(address.row),
      width: width(of: address.column), height: height(of: address.row))
  }

  func selectionRect(from first: CellAddress, to last: CellAddress) -> NSRect {
    let low = CellAddress(row: min(first.row, last.row), column: min(first.column, last.column))
    let high = CellAddress(row: max(first.row, last.row), column: max(first.column, last.column))
    return cellRect(low).union(cellRect(high))
  }

  func visibleRows(in rect: NSRect) -> Range<Int> {
    guard rect.height > 0, rect.maxY > 0, rect.minY < height,
      let first = row(at: max(0, rect.minY)), let last = row(at: min(height, rect.maxY).nextDown)
    else { return 0..<0 }
    return first..<(last + 1)
  }

  func visibleColumns(in rect: NSRect) -> Range<Int> {
    guard rect.width > 0, rect.maxX > 0, rect.minX < width,
      let first = column(at: max(0, rect.minX)),
      let last = column(at: min(width, rect.maxX).nextDown)
    else { return 0..<0 }
    return first..<(last + 1)
  }
}
