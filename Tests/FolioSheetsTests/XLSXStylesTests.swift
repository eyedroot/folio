import XCTest

@testable import FolioSheets

final class XLSXStylesTests: XCTestCase {
  func testRichFormattingUsesStandardStylesAndPreservesStyleIDs() throws {
    var book = Workbook()
    var format = SheetFormat()
    format.fontName = "Arial"
    format.fontSize = 18
    format.bold = true
    format.italic = true
    format.underline = true
    format.strikethrough = true
    format.textColor = 0x123456
    format.fill = 0xAABBCC
    format.borders.left = SheetBorder(line: .thin, color: 0x010203)
    format.borders.right = SheetBorder(line: .double)
    format.borders.top = SheetBorder(line: .dashed, color: 0xABCDEF)
    format.borders.bottom = SheetBorder(line: .dotted, color: 0x112233)
    format.alignment = .center
    format.vertical = .top
    format.wrap = true
    format.number = .currency
    let index = book.styleIndex(for: format)
    XCTAssertEqual(index, 64)
    XCTAssertEqual(book.styleIndex(for: format), index)
    book.sheets[0].cells[CellAddress("A1")!] = "123"
    book.sheets[0].styles[CellAddress("A1")!] = index
    let originalBytes = try XLSXCodec.encode(book)
    let originalParts = try XLSXCodec.readArchive(originalBytes)
    let styles = try XCTUnwrap(originalParts["xl/styles.xml"])
    let xml = try XCTUnwrap(String(data: styles, encoding: .utf8))
    XCTAssertTrue(xml.contains("<u"))
    XCTAssertTrue(xml.contains("<strike"))
    XCTAssertTrue(xml.contains("FF123456"))
    XCTAssertTrue(xml.contains("FFAABBCC"))
    XCTAssertTrue(xml.contains("style=\"double\""))
    XCTAssertTrue(xml.contains("wrapText=\"1\""))
    var decoded = try XLSXCodec.decode(originalBytes)
    XCTAssertTrue(decoded.usesFolioStyles)
    XCTAssertEqual(decoded.sheets[0].styles[CellAddress("A1")!], index)
    XCTAssertEqual(decoded.format(for: index), format)
    let unchangedStyles = try XLSXCodec.readArchive(XLSXCodec.encode(decoded))["xl/styles.xml"]
    XCTAssertEqual(unchangedStyles, styles)

    var second = format
    second.borders.left = SheetBorder(line: .medium)
    second.borders.bottom = SheetBorder(line: .thick, color: 0x123456)
    second.number = .percent
    let next = decoded.styleIndex(for: second)
    XCTAssertEqual(next, 65)
    decoded.sheets[0].styles[CellAddress("B1")!] = next
    var reopened = try XLSXCodec.decode(XLSXCodec.encode(decoded))
    XCTAssertEqual(reopened.format(for: index), format)
    XCTAssertEqual(reopened.format(for: next), second)
    XCTAssertEqual(reopened.styleIndex(for: format), index)
  }

  func testInvalidFolioMarkerPreservesForeignStylesAndCellEdits() throws {
    var parts = try XLSXCodec.readArchive(XLSXCodec.encode(Workbook()))
    let styles = try XCTUnwrap(parts["xl/styles.xml"])
    let xml = try XCTUnwrap(String(data: styles, encoding: .utf8))
    let foreign = Data(xml.replacingOccurrences(of: "Calibri", with: "Different Font").utf8)
    parts["xl/styles.xml"] = foreign
    var book = try XLSXCodec.decode(XLSXCodec.writeArchive(parts))
    XCTAssertFalse(book.usesFolioStyles)
    book.sheets[0].cells[CellAddress("A1")!] = "edit"
    let saved = try XLSXCodec.readArchive(XLSXCodec.encode(book))
    XCTAssertEqual(saved["xl/styles.xml"], foreign)
    XCTAssertEqual(
      try XLSXCodec.decode(XLSXCodec.writeArchive(saved)).sheets[0].cells[CellAddress("A1")!],
      "edit")
  }

  func testNumberFormatsRoundTripWithBuiltInExcelIDsAndLegacyStyles() throws {
    var book = try XLSXCodec.decode(XLSXCodec.encode(Workbook()))
    let formats: [(SheetFormat.Number, Int)] = [
      (.integer, 3), (.date, 14), (.time, 21), (.dateTime, 22), (.scientific, 11),
    ]
    for (offset, (number, _)) in formats.enumerated() {
      var format = SheetFormat(index: 63)
      format.number = number
      format.fill = 0xABCDEF
      let style = book.styleIndex(for: format)
      XCTAssertGreaterThanOrEqual(style, 64)
      XCTAssertEqual(book.styleIndex(for: format), style)
      let address = CellAddress(row: offset, column: 0)
      book.sheets[0].cells[address] = "45292.5"
      book.sheets[0].styles[address] = style
    }
    let encoded = try XLSXCodec.encode(book)
    let parts = try XLSXCodec.readArchive(encoded)
    let styles = try XLSXCodec.document(XCTUnwrap(parts["xl/styles.xml"]))
    let root = try XCTUnwrap(styles.rootElement())
    let xfs = XLSXCodec.children(try XCTUnwrap(XLSXCodec.first(root, "cellXfs")), "xf")
    XCTAssertEqual(xfs.count, 64 + formats.count)
    for (offset, (format, id)) in formats.enumerated() {
      XCTAssertEqual(XLSXCodec.attribute(xfs[64 + offset], "numFmtId"), String(id))
      let address = CellAddress(row: offset, column: 0)
      let reopened = try XLSXCodec.decode(encoded)
      XCTAssertEqual(reopened.sheets[0].cells[address], "45292.5")
      XCTAssertEqual(reopened.format(for: 64 + offset).number, format)
      XCTAssertEqual(reopened.format(for: 64 + offset).fill, 0xABCDEF)
    }
    let reopened = try XLSXCodec.decode(encoded)
    for index in 0..<64 {
      XCTAssertEqual(reopened.format(for: index), SheetFormat(index: index))
    }
  }

  func testWorkbookUsing1904DatesDoesNotDisplayIncorrect1900Serials() throws {
    var original = Workbook()
    let cell = CellAddress("A1")!
    var format = SheetFormat()
    format.number = .date
    let date = original.styleIndex(for: format)
    original.sheets[0].cells[cell] = "45123"
    original.sheets[0].styles[cell] = date
    var parts = try XLSXCodec.readArchive(XLSXCodec.encode(original))
    let xml = try XCTUnwrap(String(data: XCTUnwrap(parts["xl/workbook.xml"]), encoding: .utf8))
    parts["xl/workbook.xml"] = Data(
      xml.replacingOccurrences(of: "<sheets>", with: "<workbookPr date1904=\"1\"/><sheets>").utf8)
    let book = try XLSXCodec.decode(XLSXCodec.writeArchive(parts))
    XCTAssertFalse(book.usesFolioStyles)
    XCTAssertEqual(book.sheets[0].cells[cell], "45123")
    XCTAssertEqual(
      try XLSXCodec.readArchive(XLSXCodec.encode(book))["xl/styles.xml"], parts["xl/styles.xml"])
  }
}
