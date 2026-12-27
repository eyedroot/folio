import XCTest

@testable import FolioCore

final class TableStructureTests: XCTestCase {
  func testDeletingHeaderPromotesBodyAndKeepsRuleAndAdjacentBlocks() throws {
    var document = VisualDocument(
      "Before\r\n\r\nA | B\r\n:---|---:\r\nx\\|y | z\r\np | q\r\n\r\nAfter")
    let id = try XCTUnwrap(document.blocks.first(where: { $0.table != nil })?.id)
    document.update(id) { $0.deleteTableRows(0..<1) }
    let reopened = VisualDocument(document.markdown)
    let table = try XCTUnwrap(reopened.blocks.first(where: { $0.table != nil })?.table)
    XCTAssertEqual(table.rowCount, 2)
    XCTAssertEqual(table.cell(0, 0), "x|y")
    XCTAssertEqual(table.cell(1, 1), "q")
    XCTAssertEqual(table.alignment(0), .left)
    XCTAssertEqual(table.alignment(1), .right)
    XCTAssertTrue(document.markdown.hasPrefix("Before\r\n\r\n"))
    XCTAssertTrue(document.markdown.hasSuffix("\r\n\r\nAfter"))
    XCTAssertFalse(document.markdown.replacingOccurrences(of: "\r\n", with: "").contains("\n"))
  }

  func testInsertBeforeFirstAndDeleteToSingleColumn() throws {
    var document = VisualDocument("a | b\n---|---\nx | y")
    document.update(0) { block in
      block.addTableRow(at: 0)
      block.addTableColumn(at: 0)
    }
    var table = try XCTUnwrap(VisualDocument(document.markdown).blocks.first?.table)
    XCTAssertEqual(table.rowCount, 3)
    XCTAssertEqual(table.columnCount, 3)
    XCTAssertEqual(table.cell(1, 1), "a")
    XCTAssertEqual(table.cell(2, 2), "y")
    document.update(0) { $0.deleteTableColumns(0..<2) }
    table = try XCTUnwrap(VisualDocument(document.markdown).blocks.first?.table)
    XCTAssertEqual(table.columnCount, 1)
    XCTAssertEqual(table.cell(1, 0), "b")
    XCTAssertEqual(table.cell(2, 0), "y")
  }

  func testDeletingRemapsFormatAndInvalidRangesDoNothing() throws {
    var document = VisualDocument(
      "| a | b | c |\n| --- | --- | --- |\n| d | e | f |\n| g | h | i |")
    document.update(0) { block in
      var format = block.tableFormat
      format.columnWeights = [1, 2, 3]
      format.setFill(.red, at: TableCell(2, 2))
      format.merge(TableSpan(origin: TableCell(0, 0), rows: 3, columns: 2))
      block.setTableFormat(format)
      block.deleteTableRows(0..<1)
      block.deleteTableColumns(0..<1)
    }
    let block = try XCTUnwrap(
      VisualDocument(document.markdown).blocks.first(where: { $0.table != nil }))
    XCTAssertEqual(block.tableFormat.columnWeights, [2, 3])
    XCTAssertEqual(block.tableFormat.fill(at: TableCell(1, 1)), .red)
    XCTAssertEqual(
      block.tableFormat.span(at: TableCell(0, 0)),
      TableSpan(origin: TableCell(0, 0), rows: 2, columns: 1))
    let before = document.markdown
    document.update(0) { block in
      block.deleteTableRows(0..<2)
      block.deleteTableColumns(0..<2)
      block.deleteTableRows(1..<1)
      block.deleteTableColumns(-1..<1)
    }
    XCTAssertEqual(document.markdown, before)
  }
  func testRaggedRowsAndEmptyCellsKeepRemainingValues() throws {
    var document = VisualDocument(
      "| a | b | c |\n| --- | --- | --- |\n| x\\|y |\n| | middle | end |")
    document.update(0) { $0.deleteTableColumns(1..<2) }
    let table = try XCTUnwrap(VisualDocument(document.markdown).blocks.first?.table)
    XCTAssertEqual(table.columnCount, 2)
    XCTAssertEqual(table.cell(1, 0), "x|y")
    XCTAssertEqual(table.cell(1, 1), "")
    XCTAssertEqual(table.cell(2, 0), "")
    XCTAssertEqual(table.cell(2, 1), "end")
  }

  func testPromotingShortBodyRowKeepsTableWidthAndFollowingBlocks() throws {
    var document = VisualDocument(
      "Before\r\n\r\n| A | B | C |\r\n| :--- | ---: | :---: |\r\n| short |\r\n| x | y | z |\r\n\r\nAfter"
    )
    let id = try XCTUnwrap(document.blocks.first(where: { $0.table != nil })?.id)
    document.update(id) { $0.deleteTableRows(0..<1) }
    let reopened = VisualDocument(document.markdown)
    let table = try XCTUnwrap(reopened.blocks.first(where: { $0.table != nil })?.table)
    XCTAssertEqual(table.rowCount, 2)
    XCTAssertEqual(table.columnCount, 3)
    XCTAssertEqual(table.cell(0, 0), "short")
    XCTAssertEqual(table.cell(0, 1), "")
    XCTAssertEqual(table.cell(1, 2), "z")
    XCTAssertEqual(table.alignment(0), .left)
    XCTAssertEqual(table.alignment(1), .right)
    XCTAssertEqual(table.alignment(2), .center)
    XCTAssertTrue(document.markdown.hasPrefix("Before\r\n\r\n"))
    XCTAssertTrue(document.markdown.hasSuffix("\r\n\r\nAfter"))
  }

  func testDeletingOutsideColumnKeepsEmptyCellAtEitherEdge() throws {
    for deleted in [0..<1, 2..<3] {
      var document = VisualDocument("a |  | c\n--- | --- | ---\nx |  | z\n\nAfter")
      document.update(0) { $0.deleteTableColumns(deleted) }
      let table = try XCTUnwrap(VisualDocument(document.markdown).blocks.first?.table)
      XCTAssertEqual(table.columnCount, 2)
      let emptyColumn = deleted.lowerBound == 0 ? 0 : 1
      XCTAssertEqual(table.cell(0, emptyColumn), "")
      XCTAssertEqual(table.cell(1, emptyColumn), "")
      XCTAssertEqual(table.cell(0, 1 - emptyColumn), deleted.lowerBound == 0 ? "c" : "a")
      XCTAssertTrue(document.markdown.hasSuffix("\n\nAfter"))
    }
  }

  func testDeletingOnlyPresentRaggedCellKeepsBodyRow() throws {
    var document = VisualDocument("a | b | c\n--- | --- | ---\nonly\nlast | two | three\n\nAfter")
    document.update(0) { $0.deleteTableColumns(0..<1) }
    let reopened = VisualDocument(document.markdown)
    let table = try XCTUnwrap(reopened.blocks.first?.table)
    XCTAssertEqual(table.rowCount, 3)
    XCTAssertEqual(table.cell(1, 0), "")
    XCTAssertEqual(table.cell(1, 1), "")
    XCTAssertEqual(table.cell(2, 0), "two")
    XCTAssertEqual(table.cell(2, 1), "three")
    XCTAssertTrue(document.markdown.hasSuffix("\n\nAfter"))
  }

  func testSingleRemainingCellWithTrailingBackslashReopens() throws {
    var document = VisualDocument("a | tail\\\n--- | ---\nx | body\\\n\nAfter")
    document.update(0) { $0.deleteTableColumns(0..<1) }
    let reopened = VisualDocument(document.markdown)
    let table = try XCTUnwrap(reopened.blocks.first?.table)
    XCTAssertEqual(table.columnCount, 1)
    XCTAssertEqual(table.rowCount, 2)
    XCTAssertEqual(table.cell(0, 0), "tail\\")
    XCTAssertEqual(table.cell(1, 0), "body\\")
    XCTAssertTrue(document.markdown.hasSuffix("\n\nAfter"))
  }

  func testPromotingLongBodyRowPreservesExtraCells() throws {
    var document = VisualDocument("a | b\n:--- | ---:\nx | y | extra\n\nAfter")
    document.update(0) { $0.deleteTableRows(0..<1) }
    let table = try XCTUnwrap(VisualDocument(document.markdown).blocks.first?.table)
    XCTAssertEqual(table.columnCount, 3)
    XCTAssertEqual(table.cell(0, 2), "extra")
    XCTAssertEqual(table.alignment(0), .left)
    XCTAssertEqual(table.alignment(1), .right)
    XCTAssertTrue(document.markdown.hasSuffix("\n\nAfter"))
  }

  func testPromotingShortRowEndingInBackslashKeepsPadding() throws {
    var document = VisualDocument("a | b\n--- | ---\ntail\\\n\nAfter")
    document.update(0) { $0.deleteTableRows(0..<1) }
    let table = try XCTUnwrap(VisualDocument(document.markdown).blocks.first?.table)
    XCTAssertEqual(table.columnCount, 2)
    XCTAssertEqual(table.cell(0, 0), "tail\\")
    XCTAssertEqual(table.cell(0, 1), "")
    XCTAssertTrue(document.markdown.hasSuffix("\n\nAfter"))
  }

  func testDeletingFirstColumnDoesNotTurnCellsIntoOtherBlocks() throws {
    for value in ["# 제목", "- 항목", "> 인용", "1. 번호", "    들여쓰기"] {
      let source = "왼쪽 | \(value) | 오른쪽\n--- | --- | ---\n내용 | \(value) | 끝\n\n다음 문단"
      var doc = VisualDocument(source)
      XCTAssertNotNil(doc.blocks.first?.table)
      doc.update(0) { $0.deleteTableColumns(0..<1) }
      let reopened = VisualDocument(doc.markdown)
      let table = try XCTUnwrap(reopened.blocks.first?.table, value)
      XCTAssertEqual(table.rowCount, 2)
      XCTAssertEqual(table.cell(1, 0), value.trimmingCharacters(in: .whitespaces))
      XCTAssertEqual(table.cell(1, 1), "끝")
      XCTAssertEqual(reopened.blocks.last?.content, "다음 문단")
    }
  }

}
