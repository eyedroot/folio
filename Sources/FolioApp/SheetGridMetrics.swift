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

  init(columnCount: Int, rowCount: Int, columnWidths: [Int: Double]) {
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
  }

  static func columnCount(used: Int, selected: Int) -> Int {
    min(CellAddress.columnCount, max(minimumColumns, max(used, selected) + 21))
  }

  static func rowCount(used: Int, selected: Int) -> Int {
    min(CellAddress.rowCount, max(minimumRows, max(used, selected) + 101))
  }

  var width: CGFloat { offsets.last ?? 0 }
  var height: CGFloat { CGFloat(rowCount) * Self.rowHeight }
  func width(of column: Int) -> CGFloat { offsets[column + 1] - offsets[column] }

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
    guard point.y >= 0, point.y < height, point.y.isFinite, let column = column(at: point.x)
    else { return nil }
    return CellAddress(row: Int(point.y / Self.rowHeight), column: column)
  }

  func cellRect(_ address: CellAddress) -> NSRect {
    guard (0..<rowCount).contains(address.row), (0..<columnCount).contains(address.column)
    else { return .zero }
    return NSRect(
      x: offsets[address.column], y: CGFloat(address.row) * Self.rowHeight,
      width: width(of: address.column), height: Self.rowHeight)
  }

  func selectionRect(from first: CellAddress, to last: CellAddress) -> NSRect {
    let low = CellAddress(row: min(first.row, last.row), column: min(first.column, last.column))
    let high = CellAddress(row: max(first.row, last.row), column: max(first.column, last.column))
    return cellRect(low).union(cellRect(high))
  }

  func visibleRows(in rect: NSRect) -> Range<Int> {
    guard rect.height > 0, rect.maxY > 0, rect.minY < height else { return 0..<0 }
    let first = max(0, Int(max(0, rect.minY) / Self.rowHeight))
    let last = min(rowCount, Int(min(height, rect.maxY).nextDown / Self.rowHeight) + 1)
    return first..<max(first, last)
  }

  func visibleColumns(in rect: NSRect) -> Range<Int> {
    guard rect.width > 0, rect.maxX > 0, rect.minX < width,
      let first = column(at: max(0, rect.minX)),
      let last = column(at: min(width, rect.maxX).nextDown)
    else { return 0..<0 }
    return first..<(last + 1)
  }
}
