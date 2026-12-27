import XCTest

@testable import FolioCore

final class TableBorderTests: XCTestCase {
  func testDefaultAndIndividualComponentsRoundTripWithoutChangingOldMetadata() throws {
    let old = "<!-- folio-table: {\"banded\":true,\"header\":\"both\"} -->"
    var format = try XCTUnwrap(TableFormat(comment: old, rows: 3, columns: 3))
    XCTAssertFalse(format.hasCustomBorders)
    XCTAssertEqual(format.comment, old)
    format.outerBorder = TableBorder(color: .rgb(0x2B5A98), width: 2.5)
    format.innerBorder = TableBorder(color: .palette(.pink), width: 0)
    format.setBorder(TableBorder(color: .ink), at: TableCell(1, 1))
    format.setBorder(TableBorder(width: 4), at: TableCell(1, 2))
    let metadata = try XCTUnwrap(format.comment)
    let parsed = try XCTUnwrap(TableFormat(comment: metadata, rows: 3, columns: 3))
    XCTAssertEqual(parsed, format)
    XCTAssertTrue(parsed.hasCustomBorders)
    XCTAssertEqual(parsed.border(at: TableCell(1, 1)), TableBorder(color: .ink))
    XCTAssertEqual(parsed.border(at: TableCell(1, 2)), TableBorder(width: 4))
    XCTAssertEqual(parsed.innerBorder.width, 0)
    format.outerBorder = TableBorder()
    format.innerBorder = TableBorder()
    format.setBorder(TableBorder(), at: TableCell(1, 1))
    format.setBorder(TableBorder(), at: TableCell(1, 2))
    XCTAssertEqual(format.comment, old)
  }

  func testReadableMarkdownPreservesCRLFAndExistingContentInBothModes() throws {
    let source =
      "---\r\ntags: [work]\r\n---\r\n\r\n<!-- custom: keep -->\r\n\r\n| A | B | C |\r\n| :--- | ---: | --- |\r\n| a | b | c |\r\n| d | e | f |\r\n\r\nAfter"
    var document = VisualDocument(source)
    let id = try XCTUnwrap(document.blocks.first { $0.table != nil }?.id)
    var format = TableFormat()
    format.header = .both
    format.setFill(.red, at: TableCell(1, 1))
    format.setAlignment(.center, at: TableCell(1, 2))
    format.outerBorder = TableBorder(color: .rgb(0x123456), width: 3)
    format.innerBorder = TableBorder(color: .palette(.purple), width: 1)
    format.setBorder(TableBorder(color: .ink, width: 4), at: TableCell(1, 1))
    document.update(id) { XCTAssertTrue($0.setTableFormat(format)) }
    let result = document.markdown
    XCTAssertTrue(result.hasPrefix("---\r\ntags: [work]\r\n---\r\n\r\n<!-- custom: keep -->"))
    XCTAssertTrue(result.hasSuffix("\r\n\r\nAfter"))
    XCTAssertFalse(result.replacingOccurrences(of: "\r\n", with: "").contains("\n"))
    let editing = try XCTUnwrap(VisualDocument(result).blocks.first { $0.table != nil })
    let reading = try XCTUnwrap(
      ReadingDocument(result).records.first {
        if case .table = $0.block { return true }
        return false
      })
    XCTAssertEqual(editing.tableFormat, format)
    XCTAssertEqual(reading.tableFormat, format)
    XCTAssertEqual(editing.table?.cell(1, 1), "b")
  }

  func testBordersFollowCellsAcrossStructuralChangesAndMergedSplits() throws {
    var document = VisualDocument(
      "| A | B | C |\n| --- | --- | --- |\n| a | b | c |\n| d | e | f |")
    var format = TableFormat()
    let blue = TableBorder(color: .palette(.blue), width: 2)
    let red = TableBorder(color: .rgb(0xF01020), width: 0)
    format.setBorder(blue, at: TableCell(1, 0))
    format.setBorder(red, at: TableCell(1, 1))
    format.merge(TableSpan(origin: TableCell(1, 0), rows: 1, columns: 2))
    document.update(0) { XCTAssertTrue($0.setTableFormat(format)) }
    document.update(0) {
      var next = $0.tableFormat
      next.unmerge(at: TableCell(1, 1))
      XCTAssertTrue($0.setTableFormat(next))
      $0.addTableRow(at: 1)
      $0.addTableColumn(at: 0)
    }
    var block = try XCTUnwrap(VisualDocument(document.markdown).blocks.first)
    XCTAssertEqual(block.tableFormat.border(at: TableCell(2, 1)), blue)
    XCTAssertEqual(block.tableFormat.border(at: TableCell(2, 2)), red)
    document.update(0) {
      $0.deleteTableRows(1..<2)
      $0.deleteTableColumns(0..<1)
      XCTAssertEqual($0.moveTable(.row, from: 1, before: 3), 2..<3)
      XCTAssertEqual($0.moveTable(.column, from: 0, before: 3), 2..<3)
    }
    block = try XCTUnwrap(VisualDocument(document.markdown).blocks.first)
    XCTAssertEqual(block.tableFormat.border(at: TableCell(2, 2)), blue)
    XCTAssertEqual(block.tableFormat.border(at: TableCell(2, 0)), red)
    XCTAssertEqual(block.table?.cell(2, 2), "a")
    XCTAssertEqual(block.table?.cell(2, 0), "b")
  }

  func testBorderBoundsAndCompaction() throws {
    var format = TableFormat()
    format.setBorder(TableBorder(color: .rgb(0x1000000), width: -1), at: TableCell(1, 1))
    XCTAssertEqual(format, TableFormat())
    var border = TableBorder(color: .ink, width: 2)
    border.width = .infinity
    border.color = .rgb(UInt32.max)
    XCTAssertEqual(border, TableBorder())
    let style = TableBorder(color: .palette(.blue), width: 0.5)
    XCTAssertFalse(
      format.canSetBorder(in: TableSpan(origin: TableCell(-1, 0), rows: 1, columns: 1)))
    XCTAssertFalse(
      format.canSetBorder(in: TableSpan(origin: TableCell(0, 0), rows: Int.max, columns: 2)))
    XCTAssertFalse(
      format.canSetBorder(in: TableSpan(origin: TableCell(0, 0), rows: 1001, columns: 100)))
    XCTAssertTrue(
      format.canSetBorder(in: TableSpan(origin: TableCell(0, 0), rows: 1000, columns: 100)))
    format.updateBorders(in: TableSpan(origin: TableCell(0, 0), rows: 1, columns: 1000)) {
      $0 = style
    }
    let encoded = try XCTUnwrap(format.comment)
    XCTAssertLessThan(encoded.utf8.count, 180)
    XCTAssertEqual(TableFormat(comment: encoded, rows: 1, columns: 1000), format)
    format.clearCellBorders(in: TableSpan(origin: TableCell(0, 0), rows: 1, columns: 1000))
    XCTAssertFalse(format.hasCustomBorders)
    XCTAssertNil(format.comment)
  }

  func testMalformedBorderMetadataIsIgnoredWithoutChangingItsBytes() throws {
    let bad = [
      "\"outerBorder\":{\"color\":\"#12345\"}",
      "\"innerBorder\":{\"color\":\"#GGGGGG\"}",
      "\"outerBorder\":{\"width\":-1}",
      "\"outerBorder\":{\"width\":0.1}",
      "\"outerBorder\":{\"width\":7}",
      "\"innerBorder\":{}",
      "\"innerBorder\":{\"width\":2,\"style\":\"dotted\"}",
      "\"borders\":[{\"cell\":{\"row\":0,\"column\":0},\"border\":{\"width\":2},\"extra\":1}]",
      "\"borders\":[{\"cell\":{\"row\":0,\"column\":1},\"columns\":2,\"border\":{\"color\":\"red\"}}]",
      "\"borders\":[{\"cell\":{\"row\":0,\"column\":0},\"columns\":2,\"border\":{\"width\":2}},{\"cell\":{\"row\":0,\"column\":1},\"border\":{\"width\":1}}]",
    ]
    for content in bad {
      let comment = "<!-- folio-table: {\(content)} -->"
      XCTAssertNil(TableFormat(comment: comment, rows: 2, columns: 2), content)
      let source = "\(comment)\n| a | b |\n| --- | --- |\n| c | d |"
      let document = VisualDocument(source)
      XCTAssertEqual(document.markdown, source)
      XCTAssertEqual(document.blocks.last?.tableFormat, TableFormat())
    }
  }
}
