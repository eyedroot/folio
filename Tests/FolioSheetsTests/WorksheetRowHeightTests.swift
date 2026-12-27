import Foundation
import XCTest

@testable import FolioSheets

final class WorksheetRowHeightTests: XCTestCase {
  func testHeightsRoundTripOnFilledAndEmptyRowsAndCanBeReset() throws {
    var book = Workbook()
    book.sheets[0].cells[CellAddress("A1")!] = "value"
    book.sheets[0].rowHeights = [0: 42, 2: 80, CellAddress.rowCount - 1: 400]
    var reopened = try XLSXCodec.decode(XLSXCodec.encode(book))
    XCTAssertEqual(reopened.sheets[0].rowHeights, [0: 42, 2: 80, CellAddress.rowCount - 1: 400])
    XCTAssertEqual(reopened.sheets[0].cells[CellAddress("A1")!], "value")
    reopened.sheets[0].rowHeights[0] = 16
    reopened.sheets[0].rowHeights[2] = nil
    let result = try XLSXCodec.decode(XLSXCodec.encode(reopened))
    XCTAssertEqual(result.sheets[0].rowHeights, [0: 16, CellAddress.rowCount - 1: 400])
    XCTAssertEqual(result.sheets[0].cells[CellAddress("A1")!], "value")
  }

  func testForeignRowAttributesRemainAndHeightEditsAreRejected() throws {
    var book = Workbook()
    book.sheets[0].cells[CellAddress("A1")!] = "one"
    book.sheets[0].rowHeights[0] = 42
    var parts = try XLSXCodec.readArchive(XLSXCodec.encode(book))
    let originalSheet = try XCTUnwrap(parts["xl/worksheets/sheet1.xml"])
    let xml = try XLSXCodec.document(originalSheet)
    let row = try XCTUnwrap(try xml.nodes(forXPath: "//*[local-name()='row']").first as? XMLElement)
    let originalHeight = try XCTUnwrap(XLSXCodec.attribute(row, "ht"))
    XLSXCodec.setAttribute(row, "hidden", "1")
    XLSXCodec.setAttribute(row, "outlineLevel", "2")
    parts["xl/worksheets/sheet1.xml"] = xml.xmlData(options: [.nodePreserveAll])
    let styles = try XCTUnwrap(parts["xl/styles.xml"])
    let styleXML = try XCTUnwrap(String(data: styles, encoding: .utf8))
    parts["xl/styles.xml"] = Data(
      styleXML.replacingOccurrences(of: "name=\"Folio\"", with: "name=\"External\"").utf8)
    var foreign = try XLSXCodec.decode(XLSXCodec.writeArchive(parts))
    XCTAssertFalse(foreign.usesFolioStyles)
    foreign.sheets[0].cells[CellAddress("A1")!] = "two"
    let saved = try XLSXCodec.encode(foreign)
    let savedParts = try XLSXCodec.readArchive(saved)
    let savedXML = try XLSXCodec.document(XCTUnwrap(savedParts["xl/worksheets/sheet1.xml"]))
    let savedRow = try XCTUnwrap(
      try savedXML.nodes(forXPath: "//*[local-name()='row']").first as? XMLElement)
    XCTAssertEqual(XLSXCodec.attribute(savedRow, "hidden"), "1")
    XCTAssertEqual(XLSXCodec.attribute(savedRow, "outlineLevel"), "2")
    XCTAssertEqual(XLSXCodec.attribute(savedRow, "ht"), originalHeight)
    foreign.sheets[0].rowHeights[0] = 80
    XCTAssertThrowsError(try XLSXCodec.encode(foreign))
  }

  func testInsertDeleteRowsMoveHeightsAndRejectOverflow() throws {
    var sheet = Worksheet(name: "Sheet1")
    sheet.rowHeights = [0: 30, 2: 40, 4: 50]
    try sheet.change(.rows, at: 1, count: 2, inserting: true)
    XCTAssertEqual(sheet.rowHeights, [0: 30, 4: 40, 6: 50])
    try sheet.change(.rows, at: 3, count: 2, inserting: false)
    XCTAssertEqual(sheet.rowHeights, [0: 30, 4: 50])
    try sheet.change(.columns, at: 0, count: 1, inserting: true)
    XCTAssertEqual(sheet.rowHeights, [0: 30, 4: 50])
    sheet.rowHeights[CellAddress.rowCount - 1] = 35
    XCTAssertThrowsError(try sheet.change(.rows, at: 0, count: 1, inserting: true))
    XCTAssertEqual(sheet.rowHeights[CellAddress.rowCount - 1], 35)
  }
}
