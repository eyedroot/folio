import AppKit
import FolioSheets

struct SheetClipboard: Codable {
  struct Cell: Codable {
    let row: Int
    let column: Int
    let input: String
    let formatIndex: Int?
  }

  static let drawingType = NSPasteboard.PasteboardType("app.eyedroot.Folio.sheet-drawing")
  static let type = NSPasteboard.PasteboardType("app.eyedroot.Folio.sheet-cells")
  static let maximumBytes = 8 * 1024 * 1024
  static let maximumCells = 100_000

  let row: Int
  let column: Int
  let rows: Int
  let columns: Int
  let cut: Bool
  let formats: [SheetFormat]?
  let cells: [Cell]

  var isValid: Bool {
    guard row >= 0, row < CellAddress.rowCount, column >= 0, column < CellAddress.columnCount,
      rows > 0, columns > 0, rows <= CellAddress.rowCount - row,
      columns <= CellAddress.columnCount - column,
      rows <= Self.maximumCells / columns, cells.count == rows * columns
    else { return false }
    guard formats?.allSatisfy(\.isValid) != false, (formats?.count ?? 0) <= cells.count else {
      return false
    }
    var positions = Set<Int>()
    for cell in cells {
      guard (0..<rows).contains(cell.row), (0..<columns).contains(cell.column),
        cell.input.utf16.count <= 32_767,
        positions.insert(cell.row * columns + cell.column).inserted
      else { return false }
      if let index = cell.formatIndex {
        guard let formats, formats.indices.contains(index) else { return false }
      }
    }
    return true
  }
}
