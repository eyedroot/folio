import XCTest

@testable import FolioCore

final class DelimitedTextTests: XCTestCase {
  func testQuotedFieldsAndLineEndings() throws {
    let table = try DelimitedText(
      "name,notes,empty\r\n\"Kim, A\",\"one\r\ntwo \"\"quoted\"\"\",\r\n", separator: ",")
    XCTAssertEqual(
      table.rows, [["name", "notes", "empty"], ["Kim, A", "one\r\ntwo \"quoted\"", ""]])
    XCTAssertEqual(table.columnCount, 3)
  }

  func testTabsRaggedRowsAndLiteralFormulas() throws {
    let table = try DelimitedText("=1+1\t\tlast\nsecond\t", separator: "\t")
    XCTAssertEqual(table.rows, [["=1+1", "", "last"], ["second", ""]])
    XCTAssertEqual(table.columnCount, 3)
  }

  func testEmptyInputAndBlankLines() throws {
    XCTAssertEqual(try DelimitedText("", separator: ",").rows, [[""]])
    XCTAssertEqual(try DelimitedText("\n\n", separator: ",").rows, [[""], [""]])
  }

  func testMalformedQuotesAreRejected() {
    for text in ["\"open", "a\"b", "\"a\"b"] {
      XCTAssertThrowsError(try DelimitedText(text, separator: ","))
    }
  }

  func testLimitsIncludeEmptyCells() throws {
    XCTAssertEqual(
      try DelimitedText(String(repeating: ",", count: 255), separator: ",").columnCount, 256)
    XCTAssertThrowsError(try DelimitedText(String(repeating: ",", count: 256), separator: ","))
    XCTAssertEqual(
      try DelimitedText(String(repeating: "\n", count: 200_000), separator: ",").rows.count, 200_000
    )
    XCTAssertThrowsError(try DelimitedText(String(repeating: "\n", count: 200_001), separator: ","))
  }
}
