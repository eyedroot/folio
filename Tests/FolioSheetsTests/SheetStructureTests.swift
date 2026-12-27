import XCTest

@testable import FolioSheets

final class SheetStructureTests: XCTestCase {
  private func address(_ a1: String) -> CellAddress { CellAddress(a1)! }

  func testInsertRowsMovesValuesStylesAndFormulaReferences() throws {
    var sheet = Worksheet(
      name: "Sheet1",
      cells: [
        address("A1"): "heading", address("A2"): "10", address("A4"): "20",
        address("C1"): "=SUM($A$2:A4)+A1+1E10+IF(TRUE,1,0)",
        address("C4"): "=A2+\"A2\"",
      ])
    sheet.styles[address("A4")] = 3
    sheet.columnWidths[0] = 24
    sheet.originalCells = sheet.cells
    sheet.originalStyles = sheet.styles
    sheet.originalColumnWidths = sheet.columnWidths
    let originalCells = sheet.originalCells
    let originalStyles = sheet.originalStyles
    let originalWidths = sheet.originalColumnWidths
    try sheet.change(.rows, at: 2, count: 2, inserting: true)
    XCTAssertEqual(sheet.cells[address("A2")], "10")
    XCTAssertEqual(sheet.cells[address("A6")], "20")
    XCTAssertEqual(sheet.cells[address("C1")], "=SUM($A$2:A6)+A1+1E10+IF(TRUE,1,0)")
    XCTAssertEqual(sheet.cells[address("C6")], "=A2+\"A2\"")
    XCTAssertEqual(sheet.styles[address("A6")], 3)
    XCTAssertEqual(sheet.columnWidths[0], 24)
    XCTAssertEqual(sheet.originalCells, originalCells)
    XCTAssertEqual(sheet.originalStyles, originalStyles)
    XCTAssertEqual(sheet.originalColumnWidths, originalWidths)
  }

  func testDeleteRowsShrinksRangesAndInvalidatesRemovedReferences() throws {
    var sheet = Worksheet(
      name: "Sheet1",
      cells: [
        address("A1"): "=SUM(A2:A7)+SUM(A7:A2)+SUM(A3:A4)+A3+A8+A1",
        address("A3"): "remove", address("B6"): "move",
      ])
    sheet.styles[address("C4")] = 2
    try sheet.change(.rows, at: 2, count: 2, inserting: false)
    XCTAssertEqual(
      sheet.cells[address("A1")],
      "=SUM(A2:A5)+SUM(A5:A2)+SUM(#REF!)+#REF!+A6+A1")
    XCTAssertEqual(sheet.cells[address("B4")], "move")
    XCTAssertNil(sheet.styles[address("C4")])
  }

  func testDeleteRangesOnEitherSideAndBothEdges() throws {
    var sheet = Worksheet(
      name: "Sheet1",
      cells: [
        address("A1"): "=SUM(A1:A2)+SUM(A3:A5)+SUM(A4:A7)+SUM(A7:A9)+SUM(A10:A12)"
      ])
    try sheet.change(.rows, at: 3, count: 3, inserting: false)
    XCTAssertEqual(
      sheet.cells[address("A1")],
      "=SUM(A1:A2)+SUM(A3:A3)+SUM(A4:A4)+SUM(A4:A6)+SUM(A7:A9)")
  }

  func testInsertAndDeleteColumnsMoveWidthsAndPreserveReferenceLocksAndCase() throws {
    var sheet = Worksheet(
      name: "Sheet1",
      cells: [
        address("A1"): "=SUM( $b$2 : d$3 )+$B2+C$2+$D$2+\"C2\"",
        address("D2"): "value",
      ])
    sheet.styles[address("D2")] = 7
    sheet.columnWidths[1] = 12
    sheet.columnWidths[3] = 20
    try sheet.change(.columns, at: 2, count: 2, inserting: true)
    XCTAssertEqual(
      sheet.cells[address("A1")], "=SUM( $b$2 : f$3 )+$B2+E$2+$F$2+\"C2\"")
    XCTAssertEqual(sheet.cells[address("F2")], "value")
    XCTAssertEqual(sheet.styles[address("F2")], 7)
    XCTAssertEqual(sheet.columnWidths, [1: 12, 5: 20])
    try sheet.change(.columns, at: 2, count: 2, inserting: false)
    XCTAssertEqual(sheet.cells[address("A1")], "=SUM( $b$2 : d$3 )+$B2+C$2+$D$2+\"C2\"")
    XCTAssertEqual(sheet.cells[address("D2")], "value")
    XCTAssertEqual(sheet.styles[address("D2")], 7)
    XCTAssertEqual(sheet.columnWidths, [1: 12, 3: 20])
  }

  func testInvalidChangesAndOverflowLeaveAllDataUntouched() throws {
    let last = CellAddress(row: CellAddress.rowCount - 1, column: CellAddress.columnCount - 1)
    var sheet = Worksheet(name: "Sheet1", cells: [last: "end", address("A1"): "=XFD1"])
    sheet.styles[last] = 1
    sheet.columnWidths[last.column] = 10
    let cells = sheet.cells
    let styles = sheet.styles
    let widths = sheet.columnWidths
    for (axis, index, count) in [
      (SheetAxis.rows, -1, 1), (.rows, 0, 0), (.columns, 16_383, 2),
      (.rows, 0, 1), (.columns, 0, 1),
    ] {
      XCTAssertThrowsError(try sheet.change(axis, at: index, count: count, inserting: true))
      XCTAssertEqual(sheet.cells, cells)
      XCTAssertEqual(sheet.styles, styles)
      XCTAssertEqual(sheet.columnWidths, widths)
    }
    var references = Worksheet(name: "Sheet1", cells: [address("A1"): "=XFD1"])
    XCTAssertThrowsError(try references.change(.columns, at: 1, count: 1, inserting: true))
    XCTAssertEqual(references.cells[address("A1")], "=XFD1")
  }

  func testChangedWorkbookRoundTripsWithFormulasAndFormatting() throws {
    var original = Worksheet(
      name: "Sheet1",
      cells: [
        address("A1"): "2", address("A2"): "3", address("B1"): "=SUM(A1:A2)",
      ])
    original.styles[address("A2")] = 1
    original.columnWidths[0] = 18
    var book = try XLSXCodec.decode(XLSXCodec.encode(Workbook(sheets: [original])))
    try book.sheets[0].change(.rows, at: 1, count: 1, inserting: true)
    let reopened = try XLSXCodec.decode(XLSXCodec.encode(book))
    XCTAssertEqual(reopened.sheets[0].cells[address("B1")], "=SUM(A1:A3)")
    XCTAssertEqual(reopened.sheets[0].cells[address("A3")], "3")
    XCTAssertEqual(reopened.sheets[0].styles[address("A3")], 1)
    XCTAssertEqual(reopened.sheets[0].columnWidths[0], 18)
    XCTAssertEqual(SheetCalculator.calculate(reopened.sheets[0].cells)[address("B1")], .number(5))
  }

  func testUnknownStructuredReferencesNeverLeavePartiallyTranslatedFormulas() {
    var sheet = Worksheet(
      name: "S",
      cells: [
        address("A1"): "100", address("D1"): "=SUM(Table1[Amount])+A1",
      ])
    let original = sheet.cells
    XCTAssertThrowsError(try sheet.change(.rows, at: 0, count: 1, inserting: true))
    XCTAssertEqual(sheet.cells, original)
  }

  func testWholeColumnAndRowReferencesTrackChangesOnlyAlongTheirOwnAxis() throws {
    var sheet = Worksheet(
      name: "S",
      cells: [
        address("A1"): "10", address("B2"): "20", address("E5"): "=SUM($A:B)+SUM($1 : 2)",
      ])
    try sheet.change(.rows, at: 0, count: 1, inserting: true)
    XCTAssertEqual(sheet.cells[address("E6")], "=SUM($A:B)+SUM($2 : 3)")
    try sheet.change(.columns, at: 0, count: 1, inserting: true)
    XCTAssertEqual(sheet.cells[address("F6")], "=SUM($B:C)+SUM($2 : 3)")
    try sheet.change(.columns, at: 1, count: 2, inserting: false)
    XCTAssertEqual(sheet.cells[address("D6")], "=SUM(#REF!)+SUM($2 : 3)")
  }
}
