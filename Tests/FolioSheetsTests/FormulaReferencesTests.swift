import Foundation
import XCTest

@testable import FolioSheets

final class FormulaReferencesTests: XCTestCase {
  func testReferenceTranslationKeepsLocksRangesAndQuotedText() {
    let formula = "=SUM(A1:B2)+$C1+D$2+$E$3+LOG10(F1)+1E10+\"A1 \"\"B2\"\"\""
    XCTAssertEqual(
      FormulaReferences.translated(formula, rows: 2, columns: 1),
      "=SUM(B3:C4)+$C3+E$2+$E$3+LOG10(G3)+1E10+\"A1 \"\"B2\"\"\"")
    XCTAssertEqual(
      FormulaReferences.translated("=A1+$B1+C$1+$D$1", rows: -1, columns: -1),
      "=#REF!+#REF!+B$1+$D$1")
  }

  func testErrorsDoNotHideOtherReferences() {
    let formula = "=IF(A1,#DIV/0!,#REF!)+A3"
    XCTAssertEqual(
      FormulaReferences.tokens(in: formula).map(\.first), [CellAddress("A1")!, CellAddress("A3")!])
    XCTAssertEqual(
      FormulaReferences.translated(formula, rows: 1, columns: 0), "=IF(A2,#DIV/0!,#REF!)+A4")
    XCTAssertEqual(FormulaReferences.translated("=A2", rows: Int.max, columns: 0), "=#REF!")
  }

  func testUnsupportedQualifiedReferencesCannotBeMovedPartially() {
    for formula in ["=Sheet1!A1+B1", "='작업'!A1+B1", "=Table1[Amount]+A1"] {
      XCTAssertTrue(FormulaReferences.tokens(in: formula).isEmpty)
      XCTAssertNil(FormulaReferences.translated(formula, rows: 1, columns: 1))
    }
  }

  func testTokensUseUTF16RangesAndJoinRanges() throws {
    let formula = "=IF(\"한𐐀A1\"=\"x\", SUM($A1 : B$2), C3)"
    let tokens = FormulaReferences.tokens(in: formula)
    XCTAssertEqual(tokens.map(\.first), [CellAddress("A1")!, CellAddress("C3")!])
    XCTAssertEqual(tokens.map(\.last), [CellAddress("B2"), nil])
    XCTAssertEqual(
      tokens.map { (formula as NSString).substring(with: $0.range) }, ["$A1 : B$2", "C3"])
  }

  func testToggleCyclesLocksAndOnlyReplacesSelectedReference() throws {
    var formula = "=SUM(A1:B2)"
    for expected in ["=SUM($A$1:B2)", "=SUM(A$1:B2)", "=SUM($A1:B2)", "=SUM(A1:B2)"] {
      let change = try XCTUnwrap(FormulaReferences.toggleAbsolute(in: formula, at: 5))
      formula = (formula as NSString).replacingCharacters(in: change.range, with: change.text)
      XCTAssertEqual(formula, expected)
    }
    let second = try XCTUnwrap(FormulaReferences.toggleAbsolute(in: formula, at: 9))
    XCTAssertEqual(
      (formula as NSString).replacingCharacters(in: second.range, with: second.text),
      "=SUM(A1:$B$2)")
    XCTAssertNil(FormulaReferences.toggleAbsolute(in: "=\"A1\"", at: 3))
  }

  func testWholeAxisReferencesAreLockedAndTranslatedLikeCellRanges() throws {
    let formula = "=SUM(A:B,$B:$C,1:2,$3:$4)+10.1+2E3"
    XCTAssertEqual(
      FormulaReferences.translated(formula, rows: 3, columns: 2),
      "=SUM(C:D,$B:$C,4:5,$3:$4)+10.1+2E3")
    XCTAssertEqual(
      FormulaReferences.tokens(in: formula).map {
        (formula as NSString).substring(with: $0.range)
      }, ["A:B", "$B:$C", "1:2", "$3:$4"])
    XCTAssertEqual(FormulaReferences.toggleAbsolute(in: formula, at: 5)?.text, "$A")
    XCTAssertEqual(FormulaReferences.toggleAbsolute(in: "=SUM($1:3)", at: 6)?.text, "1")
    XCTAssertNil(FormulaReferences.translated("=SUM(A1:A)", rows: 2, columns: 0))
  }

  func testWholeAxesUseSparseCellsAndPreserveLimitsOnExplicitHugeRanges() {
    let text = [
      "A1": "10", "A1048576": "20", "B1": "first", "B2": "5",
      "D3": "=SUM(A:B)", "D4": "=SUM($1:2)", "D5": "=AVERAGE(A:A)",
      "D6": "=COUNTBLANK(A:A)", "D7": "=COUNTIF(B:B,\">1\")", "D8": "=SUMIF(A:A,10,B:B)",
      "D9": "=SUM(A1:XFD1048576)", "E1": "=SUM(E:E)", "F3": "=SUMIF(A:A,\"\",B:B)",
    ]
    let values = SheetCalculator.calculate(
      Dictionary(uniqueKeysWithValues: text.map { (CellAddress($0.key)!, $0.value) }))
    for (cell, expected) in ["D3": 35.0, "D5": 15, "D6": 1_048_574, "D7": 1, "D8": 0, "F3": 5] {
      XCTAssertEqual(values[CellAddress(cell)!], .number(expected), cell)
    }
    XCTAssertEqual(values[CellAddress("D4")!], .error("#CYCLE!"))
    XCTAssertEqual(values[CellAddress("D9")!], .error("#NUM!"))
    XCTAssertEqual(values[CellAddress("E1")!], .error("#CYCLE!"))
  }
}
