import XCTest

@testable import FolioSheets

final class SheetCommonFunctionsTests: XCTestCase {
  func testConditionalAggregatesAndCriteria() {
    let inputs = [
      "A1": "사과", "A2": "배", "A3": "사과", "B1": "10", "B2": "20", "B3": "30",
      "C1": "=SUMIF(A1:A3,\"사과\",B1:B3)", "C2": "=COUNTIF(B1:B3,\">=20\")",
      "C3": "=AVERAGEIF(A1:A3,\"사과\",B1:B3)", "C4": "=COUNTBLANK(A1:A5)",
      "C5": "=AVERAGEIF(A1:A3,\"없음\",B1:B3)", "C6": "=SUMIF(A1:A3,\"사과\",B1:B2)",
    ]
    let values = SheetCalculator.calculate(
      Dictionary(uniqueKeysWithValues: inputs.map { (CellAddress($0.key)!, $0.value) }))
    XCTAssertEqual(values[CellAddress("C1")!], .number(40))
    XCTAssertEqual(values[CellAddress("C2")!], .number(2))
    XCTAssertEqual(values[CellAddress("C3")!], .number(20))
    XCTAssertEqual(values[CellAddress("C4")!], .number(2))
    XCTAssertEqual(values[CellAddress("C5")!], .error("#DIV/0!"))
    XCTAssertEqual(values[CellAddress("C6")!], .number(40))
  }

  func testCriteriaTypesWildcardsAndRanges() {
    let inputs = [
      "A1": "1", "A2": "2", "A3": "사과", "A4": "0", "A5": "'2", "A6": "TRUE",
      "A8": "=\"\"", "B1": "apple", "B2": "Apple Pie", "B3": "사과파이", "B4": "foo?",
      "B5": "foo*", "B6": "foo~", "B7": "'", "B8": "=\"\"", "C1": "10", "C2": "20",
      "C3": "30", "C4": "40", "C5": "50", "C6": "60",
      "D1": "=COUNTIF(A1:A8,\">0\")", "D2": "=COUNTIF(A1:A8,\"<=0\")",
      "D3": "=COUNTIF(A1:A8,2)", "D4": "=COUNTIF(A1,1)", "D5": "=COUNTBLANK(A7)",
      "D6": "=COUNTIF(B1:B8,\"app*\")", "D7": "=COUNTIF(B1:B8,\"사과??\")",
      "D8": "=COUNTIF(B1:B8,\"foo~?\")", "D9": "=COUNTIF(B1:B8,\"foo~*\")",
      "D10": "=COUNTIF(B1:B8,\"foo~~\")", "D11": "=SUMIF(B1:B6,\"app*\",C1)",
      "D12": "=AVERAGEIF(B1:B6,\"app*\",C1:C2)",
      "D13": "=COUNTIF(B1:B6,\"<>app*\")", "D14": "=COUNTIF(A1:A8,\"\")",
      "D15": "=COUNTIF(A1:A8,\"<>\")", "D16": "=COUNTIF(B1:B8,\"foo~x\")",
      "D17": "=COUNTIF(A1:A8,\">\"&A1)", "D18": "=COUNTIF(A1:A8,\"=2\")",
      "D19": "=COUNTIF(A1:A8,\">=2\")", "D20": "=AVERAGEIF(A1:A8,\">0\",C1)",
      "D21": "=COUNTIF(D21,1)", "D22": "=SUMIF(A1:A8,\">0\",XFD1048576)",
      "D23": "=COUNTIF(A1:A8,\"<>사과\")",
    ]
    let expected: [String: SheetValue] = [
      "D1": .number(2), "D2": .number(1), "D3": .number(2), "D4": .number(1),
      "D5": .number(1), "D6": .number(2), "D7": .number(1), "D8": .number(1),
      "D9": .number(1), "D10": .number(1), "D11": .number(30), "D12": .number(15),
      "D13": .number(4), "D14": .number(2), "D15": .number(6), "D16": .number(0),
      "D17": .number(1), "D18": .number(2), "D19": .number(1), "D20": .number(15),
      "D21": .error("#CYCLE!"), "D22": .error("#REF!"), "D23": .number(2),
    ]
    let values = SheetCalculator.calculate(
      Dictionary(uniqueKeysWithValues: inputs.map { (CellAddress($0.key)!, $0.value) }))
    for (address, result) in expected {
      XCTAssertEqual(values[CellAddress(address)!], result, "\(address): \(inputs[address]!)")
    }
  }

  func testWildcardMatchingHasABoundedEvaluationCost() {
    var inputs: [CellAddress: String] = [:]
    for row in 0..<160 {
      inputs[CellAddress(row: row, column: 0)] = String(repeating: "a", count: 2000)
    }
    let formula = CellAddress("B1")!
    inputs[formula] = "=COUNTIF(A1:A160,\"*z\")"
    XCTAssertEqual(SheetCalculator.calculate(inputs)[formula], .error("#NUM!"))
  }

  func testLogicRoundingProductAndCycles() {
    let inputs = [
      "A1": "=IFERROR(1/0,42)", "A2": "=IFERROR(7,1/0)", "A3": "=IFERROR(A3,7)",
      "A4": "=ROUNDUP(-1.21,1)", "A5": "=ROUNDDOWN(-1.29,1)", "A6": "=INT(-1.2)", "A7": "=ABS(-3)",
      "A8": "=AND(TRUE,NOT(FALSE))", "A9": "=OR(FALSE,TRUE)", "A10": "=PRODUCT(2,3,4)",
    ]
    let values = SheetCalculator.calculate(
      Dictionary(uniqueKeysWithValues: inputs.map { (CellAddress($0.key)!, $0.value) }))
    XCTAssertEqual(values[CellAddress("A1")!], .number(42))
    XCTAssertEqual(values[CellAddress("A2")!], .number(7))
    XCTAssertEqual(values[CellAddress("A3")!], .error("#CYCLE!"))
    XCTAssertEqual(values[CellAddress("A4")!], .number(-1.3))
    XCTAssertEqual(values[CellAddress("A5")!], .number(-1.2))
    XCTAssertEqual(values[CellAddress("A6")!], .number(-2))
    XCTAssertEqual(values[CellAddress("A7")!], .number(3))
    XCTAssertEqual(values[CellAddress("A8")!], .boolean(true))
    XCTAssertEqual(values[CellAddress("A9")!], .boolean(true))
    XCTAssertEqual(values[CellAddress("A10")!], .number(24))
  }
}
