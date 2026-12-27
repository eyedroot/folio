import Foundation
import XCTest

@testable import FolioSheets

final class WorksheetStructureTests: XCTestCase {
  func testRenameAndReorderExistingAndNewSheetsPreservesCellsAndStyles() throws {
    var initial = Workbook(sheets: [Worksheet(name: "One"), Worksheet(name: "Two")])
    let a1 = CellAddress("A1")!
    initial.sheets[0].cells[a1] = "first"
    initial.sheets[1].cells[a1] = "second"
    initial.sheets[1].styles[a1] = 1
    var book = try XLSXCodec.decode(XLSXCodec.encode(initial))
    XCTAssertTrue(book.canEditSheetStructure)
    book.sheets[0].name = "새 이름"
    book.sheets[0].cells[CellAddress("B2")!] = "changed"
    book.sheets.append(Worksheet(name: "New", cells: [a1: "third"]))
    book.sheets.swapAt(0, 2)
    let reopened = try XLSXCodec.decode(XLSXCodec.encode(book))
    XCTAssertEqual(reopened.sheets.map(\.name), ["New", "Two", "새 이름"])
    XCTAssertEqual(reopened.sheets.map { $0.cells[a1] }, ["third", "second", "first"])
    XCTAssertEqual(reopened.sheets[1].styles[a1], 1)
    XCTAssertEqual(reopened.sheets[2].cells[CellAddress("B2")!], "changed")
    var again = reopened
    again.sheets.swapAt(0, 2)
    again.sheets[1].name = "Other"
    let final = try XLSXCodec.decode(XLSXCodec.encode(again))
    XCTAssertEqual(final.sheets.map(\.name), ["새 이름", "Other", "New"])
    XCTAssertEqual(final.sheets.map { $0.cells[a1] }, ["first", "second", "third"])
  }

  func testNewNamesFollowExcelRestrictions() {
    for invalid in [
      "", " ", "History", "HISTORY", "bad/name", "bad*name", "'bad", "bad'",
      String(repeating: "a", count: 32),
    ] {
      XCTAssertFalse(XLSXCodec.validNewSheetName(invalid), invalid)
    }
    for valid in ["예산", "Sheet 2", "Sheet_3", String(repeating: "a", count: 31)] {
      XCTAssertTrue(XLSXCodec.validNewSheetName(valid), valid)
    }
  }

  func testStructureChangeRefusesSheetReferencesButAllowsErrorAndTextLiterals() throws {
    let address = CellAddress("A1")!
    var book = try XLSXCodec.decode(XLSXCodec.encode(Workbook()))
    book.sheets[0].cells[address] = "=IF(FALSE,#REF!,\"!\")"
    XCTAssertTrue(book.canEditSheetStructure)
    for raw in ["=INDIRECT(\"Sheet1!A1\")", "=SUM(Table1[Cost])+A1", "=#REF!A1"] {
      book.sheets[0].cells[address] = raw
      XCTAssertFalse(book.canEditSheetStructure, raw)
    }
    book.sheets[0].cells[address] = "='Other sheet'!A1"
    XCTAssertFalse(book.canEditSheetStructure)
    book.sheets[0].name = "Renamed"
    XCTAssertThrowsError(try XLSXCodec.encode(book))
  }

  func testStructureChangeRefusesAdditionalWorkbookMetadata() throws {
    var book = try XLSXCodec.decode(XLSXCodec.encode(Workbook()))
    let bytes = try XCTUnwrap(book.parts["xl/workbook.xml"])
    let xml = try XLSXCodec.document(bytes)
    let root = try XCTUnwrap(xml.rootElement())
    root.addChild(XMLElement(name: "definedNames"))
    book.parts["xl/workbook.xml"] = xml.xmlData(options: [.nodePreserveAll])
    book.sheetStructureEditable = nil
    XCTAssertFalse(book.hasEditableSheetStructure)
    book.sheets[0].name = "Renamed"
    XCTAssertThrowsError(try XLSXCodec.encode(book))
  }
}
