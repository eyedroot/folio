import Foundation
import XCTest

@testable import FolioSheets

final class XLSXChartsTests: XCTestCase {
  func testDataUsesHeadersCategoriesAndOnlyNumericValues() throws {
    let chart = SheetChart(
      kind: .column, first: CellAddress("A1")!, last: CellAddress("C3")!, hasHeader: true,
      hasCategories: true)
    let values: [CellAddress: SheetValue] = [
      CellAddress("B1")!: .text("수입"), CellAddress("C1")!: .text("지출"),
      CellAddress("A2")!: .text("1월"), CellAddress("A3")!: .text("2월"),
      CellAddress("B2")!: .number(10), CellAddress("B3")!: .number(20),
      CellAddress("C2")!: .number(3), CellAddress("C3")!: .error("#DIV/0!"),
    ]
    let result = try XCTUnwrap(chart.data(values: values))
    XCTAssertEqual(result.categories, ["1월", "2월"])
    XCTAssertEqual(result.series.map(\.name), ["수입", "지출"])
    XCTAssertEqual(result.series.map(\.values), [[10, 20], [3, nil]])
    var pie = chart
    pie.kind = .pie
    XCTAssertEqual(pie.data(values: values)?.series.count, 1)
    pie.hasCategories = false
    pie.hasHeader = false
    let plain = try XCTUnwrap(pie.data(values: values))
    XCTAssertEqual(plain.categories, ["1", "2", "3"])
    XCTAssertEqual(plain.series[0].name, nil)
  }

  func testChartPartsRoundTripAllKindsAndEscapedReferences() throws {
    let values: [CellAddress: SheetValue] = [
      CellAddress("A2")!: .text("A & B"), CellAddress("A3")!: .text("한글"),
      CellAddress("B1")!: .text("총액"), CellAddress("B2")!: .number(10),
      CellAddress("B3")!: .number(-20.5), CellAddress("C1")!: .text("비율"),
      CellAddress("C2")!: .number(2),
    ]
    let sheet = Worksheet(name: "John's & 예산")
    for kind in SheetChart.Kind.allCases {
      for header in [false, true] {
        for categories in [false, true] {
          let chart = SheetChart(
            kind: kind, first: CellAddress("A1")!, last: CellAddress("C3")!,
            hasHeader: header, hasCategories: categories)
          let bytes = try XLSXCodec.chartXML(
            chart, title: "매출 & <비용>", sheet: sheet, values: values)
          let decoded = try XLSXCodec.readChart(bytes, sheetName: sheet.name)
          XCTAssertEqual(decoded.chart, chart)
          XCTAssertEqual(decoded.title, "매출 & <비용>")
          let xml = try XLSXCodec.document(bytes)
          let formulas = try xml.nodes(forXPath: "//*[local-name()='f']").compactMap(\.stringValue)
          XCTAssertFalse(formulas.isEmpty)
          XCTAssertTrue(formulas.allSatisfy { $0.hasPrefix("'John''s & 예산'!$") })
          XCTAssertThrowsError(try XLSXCodec.readChart(bytes, sheetName: "wrong"))
        }
      }
    }
  }

  func testUnsupportedOrModifiedChartCannotBeRewritten() throws {
    let chart = SheetChart(
      kind: .line, first: CellAddress("A1")!, last: CellAddress("A3")!, hasHeader: false,
      hasCategories: false)
    let bytes = try XLSXCodec.chartXML(
      chart, title: "", sheet: Worksheet(name: "Sheet1"), values: [:])
    let xml = try XCTUnwrap(String(data: bytes, encoding: .utf8))
    for altered in [
      xml.replacingOccurrences(of: "<c:plotArea>", with: "<c:plotArea><c:spPr/>"),
      xml.replacingOccurrences(
        of: "<c:grouping val=\"standard\"/>", with: "<c:grouping val=\"stacked\"/>"),
      xml.replacingOccurrences(of: "$A$1:$A$3", with: "$B$1:$B$3"),
      xml.replacingOccurrences(of: "<c:ptCount val=\"3\"/>", with: "<c:ptCount val=\"99999999\"/>"),
    ] {
      XCTAssertThrowsError(try XLSXCodec.readChart(Data(altered.utf8), sheetName: "Sheet1"))
    }
  }

  func testChartRejectsInvalidRangesAndInvalidXMLCharacters() {
    let invalid = SheetChart(
      kind: .pie, first: CellAddress("A1")!, last: CellAddress("A1")!, hasHeader: true,
      hasCategories: true)
    XCTAssertNil(invalid.data(values: [:]))
    XCTAssertThrowsError(
      try XLSXCodec.chartXML(invalid, title: "", sheet: Worksheet(name: "Sheet1"), values: [:]))
    let valid = SheetChart(
      kind: .pie, first: CellAddress("A1")!, last: CellAddress("A1")!, hasHeader: false,
      hasCategories: false)
    XCTAssertThrowsError(
      try XLSXCodec.chartXML(
        valid, title: "bad\u{1}", sheet: Worksheet(name: "Sheet1"), values: [:]))
  }

  func testSeriesHaveVisibleColorsAndALegendWithoutAnOfficeTheme() throws {
    let sheet = Worksheet(name: "Data")
    let values: [CellAddress: SheetValue] = [
      CellAddress("A2")!: .text("North"), CellAddress("A3")!: .text("South"),
      CellAddress("B1")!: .text("Plan"), CellAddress("C1")!: .text("Actual"),
      CellAddress("B2")!: .number(11), CellAddress("B3")!: .number(12),
      CellAddress("C2")!: .number(9), CellAddress("C3")!: .number(10),
    ]
    for kind in SheetChart.Kind.allCases {
      let chart = SheetChart(
        kind: kind, first: CellAddress("A1")!, last: CellAddress("C3")!,
        hasHeader: true, hasCategories: true)
      let xml = try XLSXCodec.document(
        XLSXCodec.chartXML(chart, title: "Totals", sheet: sheet, values: values))
      let colors = try xml.nodes(
        forXPath: "//*[local-name()='ser']//*[local-name()='srgbClr']/@val"
      ).compactMap(\.stringValue)
      XCTAssertGreaterThanOrEqual(Set(colors).count, 2, kind.rawValue)
      XCTAssertEqual(try xml.nodes(forXPath: "//*[local-name()='legend']").count, 1)
      if kind == .line {
        XCTAssertEqual(
          try xml.nodes(forXPath: "//*[local-name()='lineChart']/*[local-name()='smooth']/@val")
            .first?.stringValue, "0")
        XCTAssertEqual(
          try xml.nodes(
            forXPath:
              "//*[local-name()='ser']/*[local-name()='spPr']/*[local-name()='ln']/*[local-name()='solidFill']"
          ).count, 2)
      }
      if kind == .pie {
        XCTAssertEqual(try xml.nodes(forXPath: "//*[local-name()='dPt']").count, 2)
      }
    }
  }
}
