import Foundation
import XCTest
import ZIPFoundation

@testable import FolioSheets

final class XLSXCodecTests: XCTestCase {
  private func archive(_ entries: [String: String]) throws -> Data {
    let zip = try Archive(accessMode: .create)
    for (path, value) in entries.sorted(by: { $0.key < $1.key }) {
      let bytes = Data(value.utf8)
      try zip.addEntry(with: path, type: .file, uncompressedSize: Int64(bytes.count)) {
        position, size in
        bytes.subdata(in: Int(position)..<(Int(position) + size))
      }
    }
    return try XCTUnwrap(zip.data)
  }

  private func file(_ name: String, in bytes: Data) throws -> String {
    let zip = try Archive(data: bytes, accessMode: .read)
    let entry = try XCTUnwrap(zip[name])
    var result = Data()
    _ = try zip.extract(entry) { result.append($0) }
    return try XCTUnwrap(String(data: result, encoding: .utf8))
  }

  func testNewWorkbookRoundTripKeepsValuesAndFormulasAcrossSheets() throws {
    var book = Workbook()
    book.sheets[0].cells[CellAddress("A1")!] = "카테고리"
    book.sheets[0].cells[CellAddress("B1")!] = "12"
    book.sheets[0].cells[CellAddress("C1")!] = "=SUM(B1,3)"
    book.sheets[0].cells[CellAddress("D1")!] = "'001"
    book.sheets.append(Worksheet(name: "두 번째"))
    book.sheets[1].cells[CellAddress("A1")!] = "메모 & <값>"
    let encoded = try XLSXCodec.encode(book)
    let decoded = try XLSXCodec.decode(encoded)
    XCTAssertEqual(decoded.sheets.map(\.name), ["Sheet1", "두 번째"])
    XCTAssertEqual(decoded.sheets[0].cells[CellAddress("A1")!], "카테고리")
    XCTAssertEqual(decoded.sheets[0].cells[CellAddress("B1")!], "12")
    XCTAssertEqual(decoded.sheets[0].cells[CellAddress("C1")!], "=SUM(B1,3)")
    XCTAssertEqual(decoded.sheets[0].cells[CellAddress("D1")!], "'001")
    XCTAssertEqual(decoded.sheets[1].cells[CellAddress("A1")!], "메모 & <값>")
    XCTAssertTrue(try file("xl/worksheets/sheet1.xml", in: encoded).contains("<f>SUM(B1,3)</f>"))
  }

  func testEditingCellPreservesUnrelatedCellsAndPackageParts() throws {
    var book = try XLSXCodec.decode(
      archive([
        "[Content_Types].xml":
          "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"/>",
        "xl/workbook.xml":
          "<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets><sheet name=\"Book\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>",
        "xl/_rels/workbook.xml.rels":
          "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>",
        "xl/sharedStrings.xml":
          "<sst xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><si><t>기존 문자열</t></si></sst>",
        "xl/worksheets/sheet1.xml":
          "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData><row r=\"1\"><c r=\"A1\" t=\"s\"><v>0</v></c><c r=\"B1\" s=\"2\"><f>1+2</f><v>3</v></c></row></sheetData><mergeCells count=\"1\"><mergeCell ref=\"C3:D3\"/></mergeCells></worksheet>",
        "xl/custom.xml": "<custom>보존</custom>",
      ]))
    XCTAssertEqual(book.sheets[0].cells[CellAddress("A1")!], "기존 문자열")
    book.sheets[0].cells[CellAddress("A1")!] = "수정"
    let encoded = try XLSXCodec.encode(book)
    let sheet = try file("xl/worksheets/sheet1.xml", in: encoded)
    XCTAssertTrue(sheet.contains("<c r=\"B1\" s=\"2\"><f>1+2</f><v>3</v></c>"))
    XCTAssertTrue(sheet.contains("<mergeCell ref=\"C3:D3\"/>"))
    XCTAssertEqual(try file("xl/custom.xml", in: encoded), "<custom>보존</custom>")
    let reopened = try XLSXCodec.decode(encoded)
    XCTAssertEqual(reopened.sheets[0].cells[CellAddress("A1")!], "수정")
    XCTAssertEqual(reopened.sheets[0].cells[CellAddress("B1")!], "=1+2")
  }

  func testEditingDependenciesUpdatesTheCachedFormulaResult() throws {
    var book = Workbook()
    book.sheets[0].cells[CellAddress("A1")!] = "1"
    book.sheets[0].cells[CellAddress("A2")!] = "2"
    book.sheets[0].cells[CellAddress("B3")!] = "=SUM(A1:A2)"
    var reopened = try XLSXCodec.decode(XLSXCodec.encode(book))
    reopened.sheets[0].cells[CellAddress("A1")!] = "4"
    let encoded = try XLSXCodec.encode(reopened)
    let xml = try XMLDocument(xmlString: file("xl/worksheets/sheet1.xml", in: encoded))
    let cell = try XCTUnwrap(try xml.nodes(forXPath: "//*[local-name()='c' and @r='B3']").first)
    let formula = try XCTUnwrap(try cell.nodes(forXPath: "./*[local-name()='f']").first)
    let value = try XCTUnwrap(try cell.nodes(forXPath: "./*[local-name()='v']").first)
    XCTAssertEqual(formula.stringValue, "SUM(A1:A2)")
    XCTAssertEqual(Double(try XCTUnwrap(value.stringValue)), 6)
  }

  func testPercentValuesAreNumericAndEscapedTextStaysText() throws {
    var book = Workbook()
    let a = CellAddress("A1")!
    let b = CellAddress("B1")!
    let c = CellAddress("C1")!
    let d = CellAddress("D1")!
    book.sheets[0].cells[a] = "50%"
    book.sheets[0].cells[b] = "'50%"
    book.sheets[0].cells[c] = "25%"
    book.sheets[0].styles[c] = 1
    book.sheets[0].cells[d] = "20%"
    book.sheets[0].styles[d] = 4
    let encoded = try XLSXCodec.encode(book)
    let reopened = try XLSXCodec.decode(encoded)
    XCTAssertEqual(Double(try XCTUnwrap(reopened.sheets[0].cells[a])), 0.5)
    XCTAssertEqual(reopened.sheets[0].styles[a], 8)
    XCTAssertEqual(reopened.sheets[0].cells[b], "'50%")
    XCTAssertEqual(Double(try XCTUnwrap(reopened.sheets[0].cells[c])), 0.25)
    XCTAssertEqual(reopened.sheets[0].styles[c], 9)
    XCTAssertEqual(Double(try XCTUnwrap(reopened.sheets[0].cells[d])), 0.2)
    XCTAssertEqual(reopened.sheets[0].styles[d], 4)
    let xml = try XMLDocument(xmlString: file("xl/worksheets/sheet1.xml", in: encoded))
    let text = try XCTUnwrap(try xml.nodes(forXPath: "//*[local-name()='c' and @r='B1']").first)
    XCTAssertEqual((text as? XMLElement)?.attribute(forName: "t")?.stringValue, "inlineStr")
  }

  func testExistingTextPercentRemainsEscapedAndDimensionExpandsWhenAddingCell() throws {
    let input = try archive([
      "[Content_Types].xml":
        "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"/>",
      "xl/workbook.xml":
        "<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets><sheet name=\"Book\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>",
      "xl/_rels/workbook.xml.rels":
        "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>",
      "xl/worksheets/sheet1.xml":
        "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><dimension ref=\"A1:B1\"/><sheetData><row r=\"1\"><c r=\"A1\" t=\"inlineStr\"><is><t>50%</t></is></c><c r=\"B1\"><v>12</v></c></row></sheetData></worksheet>",
    ])
    var book = try XLSXCodec.decode(input)
    XCTAssertEqual(book.sheets[0].cells[CellAddress("A1")!], "'50%")
    book.sheets[0].cells[CellAddress("D8")!] = "자료"
    let encoded = try XLSXCodec.encode(book)
    let xml = try XMLDocument(xmlString: file("xl/worksheets/sheet1.xml", in: encoded))
    let dimension = try XCTUnwrap(
      try xml.nodes(forXPath: "//*[local-name()='dimension']").first as? XMLElement)
    XCTAssertEqual(dimension.attribute(forName: "ref")?.stringValue, "A1:D8")
    let reopened = try XLSXCodec.decode(encoded)
    XCTAssertEqual(reopened.sheets[0].cells[CellAddress("A1")!], "'50%")
    XCTAssertEqual(reopened.sheets[0].cells[CellAddress("D8")!], "자료")
  }

  func testAppendSheetToReopenedFolioWorkbookPreservesOtherSheets() throws {
    var book = Workbook()
    book.sheets[0].cells[CellAddress("A1")!] = "보존"
    var reopened = try XLSXCodec.decode(XLSXCodec.encode(book))
    reopened.sheets.append(Worksheet(name: "자료"))
    reopened.sheets[1].cells[CellAddress("B2")!] = "42"
    let encoded = try XLSXCodec.encode(reopened)
    let again = try XLSXCodec.decode(encoded)
    XCTAssertEqual(again.sheets.map(\.name), ["Sheet1", "자료"])
    XCTAssertEqual(again.sheets[0].cells[CellAddress("A1")!], "보존")
    XCTAssertEqual(again.sheets[1].cells[CellAddress("B2")!], "42")
  }

  func testRejectsArchiveTraversalMacrosAndMalformedXML() throws {
    XCTAssertThrowsError(try XLSXCodec.decode(archive(["../outside": "x"])))
    XCTAssertThrowsError(try XLSXCodec.decode(archive(["xl/vbaProject.bin": "x"])))
    XCTAssertThrowsError(
      try XLSXCodec.decode(
        archive([
          "xl/workbook.xml":
            "<!DOCTYPE workbook [<!ENTITY x SYSTEM \"file:///etc/passwd\">]><workbook>&x;</workbook>"
        ])))
  }
}
