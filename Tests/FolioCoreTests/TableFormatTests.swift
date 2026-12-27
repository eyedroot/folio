import XCTest

@testable import FolioCore

final class TableFormatTests: XCTestCase {
  func testRoundTripPreservesCellsAndCRLF() throws {
    let source = "<!-- custom: keep -->\r\n\r\n| a | b |\r\n| --- | --- |\r\n| c | d |\r\n"
    var document = VisualDocument(source)
    let id = try XCTUnwrap(document.blocks.last?.id)
    var format = TableFormat()
    format.header = .both
    format.width = 500
    format.columnWeights = [1, 2]
    format.rowHeight = 55
    format.banded = true
    format.setFill(.red, at: TableCell(1, 1))
    format.merge(TableSpan(origin: TableCell(0, 0), rows: 2, columns: 2))
    document.update(id) {
      $0.place(.center)
      $0.setTableFormat(format)
    }
    let reopened = VisualDocument(document.markdown)
    XCTAssertEqual(reopened.markdown, document.markdown)
    let table = try XCTUnwrap(reopened.blocks.last)
    XCTAssertEqual(table.tableFormat, format)
    XCTAssertEqual(table.placement, .center)
    XCTAssertEqual(table.table?.cell(0, 0), "a")
    XCTAssertEqual(table.table?.cell(1, 1), "d")
    XCTAssertEqual(table.tableFormat.span(at: TableCell(1, 1)).rows, 2)
    var edited = reopened
    edited.update(table.id) {
      $0.setTableFormat(TableFormat())
      $0.place(nil)
    }
    XCTAssertEqual(edited.markdown, source)
  }

  func testInvalidAndUnknownMetadataRemainUnchanged() {
    for comment in ["<!-- folio-table: broken -->", "<!-- custom: keep -->"] {
      let source = "\(comment)\n| a | b |\n| --- | --- |\n| c | d |\n"
      let document = VisualDocument(source)
      XCTAssertEqual(document.markdown, source)
      XCTAssertEqual(document.blocks.last?.tableFormat, TableFormat())
    }
  }

  func testRejectsOverlappingAndInvalidMerges() {
    var format = TableFormat()
    let first = TableSpan(origin: TableCell(0, 0), rows: 2, columns: 2)
    format.merge(first)
    format.merge(TableSpan(origin: TableCell(1, 1), rows: 2, columns: 2))
    format.merge(TableSpan(origin: TableCell(-1, 0), rows: 2, columns: 1))
    format.merge(TableSpan(origin: TableCell(0, 0), rows: Int.max, columns: 1))
    XCTAssertEqual(format.merges, [first])
    format.unmerge(at: TableCell(1, 1))
    XCTAssertTrue(format.merges.isEmpty)
  }

  func testBoundsAndTableEdits() throws {
    let source =
      "<!-- folio-table: {\"width\":9000,\"rowHeight\":3,\"merges\":[{\"origin\":{\"row\":0,\"column\":0},\"rows\":5,\"columns\":1}]} -->\n| a | b |\n| --- | --- |\n| c | d |\n"
    var document = VisualDocument(source)
    let table = try XCTUnwrap(document.blocks.last)
    XCTAssertNil(table.tableFormat.width)
    XCTAssertNil(table.tableFormat.rowHeight)
    XCTAssertTrue(table.tableFormat.merges.isEmpty)
    XCTAssertEqual(document.markdown, source)
    document.update(table.id) {
      $0.editCell("changed", row: 1, column: 1)
      $0.addTableRow()
      $0.addTableColumn()
    }
    XCTAssertTrue(document.markdown.contains("changed"))
    XCTAssertTrue(document.markdown.contains("folio-table:"))
  }

  func testHeadersAndColumnProportionsSurviveAnAddedColumn() throws {
    var document = VisualDocument("| 이름 | 상태 |\n| --- | --- |\n| 출시 | 완료 |")
    let block = try XCTUnwrap(document.blocks.first)
    for header in TableHeader.allCases {
      var format = TableFormat()
      format.header = header
      format.columnWeights = [2, 1]
      document.update(block.id) { $0.setTableFormat(format) }
      let reading = try XCTUnwrap(ReadingDocument(document.markdown).records.first)
      XCTAssertEqual(reading.tableFormat.header, header)
      XCTAssertEqual(
        reading.tableFormat.isHeader(TableCell(0, 1)), header == .horizontal || header == .both)
      XCTAssertEqual(
        reading.tableFormat.isHeader(TableCell(1, 0)), header == .vertical || header == .both)
      XCTAssertFalse(reading.tableFormat.isHeader(TableCell(1, 1)))
    }
    document.update(block.id) { $0.addTableColumn() }
    let reopened = try XCTUnwrap(VisualDocument(document.markdown).blocks.first)
    XCTAssertEqual(reopened.tableFormat.columnWeights, [2, 1, 1.5])
    XCTAssertEqual(reopened.table?.columnCount, 3)
  }

  func testLargeRangeFillDoesNotDisappearOnReopening() throws {
    var format = TableFormat()
    for row in 0..<250 {
      for column in 0..<6 { format.setFill(.purple, at: TableCell(row, column)) }
    }
    let comment = try XCTUnwrap(format.comment)
    XCTAssertEqual(
      TableFormat(comment: comment, rows: 250, columns: 6)?.fill(at: TableCell(249, 5)), .purple)
  }

  func testCellEditKeepsEscapedPipeAndAdjacentValues() throws {
    let original = #"| a\\\|b | 옆 칸 |"#
    var table = try XCTUnwrap(MarkdownTable("| A | B |\n| --- | --- |\n" + original))
    table.setCell(table.cell(1, 0) + "x", row: 1, column: 0)
    let restored = try XCTUnwrap(MarkdownTable(table.markdown))
    XCTAssertEqual(restored.cell(1, 0), #"a\\|bx"#)
    XCTAssertEqual(restored.cell(1, 1), "옆 칸")
    XCTAssertTrue(table.markdown.hasSuffix(#"| a\\\|bx | 옆 칸 |"#))

    var compact = try XCTUnwrap(MarkdownTable("|A|B|\n|---|---|\n|본문|두 번째|"))
    compact.setCell("끝\\", row: 1, column: 0)
    XCTAssertEqual(compact.cell(1, 1), "두 번째")
  }

  func testClearingOuterCellOfPipeLessRowKeepsTheNextColumn() throws {
    var table = try XCTUnwrap(MarkdownTable("이름 | 상태\n--- | ---\n앱 | 완료"))
    table.setCell("", row: 1, column: 0)
    XCTAssertEqual(table.cell(1, 0), "")
    XCTAssertEqual(table.cell(1, 1), "완료")
    table.setCell("", row: 0, column: 1)
    let reopened = try XCTUnwrap(MarkdownTable(table.markdown))
    XCTAssertEqual(reopened.cell(0, 0), "이름")
    XCTAssertEqual(reopened.cell(1, 1), "완료")
  }

  func testInsertingNextToTheSelectionKeepsTextAlignmentAndStylesTogether() throws {
    let lines = [
      "| 이름 | 월 | 화 | 수 |", "| --- | :---: | ---: | --- |", "| 일정 | 준비 | 출시 | 보고 |",
      "| 운영 | 점검 | 문의 | 회의 |", "| 홍보 | 공지 | 소개 | 광고 |",
    ]
    var document = VisualDocument(lines.joined(separator: "\r\n"))
    let id = try XCTUnwrap(document.blocks.first?.id)
    var style = TableFormat()
    style.columnWeights = [100, 120, 140, 160]
    style.setFill(.orange, at: TableCell(2, 2))
    style.merge(TableSpan(origin: TableCell(1, 0), rows: 2, columns: 1))
    style.merge(TableSpan(origin: TableCell(0, 1), rows: 1, columns: 2))
    style.merge(TableSpan(origin: TableCell(2, 2), rows: 2, columns: 2))
    document.update(id) {
      $0.setTableFormat(style)
      $0.addTableRow(at: 2)
      $0.addTableColumn(at: 2)
    }
    let reopened = try XCTUnwrap(VisualDocument(document.markdown).blocks.first)
    let table = try XCTUnwrap(reopened.table)
    XCTAssertEqual(table.rowCount, 5)
    XCTAssertEqual(table.columnCount, 5)
    XCTAssertEqual(table.cell(1, 2), "")
    XCTAssertEqual(table.cell(2, 1), "")
    XCTAssertEqual(table.cell(1, 3), "출시")
    XCTAssertEqual(table.cell(3, 1), "점검")
    XCTAssertEqual(table.cell(3, 3), "문의")
    XCTAssertEqual(table.alignment(1), .center)
    XCTAssertNil(table.alignment(2))
    XCTAssertEqual(table.alignment(3), .right)
    let result = reopened.tableFormat
    XCTAssertEqual(result.columnWeights, [100, 120, 130, 140, 160])
    XCTAssertEqual(result.span(at: TableCell(1, 0)).rows, 3)
    XCTAssertEqual(result.span(at: TableCell(0, 1)).columns, 3)
    XCTAssertEqual(result.span(at: TableCell(4, 4)).origin, TableCell(3, 3))
    XCTAssertNil(result.fill(at: TableCell(2, 2)))
    XCTAssertEqual(result.fill(at: TableCell(3, 3)), .orange)
    XCTAssertFalse(document.markdown.replacingOccurrences(of: "\r\n", with: "").contains("\n"))
  }

  func testAppendingAColumnAfterAnEscapedPipePreservesTheValue() throws {
    var table = try XCTUnwrap(MarkdownTable("이름 | 기호\n--- | ---\n가 | 끝\\|"))
    table.appendColumn()
    XCTAssertEqual(table.cell(1, 1), "끝|")
    table.setCell("다음", row: 1, column: 2)
    XCTAssertEqual(table.cell(1, 1), "끝|")
    XCTAssertEqual(table.cell(1, 2), "다음")
    XCTAssertTrue(table.markdown.contains("끝\\| | 다음 |"))
  }
}
