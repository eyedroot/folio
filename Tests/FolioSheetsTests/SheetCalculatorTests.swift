import XCTest

@testable import FolioSheets

final class SheetCalculatorTests: XCTestCase {
  private func result(_ cells: [String: String], _ address: String) -> SheetValue? {
    let inputs = Dictionary(uniqueKeysWithValues: cells.map { (CellAddress($0.key)!, $0.value) })
    return SheetCalculator.calculate(inputs)[CellAddress(address)!]
  }

  func testLiteralsAndReferences() {
    let cells = [
      "A1": "123.5", "A2": "25%", "A3": "'001", "A4": "한국어", "A5": "TRUE",
      "B1": "=$A$1+A2", "B2": "=A3", "B3": "=A4", "B4": "=A5",
    ]
    XCTAssertEqual(result(cells, "B1"), .number(123.75))
    XCTAssertEqual(result(cells, "B2"), .text("001"))
    XCTAssertEqual(result(cells, "B3"), .text("한국어"))
    XCTAssertEqual(result(cells, "B4"), .boolean(true))
  }

  func testArithmeticPrecedenceAndComparisons() {
    let cells = [
      "A1": "=2+3*4", "A2": "=(2+3)*4", "A3": "=2^3^2", "A4": "=-3+8/2",
      "A5": "=10%*200", "A6": "=3>=2", "A7": "=3<>3", "A8": "=\"한\"&\"글\"",
    ]
    XCTAssertEqual(result(cells, "A1"), .number(14))
    XCTAssertEqual(result(cells, "A2"), .number(20))
    XCTAssertEqual(result(cells, "A3"), .number(64))
    XCTAssertEqual(result(cells, "A4"), .number(1))
    XCTAssertEqual(result(cells, "A5"), .number(20))
    XCTAssertEqual(result(cells, "A6"), .boolean(true))
    XCTAssertEqual(result(cells, "A7"), .boolean(false))
    XCTAssertEqual(result(cells, "A8"), .text("한글"))
  }

  func testAggregatesRangesAndRound() {
    let cells = [
      "A1": "1", "A2": "2", "A3": "문자", "A4": "3", "B1": "=SUM(A1:A4,4)",
      "B2": "=AVERAGE(A1:A4)", "B3": "=MIN(A1:A4)", "B4": "=MAX(A1:A4)",
      "B5": "=COUNT(A1:A4)", "B6": "=COUNTA(A1:A4)", "B7": "=ROUND(123.456,2)",
      "B8": "=SUM(B1, B2)", "B9": "=ROUND(125,-1)",
    ]
    XCTAssertEqual(result(cells, "B1"), .number(10))
    XCTAssertEqual(result(cells, "B2"), .number(2))
    XCTAssertEqual(result(cells, "B3"), .number(1))
    XCTAssertEqual(result(cells, "B4"), .number(3))
    XCTAssertEqual(result(cells, "B5"), .number(3))
    XCTAssertEqual(result(cells, "B6"), .number(4))
    XCTAssertEqual(result(cells, "B7"), .number(123.46))
    XCTAssertEqual(result(cells, "B8"), .number(12))
    XCTAssertEqual(result(cells, "B9"), .number(130))
  }

  func testIfIsLazyAndMissingCellsAreZeroInArithmetic() {
    let cells = [
      "A1": "=IF(1=1,42,1/0)", "A2": "=IF(FALSE,UNKNOWN(),7)",
      "A3": "=Z99+1", "A4": "=IF(0,1,2)", "A5": "=IF(TRUE,\"yes\",\"no\")",
    ]
    XCTAssertEqual(result(cells, "A1"), .number(42))
    XCTAssertEqual(result(cells, "A2"), .number(7))
    XCTAssertEqual(result(cells, "A3"), .number(1))
    XCTAssertEqual(result(cells, "A4"), .number(2))
    XCTAssertEqual(result(cells, "A5"), .text("yes"))
  }

  func testErrorsCyclesAndDependents() {
    let cells = [
      "A1": "=1/0", "A2": "=A1+1", "A3": "=UNKNOWN(1)",
      "A4": "=1+", "A5": "=A6", "A6": "=A5", "A7": "=A5*2", "A8": "=1+\"abc\"", "A9": "=XFE1",
      "A10": "=SUM(A1:XFE1)",
      "A11": "=IF(FALSE, #REF!, 3)", "A12": "=COUNT(1/0)", "A13": "=SUM(\"text\")",
    ]
    XCTAssertEqual(result(cells, "A1"), .error("#DIV/0!"))
    XCTAssertEqual(result(cells, "A2"), .error("#DIV/0!"))
    XCTAssertEqual(result(cells, "A3"), .error("#NAME?"))
    XCTAssertEqual(result(cells, "A4"), .error("#VALUE!"))
    XCTAssertEqual(result(cells, "A5"), .error("#CYCLE!"))
    XCTAssertEqual(result(cells, "A6"), .error("#CYCLE!"))
    XCTAssertEqual(result(cells, "A7"), .error("#CYCLE!"))
    XCTAssertEqual(result(cells, "A8"), .error("#VALUE!"))
    XCTAssertEqual(result(cells, "A9"), .error("#REF!"))
    XCTAssertEqual(result(cells, "A10"), .error("#REF!"))
    XCTAssertEqual(result(cells, "A11"), .number(3))
    XCTAssertEqual(result(cells, "A12"), .error("#DIV/0!"))
    XCTAssertEqual(result(cells, "A13"), .error("#VALUE!"))
  }

  func testOversizedAndDeepFormulasFailWithoutHanging() {
    let cells = [
      "A1": "=" + String(repeating: "(", count: 1000) + "1" + String(repeating: ")", count: 1000),
      "A2": "=" + String(repeating: "1+", count: 5000) + "1", "A3": "=SUM(A1:XFD1048576)",
    ]
    guard case .error = result(cells, "A1"), case .error = result(cells, "A2"),
      case .error = result(cells, "A3")
    else { return XCTFail("Oversized formulas must fail") }
  }

  func testCircularReferencesAreNotIgnoredInCountRanges() {
    let cells = ["A1": "=COUNT(A1:A1)", "A2": "=COUNTA(A2:A2)"]
    XCTAssertEqual(result(cells, "A1"), .error("#CYCLE!"))
    XCTAssertEqual(result(cells, "A2"), .error("#CYCLE!"))
  }

  func testCalculationBudgetDoesNotPoisonOtherCells() {
    let cells = [
      "A1": "=SUM(A2:A100001)+SUM(A2:A100001)+SUM(A2:A100001)",
      "A2": "2", "B1": "=SUM(A2:A100001)",
    ]
    let values = SheetCalculator.calculate(
      Dictionary(
        uniqueKeysWithValues: cells.map {
          (CellAddress($0.key)!, $0.value)
        }))
    XCTAssertEqual(values[CellAddress("A1")!], .error("#NUM!"))
    XCTAssertEqual(values[CellAddress("B1")!], .number(2))
  }

  func testConcatenationHasBoundedOutput() {
    let cells = ["A1": String(repeating: "가", count: 400_000), "A2": "=A1&A1"]
    XCTAssertEqual(result(cells, "A2"), .error("#VALUE!"))
  }

  func testAggregatesIgnoreTextReferencesButAcceptDirectTextArguments() {
    let cells = [
      "A1": "'5", "B1": "=SUM(A1)", "B2": "=SUM(\"5\")",
      "B3": "=COUNT(A1)", "B4": "=COUNT(\"5\")", "B5": "=SUM(A1:A1)",
    ]
    XCTAssertEqual(result(cells, "B1"), .number(0))
    XCTAssertEqual(result(cells, "B2"), .number(5))
    XCTAssertEqual(result(cells, "B3"), .number(0))
    XCTAssertEqual(result(cells, "B4"), .number(1))
    XCTAssertEqual(result(cells, "B5"), .number(0))
  }

  func testMixedTypesCompareUsingSpreadsheetOrder() {
    let cells = [
      "A1": "=\"3\"=3", "A2": "=3<\"3\"", "A3": "=TRUE>1",
      "A4": "=\"x\"<TRUE", "A5": "=Z99=\"\"",
    ]
    XCTAssertEqual(result(cells, "A1"), .boolean(false))
    XCTAssertEqual(result(cells, "A2"), .boolean(true))
    XCTAssertEqual(result(cells, "A3"), .boolean(true))
    XCTAssertEqual(result(cells, "A4"), .boolean(true))
    XCTAssertEqual(result(cells, "A5"), .boolean(true))
  }

}
