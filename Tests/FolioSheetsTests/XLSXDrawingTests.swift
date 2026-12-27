import CoreGraphics
import XCTest

@testable import FolioSheets

final class XLSXDrawingTests: XCTestCase {
  private let png = Data(
    base64Encoded:
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/aXcAAAAASUVORK5CYII="
  )!

  private func workbook() -> Workbook {
    var first = Worksheet(
      name: "예산",
      cells: [
        CellAddress("A1")!: "항목", CellAddress("B1")!: "금액",
        CellAddress("A2")!: "식비", CellAddress("B2")!: "3",
        CellAddress("A3")!: "교통", CellAddress("B3")!: "5",
      ])
    first.drawings = [
      SheetDrawing(content: .image(png), frame: CGRect(x: 14, y: 28, width: 120, height: 90)),
      SheetDrawing(
        content: .shape(.arrow), frame: CGRect(x: 180, y: 30, width: 200, height: 80),
        text: "가격 & 수량\n합계", fill: 0xEEEEEE, stroke: 0x112233,
        textColor: 0x445566, lineWidth: 2, fontSize: 16),
      SheetDrawing(
        content: .chart(
          SheetChart(
            kind: .column, first: CellAddress("A1")!, last: CellAddress("B3")!,
            hasHeader: true, hasCategories: true)),
        frame: CGRect(x: 100, y: 150, width: 420, height: 260), text: "이번 달"),
    ]
    return Workbook(sheets: [first, Worksheet(name: "다음")])
  }

  func testImagesShapesAndChartsRoundTripThroughStandardParts() throws {
    let input = workbook()
    let bytes = try XLSXCodec.encode(input)
    let parts = try XLSXCodec.readArchive(bytes)
    let drawings = try XCTUnwrap(
      parts.first { $0.key.hasPrefix("xl/drawings/folio-") && $0.key.hasSuffix(".xml") })
    let xml = try XCTUnwrap(String(data: drawings.value, encoding: .utf8))
    XCTAssertTrue(xml.contains("absoluteAnchor"))
    XCTAssertTrue(xml.contains("<xdr:pic>"))
    XCTAssertTrue(xml.contains("<xdr:sp>"))
    XCTAssertTrue(xml.contains("<xdr:graphicFrame>"))
    XCTAssertTrue(parts.keys.contains { $0.hasPrefix("xl/media/folio-") && $0.hasSuffix(".png") })
    let chart = try XCTUnwrap(parts.first { $0.key.hasPrefix("xl/charts/folio-") })
    XCTAssertTrue(try XCTUnwrap(String(data: chart.value, encoding: .utf8)).contains("$A$2:$A$3"))
    let reopened = try XLSXCodec.decode(bytes)
    XCTAssertEqual(reopened.sheets[0].drawings, input.sheets[0].drawings)
    XCTAssertTrue(reopened.sheets[1].drawings.isEmpty)
    XCTAssertFalse(reopened.sheets[0].hasForeignDrawing)
    let unchanged = try XLSXCodec.readArchive(XLSXCodec.encode(reopened))
    XCTAssertEqual(unchanged[drawings.key], drawings.value)
    XCTAssertEqual(unchanged[chart.key], chart.value)
  }

  func testMoveDeleteAndChartRefreshPersist() throws {
    var book = try XLSXCodec.decode(XLSXCodec.encode(workbook()))
    book.sheets[0].drawings[0].frame.origin.x = 300
    book.sheets[0].drawings.remove(at: 1)
    book.sheets[0].cells[CellAddress("B2")!] = "7"
    let result = try XLSXCodec.decode(XLSXCodec.encode(book))
    XCTAssertEqual(result.sheets[0].drawings.count, 2)
    XCTAssertEqual(result.sheets[0].drawings[0].frame.origin.x, 300)
    let parts = try XLSXCodec.readArchive(XLSXCodec.encode(book))
    let chart = try XCTUnwrap(parts.first { $0.key.hasPrefix("xl/charts/folio-") })
    let chartText = try XCTUnwrap(String(data: chart.value, encoding: .utf8))
    XCTAssertTrue(chartText.contains(">7.0<"))
    book.sheets[0].drawings.removeAll()
    let emptyBytes = try XLSXCodec.encode(book)
    let empty = try XLSXCodec.decode(emptyBytes)
    XCTAssertTrue(empty.sheets[0].drawings.isEmpty)
    let emptyParts = try XLSXCodec.readArchive(emptyBytes)
    XCTAssertFalse(emptyParts.keys.contains { $0.hasPrefix("xl/drawings/folio-") })
    XCTAssertFalse(emptyParts.keys.contains { $0.hasPrefix("xl/charts/folio-") })
    XCTAssertFalse(emptyParts.keys.contains { $0.hasPrefix("xl/media/folio-") })
  }

  func testRenameAndReorderKeepEachSheetsDrawingsAndChartReferences() throws {
    var book = try XLSXCodec.decode(XLSXCodec.encode(workbook()))
    book.sheets[0].name = "新しい名前"
    book.sheets.swapAt(0, 1)
    let bytes = try XLSXCodec.encode(book)
    let reopened = try XLSXCodec.decode(bytes)
    XCTAssertEqual(reopened.sheets.map(\.name), ["다음", "新しい名前"])
    XCTAssertTrue(reopened.sheets[0].drawings.isEmpty)
    XCTAssertEqual(reopened.sheets[1].drawings.count, 3)
    let parts = try XLSXCodec.readArchive(bytes)
    let chart = try XCTUnwrap(parts.first { $0.key.hasPrefix("xl/charts/folio-") })
    XCTAssertTrue(try XCTUnwrap(String(data: chart.value, encoding: .utf8)).contains("新しい名前"))
  }

  func testUnknownDrawingChangesStayUntouchedAndCannotBeReplaced() throws {
    let source = try XLSXCodec.encode(workbook())
    var parts = try XLSXCodec.readArchive(source)
    let path = try XCTUnwrap(
      parts.keys.first { $0.hasPrefix("xl/drawings/folio-") && $0.hasSuffix(".xml") })
    let sourceXML = try XCTUnwrap(String(data: parts[path]!, encoding: .utf8))
    let modified = Data(
      sourceXML.replacingOccurrences(of: "</xdr:wsDr>", with: "<xdr:extLst/></xdr:wsDr>").utf8)
    parts[path] = modified
    var book = try XLSXCodec.decode(XLSXCodec.writeArchive(parts))
    XCTAssertTrue(book.sheets[0].hasForeignDrawing)
    XCTAssertTrue(book.sheets[0].drawings.isEmpty)
    let saved = try XLSXCodec.readArchive(XLSXCodec.encode(book))
    XCTAssertEqual(saved[path], modified)
    book.sheets[0].drawings.append(
      SheetDrawing(content: .shape(.rect), frame: CGRect(x: 1, y: 2, width: 30, height: 40)))
    XCTAssertThrowsError(try XLSXCodec.encode(book))
  }

  func testUnrecognizedDrawingMetadataCannotBeSilentlyErased() throws {
    var parts = try XLSXCodec.readArchive(XLSXCodec.encode(workbook()))
    let path = try XCTUnwrap(parts.keys.first { $0.hasPrefix("xl/drawings/folio-") })
    let original = try XCTUnwrap(String(data: XCTUnwrap(parts[path]), encoding: .utf8))
    let annotated = original.replacingOccurrences(
      of: "<xdr:clientData/>", with: "<!--annotation--><xdr:clientData/>")
    parts[path] = Data(annotated.utf8)
    let reopened = try XLSXCodec.decode(XLSXCodec.writeArchive(parts))
    XCTAssertTrue(reopened.sheets[0].hasForeignDrawing)
    XCTAssertFalse(reopened.canEditSheetStructure)
    XCTAssertEqual(
      try XLSXCodec.readArchive(XLSXCodec.encode(reopened))[path], Data(annotated.utf8))
  }

  func testDrawingCoordinatesAndSheetSizesUseMatchingExcelUnits() throws {
    var input = workbook()
    input.sheets[0].rowHeights = [0: 40]
    let parts = try XLSXCodec.readArchive(XLSXCodec.encode(input))
    let xml = try XLSXCodec.document(XCTUnwrap(parts["xl/worksheets/sheet1.xml"]))
    let sheet = try XCTUnwrap(xml.rootElement())
    let size = try XCTUnwrap(XLSXCodec.first(sheet, "sheetFormatPr"))
    XCTAssertEqual(XLSXCodec.attribute(size, "defaultColWidth"), "16")
    XCTAssertEqual(XLSXCodec.attribute(size, "defaultRowHeight"), "19.5")
    let row = try XCTUnwrap(
      XLSXCodec.first(try XCTUnwrap(XLSXCodec.first(sheet, "sheetData")), "row"))
    XCTAssertEqual(XLSXCodec.attribute(row, "ht").flatMap(Double.init), 30)
    let drawingPath = try XCTUnwrap(parts.keys.first { $0.hasPrefix("xl/drawings/folio-") })
    let drawings = try XLSXCodec.document(XCTUnwrap(parts[drawingPath]))
    let anchor = try XCTUnwrap(
      XLSXCodec.first(try XCTUnwrap(drawings.rootElement()), "absoluteAnchor"))
    let pos = try XCTUnwrap(XLSXCodec.first(anchor, "pos"))
    let extent = try XCTUnwrap(XLSXCodec.first(anchor, "ext"))
    XCTAssertEqual(XLSXCodec.attribute(pos, "x").flatMap(Int.init), 14 * 9525)
    XCTAssertEqual(XLSXCodec.attribute(pos, "y").flatMap(Int.init), 28 * 9525)
    XCTAssertEqual(XLSXCodec.attribute(extent, "cx").flatMap(Int.init), 120 * 9525)
    XCTAssertEqual(XLSXCodec.attribute(extent, "cy").flatMap(Int.init), 90 * 9525)
    let book = try XLSXCodec.decode(XLSXCodec.writeArchive(parts))
    XCTAssertEqual(book.sheets[0].rowHeights, [0: 40])
    XCTAssertTrue(book.canEditSheetStructure)
  }
}
