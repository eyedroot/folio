import Foundation
import XCTest

@testable import FolioSheets

final class XLSXCellSafetyTests: XCTestCase {
  func testSimpleSharedStringCanBeEditedButRichStringCannot() throws {
    let shared = try XLSXCodec.readSharedStrings(
      Data(
        """
        <sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><si><t>simple</t></si><si><r><rPr><b/></rPr><t>rich</t></r></si></sst>
        """.utf8))
    let source = Data(
      """
      <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row></sheetData></worksheet>
      """.utf8)
    var sheet = try XLSXCodec.readSheet(source, shared: shared.values, rich: shared.rich)
    sheet.cells[CellAddress("A1")!] = "new"
    XCTAssertNoThrow(try XLSXCodec.updateSheet(source, sheet: sheet, usesFolioStyles: false))
    sheet.cells[CellAddress("B1")!] = "changed"
    XCTAssertThrowsError(try XLSXCodec.updateSheet(source, sheet: sheet, usesFolioStyles: false))
  }
  private let source = Data(
    """
    <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="1"><c r="A1"><v>1</v></c><c r="B1" cm="4"><f>1/A1</f><v>1</v></c><c r="C1"><f>UNKNOWN(A1)</f><v>42</v></c></row></sheetData></worksheet>
    """.utf8)

  func testStyleOnlyPreservesMetadataAndUpdatesKnownErrorCache() throws {
    var sheet = try XLSXCodec.readSheet(source, shared: [])
    sheet.styles[CellAddress("B1")!] = 1
    sheet.cells[CellAddress("A1")!] = "0"
    let result = try XLSXCodec.updateSheet(source, sheet: sheet, usesFolioStyles: true)
    let xml = try XLSXCodec.document(result)
    let b = try XCTUnwrap(
      try xml.nodes(forXPath: "//*[local-name()='c' and @r='B1']").first as? XMLElement)
    XCTAssertEqual(XLSXCodec.attribute(b, "cm"), "4")
    XCTAssertEqual(XLSXCodec.attribute(b, "s"), "1")
    XCTAssertEqual(XLSXCodec.attribute(b, "t"), "e")
    XCTAssertEqual(XLSXCodec.first(b, "v")?.stringValue, "#DIV/0!")
    let c = try XCTUnwrap(
      try xml.nodes(forXPath: "//*[local-name()='c' and @r='C1']").first as? XMLElement)
    XCTAssertEqual(XLSXCodec.first(c, "v")?.stringValue, "42")
  }

  func testStyleOnlyWithoutValueChangePreservesCache() throws {
    var sheet = try XLSXCodec.readSheet(source, shared: [])
    sheet.styles[CellAddress("B1")!] = 1
    let bytes = try XLSXCodec.updateSheet(source, sheet: sheet, usesFolioStyles: true)
    let xml = try XLSXCodec.document(bytes)
    let b = try XCTUnwrap(
      try xml.nodes(forXPath: "//*[local-name()='c' and @r='B1']").first as? XMLElement)
    XCTAssertEqual(XLSXCodec.first(b, "v")?.stringValue, "1")
    XCTAssertEqual(XLSXCodec.attribute(b, "cm"), "4")
  }

  func testEditingCellWithMetadataAndIncompleteFormulaAreRejected() throws {
    var sheet = try XLSXCodec.readSheet(source, shared: [])
    sheet.cells[CellAddress("B1")!] = "3"
    XCTAssertThrowsError(try XLSXCodec.updateSheet(source, sheet: sheet, usesFolioStyles: true))
    sheet = try XLSXCodec.readSheet(source, shared: [])
    sheet.cells[CellAddress("A1")!] = "="
    XCTAssertThrowsError(try XLSXCodec.updateSheet(source, sheet: sheet, usesFolioStyles: true))
  }

  func testAnEmptyFormulaWrittenByOlderFolioCanBeOpenedAndRepaired() throws {
    let address = CellAddress("D1")!
    var original = Workbook()
    original.sheets[0].cells[address] = "=A1"
    original.sheets[0].cells[CellAddress("A1")!] = "42"
    let path = "xl/worksheets/sheet1.xml"
    var parts = try XLSXCodec.readArchive(XLSXCodec.encode(original))
    let source = try XCTUnwrap(String(data: XCTUnwrap(parts[path]), encoding: .utf8))
    let legacy = source.replacingOccurrences(of: "<f>A1</f>", with: "<f/>")
    XCTAssertNotEqual(legacy, source)
    parts[path] = Data(legacy.utf8)
    var reopened = try XLSXCodec.decode(XLSXCodec.writeArchive(parts))
    XCTAssertEqual(reopened.sheets[0].cells[address], "=")
    reopened.sheets[0].cells[address] = "=A1*2"
    let fixed = try XLSXCodec.decode(XLSXCodec.encode(reopened))
    XCTAssertEqual(SheetCalculator.calculate(fixed.sheets[0].cells)[address], .number(84))
    parts[path] = Data(legacy.replacingOccurrences(of: "<f/>", with: "<f t=\"shared\"/>").utf8)
    XCTAssertThrowsError(try XLSXCodec.decode(XLSXCodec.writeArchive(parts)))
  }

  func testStructuralChangesRejectHiddenRow() throws {
    var book = try XLSXCodec.decode(XLSXCodec.encode(Workbook()))
    let source = try XCTUnwrap(book.parts["xl/worksheets/sheet1.xml"])
    let xml = try XLSXCodec.document(source)
    let root = try XCTUnwrap(xml.rootElement())
    let data = try XCTUnwrap(XLSXCodec.first(root, "sheetData"))
    let row = XMLElement(name: "row")
    XLSXCodec.setAttribute(row, "r", "1")
    XLSXCodec.setAttribute(row, "hidden", "1")
    data.addChild(row)
    book.parts["xl/worksheets/sheet1.xml"] = xml.xmlData(options: [.nodePreserveAll])
    book.sheetStructureEditable = nil
    XCTAssertFalse(book.hasEditableSheetStructure)
  }

  func testEquivalentKoreanTextEditsPreserveTheEnteredUTF8InCellsAndCaches() throws {
    let a = CellAddress("A1")!
    let b = CellAddress("B1")!
    let first = "가"
    let second = first.decomposedStringWithCanonicalMapping
    XCTAssertFalse(first.utf8.elementsEqual(second.utf8))
    let original = Workbook(sheets: [Worksheet(name: "Sheet1", cells: [a: first, b: "=A1"])])
    var decoded = try XLSXCodec.decode(XLSXCodec.encode(original))
    decoded.sheets[0].cells[a] = second
    let saved = try XLSXCodec.encode(decoded)
    let reopened = try XLSXCodec.decode(saved)
    XCTAssertTrue(try XCTUnwrap(reopened.sheets[0].cells[a]).utf8.elementsEqual(second.utf8))
    let xml = try XLSXCodec.document(XCTUnwrap(reopened.parts["xl/worksheets/sheet1.xml"]))
    let cache = try XCTUnwrap(
      try xml.nodes(forXPath: "//*[local-name()='c' and @r='B1']/*[local-name()='v']").first?
        .stringValue)
    XCTAssertTrue(cache.utf8.elementsEqual(second.utf8))
    let foreignSheet = try XLSXCodec.updateSheet(
      XCTUnwrap(decoded.parts["xl/worksheets/sheet1.xml"]), sheet: decoded.sheets[0],
      usesFolioStyles: false)
    let reread = try XLSXCodec.readSheet(foreignSheet, shared: [])
    XCTAssertTrue(try XCTUnwrap(reread.cells[a]).utf8.elementsEqual(second.utf8))
  }

  func testNewStyledCellsAndHeightsAreInsertedInOrderAroundExistingData() throws {
    let initial = Data(
      """
      <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="3" ht="34" customHeight="1"><c r="C3" s="1"><v>5</v></c><c r="E3"><v>4</v></c></row><row r="7"><c r="B7"><v>9</v></c></row></sheetData></worksheet>
      """.utf8)
    var sheet = try XLSXCodec.readSheet(initial, shared: [])
    for cell in ["F3", "D3", "A3", "AA3", "B6", "B2", "G19"] {
      sheet.styles[CellAddress(cell)!] = 3
    }
    sheet.cells[CellAddress("E3")!] = "=2*4"
    sheet.rowHeights[3] = 22
    sheet.rowHeights[21] = 38
    let bytes = try XLSXCodec.updateSheet(initial, sheet: sheet, usesFolioStyles: true)
    let root = try XCTUnwrap(try XLSXCodec.document(bytes).rootElement())
    let rows = XLSXCodec.children(try XCTUnwrap(XLSXCodec.first(root, "sheetData")), "row")
    XCTAssertEqual(
      rows.compactMap { XLSXCodec.attribute($0, "r") }, ["2", "3", "4", "6", "7", "19", "22"])
    let cells = XLSXCodec.children(rows[1], "c")
    XCTAssertEqual(
      cells.compactMap { XLSXCodec.attribute($0, "r") }, ["A3", "C3", "D3", "E3", "F3", "AA3"])
    XCTAssertEqual(XLSXCodec.first(cells[1], "v")?.stringValue, "5")
    let result = try XLSXCodec.readSheet(bytes, shared: [])
    XCTAssertEqual(result.rowHeights, sheet.rowHeights)
    XCTAssertEqual(result.cells, sheet.cells)
    XCTAssertEqual(result.styles, sheet.styles)
  }

  func testUnrelatedEditsRetainForeignFormulaCache() throws {
    let initial = Data(
      """
      <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="1"><c r="A1"><f>IFERROR(FOREIGN(),0)</f><v>19</v></c></row></sheetData></worksheet>
      """.utf8)
    var sheet = try XLSXCodec.readSheet(initial, shared: [])
    sheet.cells[CellAddress("C1")!] = "10"
    let bytes = try XLSXCodec.updateSheet(initial, sheet: sheet, usesFolioStyles: false)
    let xml = try XLSXCodec.document(bytes)
    let value = try xml.nodes(forXPath: "//*[local-name()='c' and @r='A1']/*[local-name()='v']")
      .first
    XCTAssertEqual(value?.stringValue, "19")
  }

  func testFormattingALongBlankColumnAndWideRowRoundTrips() throws {
    var book = Workbook()
    var format = SheetFormat()
    format.fill = 0xB2D5DC
    let index = book.styleIndex(for: format)
    for row in 0..<1500 {
      book.sheets[0].styles[CellAddress(row: row, column: 0)] = index
    }
    for column in 0..<800 {
      book.sheets[0].styles[CellAddress(row: 0, column: column)] = index
    }
    let result = try XLSXCodec.decode(XLSXCodec.encode(book))
    XCTAssertEqual(result.sheets[0].styles, book.sheets[0].styles)
    XCTAssertTrue(result.sheets[0].cells.isEmpty)
    XCTAssertEqual(result.format(for: index), format)
  }
}
