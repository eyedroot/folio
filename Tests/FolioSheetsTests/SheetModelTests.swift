import XCTest

@testable import FolioSheets

final class SheetModelTests: XCTestCase {
  func testExcelAddressLimitsAndDollarReferences() {
    for (a1, row, column) in [
      ("A1", 0, 0), ("Z10", 9, 25), ("AA3", 2, 26), ("XFD1048576", 1_048_575, 16_383),
    ] {
      let address = CellAddress(row: row, column: column)
      XCTAssertEqual(CellAddress(a1.lowercased()), address)
      XCTAssertEqual(address.description, a1)
    }
    XCTAssertEqual(CellAddress("$ab$125"), CellAddress(row: 124, column: 27))
    for input in [
      "", "1", "A", "XFE1", "A1048577", "AA0", "A-1", "A01", "A1abc", "$A$$1", "A１",
      "A" + String(repeating: "9", count: 80),
    ] {
      XCTAssertNil(CellAddress(input), input)
    }
  }

  func testStylesHaveStableDistinctIndexes() {
    XCTAssertEqual(SheetFormat().index, 0)
    for index in 0..<SheetFormat.count {
      XCTAssertEqual(SheetFormat(index: index).index, index)
    }
    var format = SheetFormat()
    format.number = .percent
    format.alignment = .center
    format.bold = true
    format.italic = true
    XCTAssertEqual(SheetFormat(index: format.index), format)
  }
}
