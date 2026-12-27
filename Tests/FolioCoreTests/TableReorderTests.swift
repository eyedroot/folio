import XCTest

@testable import FolioCore

final class TableReorderTests: XCTestCase {
  func testAlignmentCannotReplaceExistingFormattingWithUnreadableMetadata() throws {
    let row = "|" + String(repeating: " text |", count: 100)
    let rule = "|" + String(repeating: " --- |", count: 100)
    var block = try XCTUnwrap(
      VisualDocument(row + "\n" + rule + String(repeating: "\n" + row, count: 399)).blocks.first)
    var style = TableFormat()
    style.header = .both
    style.setFill(.blue, at: TableCell(1, 0))
    XCTAssertTrue(block.setTableFormat(style))
    for row in 0..<400 {
      for column in 0..<100 {
        style.setAlignment(column.isMultiple(of: 2) ? .center : .right, at: TableCell(row, column))
      }
    }
    XCTAssertTrue(block.setTableFormat(style))
    XCTAssertLessThan(try XCTUnwrap(style.comment).utf8.count, 600_000)
    let reopened = try XCTUnwrap(VisualDocument(block.markdown).blocks.first { $0.table != nil })
    XCTAssertEqual(reopened.tableFormat.header, .both)
    XCTAssertEqual(reopened.tableFormat.fill(at: TableCell(1, 0)), .blue)
    XCTAssertEqual(reopened.tableFormat.alignment(at: TableCell(399, 98)), .center)
    XCTAssertEqual(reopened.tableFormat.alignment(at: TableCell(399, 99)), .right)
    let valid = block.markdown
    for row in 0..<400 {
      for column in 0..<100 {
        style.setFill(column.isMultiple(of: 2) ? .yellow : .green, at: TableCell(row, column))
      }
    }
    XCTAssertFalse(block.setTableFormat(style))
    XCTAssertTrue(block.markdown.utf8.elementsEqual(valid.utf8))
  }

  func testPromotingAWiderRowKeepsTheExistingColumnProportions() throws {
    var document = VisualDocument("| A | B |\n| --- | --- |\n| a | b | c |")
    var style = TableFormat()
    style.columnWeights = [110, 190]
    document.update(0) {
      $0.setTableFormat(style)
      XCTAssertEqual($0.moveTable(.row, from: 1, before: 0), 0..<1)
    }
    let block = try XCTUnwrap(VisualDocument(document.markdown).blocks.first)
    XCTAssertEqual(block.table?.columnCount, 3)
    XCTAssertEqual(block.tableFormat.columnWeights, [110, 190, 150])
  }

  func testMovesRowsWithTheHeaderAndCRLFPreservingSurroundingText() throws {
    let source =
      "---\r\ntags: [work]\r\n---\r\n\r\n| A | B |\r\n| :--- | ---: |\r\n| x\\|y | z |\r\n| p | q |\r\n\r\nAfter"
    var document = VisualDocument(source)
    let id = try XCTUnwrap(document.blocks.first { $0.table != nil }?.id)
    var result: Range<Int>?
    document.update(id) { result = $0.moveTable(.row, from: 1, before: 0) }
    XCTAssertEqual(result, 0..<1)
    let reopened = VisualDocument(document.markdown)
    let table = try XCTUnwrap(reopened.blocks.first { $0.table != nil }?.table)
    XCTAssertEqual(table.cell(0, 0), "x|y")
    XCTAssertEqual(table.cell(1, 0), "A")
    XCTAssertEqual(table.cell(2, 1), "q")
    XCTAssertEqual(table.alignment(0), .left)
    XCTAssertEqual(table.alignment(1), .right)
    XCTAssertTrue(document.markdown.hasPrefix("---\r\ntags: [work]\r\n---\r\n\r\n"))
    XCTAssertTrue(document.markdown.hasSuffix("\r\n\r\nAfter"))
    XCTAssertFalse(document.markdown.replacingOccurrences(of: "\r\n", with: "").contains("\n"))
  }

  func testMovesColumnsWithAlignmentWidthsColorsAndCellOverrides() throws {
    var document = VisualDocument("| A | B | C |\n| :--- | ---: | :---: |\n| a | b | c |")
    var format = TableFormat()
    format.header = .both
    format.columnWeights = [100, 200, 300]
    format.setFill(.blue, at: TableCell(1, 0))
    format.setAlignment(.right, at: TableCell(1, 0))
    document.update(0) { $0.setTableFormat(format) }
    document.update(0) { XCTAssertEqual($0.moveTable(.column, from: 0, before: 3), 2..<3) }
    let block = try XCTUnwrap(VisualDocument(document.markdown).blocks.first)
    let table = try XCTUnwrap(block.table)
    XCTAssertEqual([table.cell(0, 0), table.cell(0, 1), table.cell(0, 2)], ["B", "C", "A"])
    XCTAssertEqual(
      [table.alignment(0), table.alignment(1), table.alignment(2)], [.right, .center, .left])
    XCTAssertEqual(block.tableFormat.columnWeights, [200, 300, 100])
    XCTAssertEqual(block.tableFormat.fill(at: TableCell(1, 2)), .blue)
    XCTAssertEqual(block.tableFormat.alignment(at: TableCell(1, 2)), .right)
    XCTAssertEqual(block.tableFormat.header, .both)
  }

  func testMovesMergedGroupsAndRejectsSplittingAnotherGroup() throws {
    var document = VisualDocument(
      "| A | B | C | D | E |\n| --- | --- | --- | --- | --- |\n| a | b | c | d | e |\n| f | g | h | i | j |"
    )
    var format = TableFormat()
    format.merge(TableSpan(origin: TableCell(0, 0), rows: 1, columns: 2))
    format.merge(TableSpan(origin: TableCell(1, 1), rows: 1, columns: 2))
    format.setAlignment(.center, at: TableCell(2, 1))
    XCTAssertEqual(format.movableRange(.column, containing: 0), 0..<3)
    document.update(0) { $0.setTableFormat(format) }
    let original = document.markdown
    document.update(0) { XCTAssertNil($0.moveTable(.column, from: 4, before: 1)) }
    XCTAssertEqual(document.markdown, original)
    document.update(0) { XCTAssertEqual($0.moveTable(.column, from: 1, before: 5), 2..<5) }
    let block = try XCTUnwrap(VisualDocument(document.markdown).blocks.first)
    XCTAssertEqual(block.table?.cell(0, 0), "D")
    XCTAssertEqual(block.table?.cell(0, 2), "A")
    XCTAssertEqual(block.tableFormat.span(at: TableCell(0, 2)).columns, 2)
    XCTAssertEqual(block.tableFormat.span(at: TableCell(1, 3)).columns, 2)
    XCTAssertEqual(block.tableFormat.alignment(at: TableCell(2, 3)), .center)
  }

  func testHeaderPromotionPreservesRaggedExtraAndMarkdownMarkers() throws {
    for (row, expected) in [
      ("only", "only"), ("| # title | b | extra |", "# title"),
      ("| - list | b | extra |", "- list"), ("tail\\", "tail\\"),
    ] {
      var document = VisualDocument("a | b\n--- | ---\n\(row)\n\nAfter")
      document.update(0) { XCTAssertEqual($0.moveTable(.row, from: 1, before: 0), 0..<1) }
      let parsed = VisualDocument(document.markdown)
      let table = try XCTUnwrap(parsed.blocks.first?.table, row)
      XCTAssertEqual(table.rowCount, 2)
      XCTAssertEqual(table.cell(0, 0), expected)
      XCTAssertEqual(table.cell(1, 0), "a")
      if row.contains("extra") { XCTAssertEqual(table.cell(0, 2), "extra") }
      XCTAssertEqual(parsed.blocks.last?.content, "After")
    }
  }

  func testAlignmentOverridesRoundTripAndFollowInsertDelete() throws {
    var document = VisualDocument("| A | B |\n| --- | --- |\n| a | b |\n| c | d |")
    var format = TableFormat()
    format.setAlignment(.left, at: TableCell(1, 1))
    format.setAlignment(.right, at: TableCell(2, 0))
    format.setAlignment(.center, at: TableCell(-1, 0))
    document.update(0) { $0.setTableFormat(format) }
    var block = try XCTUnwrap(VisualDocument(document.markdown).blocks.first)
    XCTAssertEqual(block.tableFormat.alignment(at: TableCell(1, 1)), .left)
    XCTAssertNil(block.tableFormat.alignment(at: TableCell(-1, 0)))
    document.update(0) {
      $0.addTableColumn(at: 0)
      $0.addTableRow(at: 1)
    }
    block = try XCTUnwrap(VisualDocument(document.markdown).blocks.first)
    XCTAssertEqual(block.tableFormat.alignment(at: TableCell(2, 2)), .left)
    XCTAssertEqual(block.tableFormat.alignment(at: TableCell(3, 1)), .right)
    document.update(0) {
      $0.deleteTableRows(1..<2)
      $0.deleteTableColumns(0..<1)
    }
    block = try XCTUnwrap(VisualDocument(document.markdown).blocks.first)
    XCTAssertEqual(block.tableFormat.alignment(at: TableCell(1, 1)), .left)
    XCTAssertEqual(block.tableFormat.alignment(at: TableCell(2, 0)), .right)
    var reset = block.tableFormat
    reset.setAlignment(nil, at: TableCell(1, 1))
    reset.setAlignment(nil, at: TableCell(2, 0))
    document.update(0) { $0.setTableFormat(reset) }
    XCTAssertFalse(document.markdown.contains("folio-table:"))
  }

  func testInvalidAlignmentMetadataIsIgnoredAndLegacyCommentRemainsIntact() throws {
    for invalid in [
      "\"diagonal\":[[0,0,1]]", "\"left\":[[-1,0,1]]", "\"right\":[[4,0,1]]",
      "\"left\":[[1,0]]", "\"left\":[[0,0,0]]", "\"center\":[[0,1,2]]",
      "\"center\":[[0,0,2]],\"right\":[[0,1,1]]",
    ] {
      XCTAssertNil(
        TableFormat(
          comment: "<!-- folio-table: {\"alignments\":{\(invalid)}} -->", rows: 2, columns: 2))
    }
    let comment = "<!-- folio-table: {\"alignments\":{\"diagonal\":[[0,0,1]]}} -->"
    let source = "\(comment)\n| a | b |\n| --- | --- |\n| c | d |"
    let document = VisualDocument(source)
    XCTAssertEqual(document.markdown, source)
    let block = try XCTUnwrap(document.blocks.first { $0.table != nil })
    XCTAssertNil(block.tableFormat.alignment(at: TableCell(0, 0)))
    XCTAssertNil(block.tableFormat.alignment(at: TableCell(-1, 0)))
    XCTAssertNil(block.tableFormat.alignment(at: TableCell(4, 0)))
    let legacy =
      "<!-- folio-table: {\"header\":\"both\",\"width\":400} -->\n| a | b |\n| --- | --- |"
    let previous = VisualDocument(legacy)
    XCTAssertEqual(previous.markdown, legacy)
    XCTAssertEqual(previous.blocks.first?.tableFormat.header, .both)
    XCTAssertNil(previous.blocks.first?.tableFormat.alignment(at: TableCell(0, 0)))
  }

  func testLargeAlignmentRangesRoundTripAndRejectExcessiveExpansion() throws {
    var format = TableFormat()
    for row in 0..<250 {
      for column in 0..<6 { format.setAlignment(.center, at: TableCell(row, column)) }
    }
    let comment = try XCTUnwrap(format.comment)
    XCTAssertLessThan(comment.utf8.count, 30_000)
    let decoded = try XCTUnwrap(TableFormat(comment: comment, rows: 250, columns: 6))
    XCTAssertEqual(decoded.alignment(at: TableCell(249, 5)), .center)
    let entries = (0..<11).map { "[\($0),0,10000]" }.joined(separator: ",")
    XCTAssertNil(
      TableFormat(
        comment: "<!-- folio-table: {\"alignments\":{\"center\":[\(entries)]}} -->",
        rows: 11, columns: 10000))
  }

  func testNoOpMovesDoNotRewriteMetadataOrTable() throws {
    let source =
      "<!-- folio-table: { \"header\": \"both\", \"width\":400 } -->\r\na | b\r\n--- | ---\r\nx | y"
    var document = VisualDocument(source)
    let id = try XCTUnwrap(document.blocks.first { $0.table != nil }?.id)
    for (axis, origin, boundary) in [
      (TableFormat.Axis.row, 0, 0), (.row, 0, 1), (.row, -1, 2), (.column, 1, 3), (.column, 0, -1),
    ] {
      document.update(id) { XCTAssertNil($0.moveTable(axis, from: origin, before: boundary)) }
      XCTAssertEqual(document.markdown, source)
    }
  }

  func testRaggedAndExtraRowsKeepTheirContentsDuringColumnMoves() throws {
    var document = VisualDocument(
      "A | B | C\n:--- | ---: | :---:\n| one |\n| # two | | three | extra |\n\nAfter")
    document.update(0) { XCTAssertEqual($0.moveTable(.column, from: 0, before: 3), 2..<3) }
    let table = try XCTUnwrap(VisualDocument(document.markdown).blocks.first?.table)
    XCTAssertEqual(table.columnCount, 3)
    XCTAssertEqual(table.cell(1, 2), "one")
    XCTAssertEqual(table.cell(2, 0), "")
    XCTAssertEqual(table.cell(2, 1), "three")
    XCTAssertEqual(table.cell(2, 2), "# two")
    XCTAssertTrue(document.markdown.contains("extra"))
    XCTAssertTrue(document.markdown.hasSuffix("\n\nAfter"))
  }

  func testReorderingEveryRowAndColumnPreservesValuesAndStyles() throws {
    for axis in [TableFormat.Axis.row, .column] {
      for origin in 0..<4 {
        for boundary in 0...4 where boundary != origin && boundary != origin + 1 {
          var document = VisualDocument(
            "| A | B | C | D |\n| :--- | ---: | :---: | --- |\n| a | b | c | d |\n| e | f | g | h |\n| i | j | k | l |"
          )
          var format = TableFormat()
          format.columnWeights = [100, 200, 300, 400]
          for row in 0..<4 {
            for column in 0..<4 {
              let cell = TableCell(row, column)
              if (row + column).isMultiple(of: 2) { format.setFill(.red, at: cell) }
              if (row + column).isMultiple(of: 3) { format.setAlignment(.center, at: cell) }
            }
          }
          document.update(0) { $0.setTableFormat(format) }
          let before = try XCTUnwrap(document.blocks.first?.table)
          var result: Range<Int>?
          document.update(0) { result = $0.moveTable(axis, from: origin, before: boundary) }
          let destination = boundary > origin ? boundary - 1 : boundary
          XCTAssertEqual(result, destination..<(destination + 1))
          let reopened = try XCTUnwrap(VisualDocument(document.markdown).blocks.first)
          let table = try XCTUnwrap(reopened.table)
          var order = Array(0..<4)
          order.remove(at: origin)
          order.insert(origin, at: destination)
          for row in 0..<4 {
            for column in 0..<4 {
              let oldRow = axis == .row ? order[row] : row
              let oldColumn = axis == .column ? order[column] : column
              XCTAssertEqual(table.cell(row, column), before.cell(oldRow, oldColumn))
              XCTAssertEqual(
                reopened.tableFormat.fill(at: TableCell(row, column)),
                format.fill(at: TableCell(oldRow, oldColumn)))
              XCTAssertEqual(
                reopened.tableFormat.alignment(at: TableCell(row, column)),
                format.alignment(at: TableCell(oldRow, oldColumn)))
            }
          }
          if axis == .column {
            XCTAssertEqual(
              reopened.tableFormat.columnWeights, order.map { format.columnWeights[$0] })
            for column in 0..<4 {
              XCTAssertEqual(table.alignment(column), before.alignment(order[column]))
            }
          }
        }
      }
    }
  }
}
