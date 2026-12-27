import CoreGraphics
import FolioCore
import XCTest

@testable import FolioApp

final class TableBorderDrawingTests: XCTestCase {
  private let cells = [
    TableBorderFrame(
      span: TableSpan(origin: TableCell(0, 0), rows: 1, columns: 1),
      rect: CGRect(x: 0, y: 0, width: 99, height: 37)),
    TableBorderFrame(
      span: TableSpan(origin: TableCell(0, 1), rows: 1, columns: 1),
      rect: CGRect(x: 100, y: 0, width: 100, height: 37)),
    TableBorderFrame(
      span: TableSpan(origin: TableCell(1, 0), rows: 1, columns: 1),
      rect: CGRect(x: 0, y: 38, width: 99, height: 45)),
    TableBorderFrame(
      span: TableSpan(origin: TableCell(1, 1), rows: 1, columns: 1),
      rect: CGRect(x: 100, y: 38, width: 100, height: 45)),
  ]

  private func edges(_ format: TableFormat, _ frames: [TableBorderFrame]? = nil)
    -> [TableBorderDrawing.Segment]
  {
    TableBorderDrawing.segments(frames: frames ?? cells, rows: 2, columns: 2, format: format)
  }

  func testSharedEdgesAppearOnceAndUseTableDefaults() {
    var format = TableFormat()
    format.innerBorder = TableBorder(color: .palette(.blue), width: 2)
    format.outerBorder = TableBorder(color: .palette(.red), width: 4)
    let segments = edges(format)
    XCTAssertEqual(segments.count, 12)
    let inner = segments.filter { !$0.style.outer }
    XCTAssertEqual(inner.count, 4)
    XCTAssertTrue(inner.allSatisfy { $0.style.color == .palette(.blue) && $0.style.width == 2 })
    XCTAssertEqual(inner.filter { $0.axis == .vertical }.map(\.start.x), [99.5, 99.5])
    XCTAssertEqual(inner.filter { $0.axis == .horizontal }.map(\.start.y), [37.5, 37.5])
    let outer = segments.filter(\.style.outer)
    XCTAssertTrue(outer.allSatisfy { $0.style.color == .palette(.red) && $0.style.width == 4 })
    XCTAssertTrue(
      outer.filter { $0.axis == .vertical && $0.boundary == 0 }
        .allSatisfy { $0.start.x == 2 })
    XCTAssertTrue(
      outer.filter { $0.axis == .vertical && $0.boundary == 2 }
        .allSatisfy { $0.start.x == 198 })
  }

  func testAdjacentCellOverridesResolveOnceAndAllowHiddenBorders() {
    var format = TableFormat()
    format.innerBorder = TableBorder(color: .ink, width: 1)
    format.setBorder(TableBorder(color: .palette(.red), width: 3), at: TableCell(0, 0))
    format.setBorder(TableBorder(color: .palette(.blue), width: 4), at: TableCell(0, 1))
    format.setBorder(TableBorder(width: 0), at: TableCell(1, 0))
    let lines = edges(format).filter { $0.axis == .vertical && $0.boundary == 1 }
    XCTAssertEqual(lines.count, 2)
    XCTAssertEqual(lines[0].style.color, .palette(.blue))
    XCTAssertEqual(lines[0].style.width, 4)
    XCTAssertEqual(lines[1].style.width, 0)
    XCTAssertEqual(lines[0].end.y, lines[1].start.y)
  }

  func testWidthAndColorOverridesAreIndependentAndTiesPreferBottomOrRight() {
    let color = TableBorder(color: .palette(.red))
    let thick = TableBorder(width: 3)
    let base = TableBorder(color: .ink, width: 1)
    let combined = TableBorderDrawing.resolve(before: color, after: thick, base: base, outer: false)
    XCTAssertEqual(combined.width, 3)
    XCTAssertEqual(combined.color, .palette(.red))
    let equal = TableBorderDrawing.resolve(
      before: TableBorder(color: .palette(.red), width: 3),
      after: TableBorder(color: .palette(.blue), width: 3), base: base, outer: false)
    XCTAssertEqual(equal.width, 3)
    XCTAssertEqual(equal.color, .palette(.blue))
    let reset = TableBorderDrawing.resolve(
      before: nil, after: nil, base: TableBorder(), outer: true)
    XCTAssertEqual(reset.width, 1)
    XCTAssertNil(reset.color)
    XCTAssertTrue(reset.outer)
  }

  @MainActor
  func testEditingOneCellInAStyledRangeUpdatesEverySideAfterReopening() throws {
    let pair = TableSpan(origin: TableCell(0, 0), rows: 2, columns: 2)
    let one = TableSpan(origin: pair.origin, rows: 1, columns: 1)
    var block = try XCTUnwrap(VisualDocument("| A | B |\n| --- | --- |\n| C | D |").blocks.first)
    func begin(_ area: TableSpan) -> TableBorderEdit {
      TableBorderEdit(
        TableSelection(area: area, format: block.tableFormat, rowCount: 2, columnCount: 2),
        scope: .cells)
    }
    let initial = begin(pair)
    initial.setColor(.palette(.blue))
    initial.setWidth(4)
    XCTAssertTrue(initial.apply(to: &block))
    let edit = begin(one)
    edit.setWidth(1)
    edit.setColor(.palette(.red))
    XCTAssertTrue(edit.apply(to: &block))
    let stored = try XCTUnwrap(VisualDocument(block.markdown).blocks.first)
    let sides = edges(stored.tableFormat).filter {
      $0.boundary < 2 && ($0.axis == .horizontal ? $0.start.x == 0 : $0.start.y == 0)
    }
    XCTAssertEqual(sides.count, 4)
    XCTAssertTrue(sides.allSatisfy { $0.style.width == 1 && $0.style.color == .palette(.red) })
    let other = stored.tableFormat.border(at: TableCell(0, 1))
    XCTAssertEqual(other, TableBorder(color: .palette(.blue), width: 4))
    let hide = begin(one)
    hide.setWidth(0)
    XCTAssertTrue(hide.apply(to: &block))
    XCTAssertEqual(edges(block.tableFormat).filter { $0.style.width == 0 }.count, 4)
  }

  func testOutsideCornersUseTheChosenStrokeAndStayInsideTheTable() throws {
    var format = TableFormat()
    format.outerBorder = TableBorder(color: .palette(.red), width: 4)
    let segments = edges(format)
    let paths = TableBorderDrawing.paths(segments: segments, size: CGSize(width: 200, height: 83))
    let style = TableBorderDrawing.Style(color: .palette(.red), width: 4, outer: true)
    let path = try XCTUnwrap(paths[style])
    XCTAssertEqual(path.boundingRect.minX, 2, accuracy: 0.01)
    XCTAssertEqual(path.boundingRect.minY, 2, accuracy: 0.01)
    XCTAssertEqual(path.boundingRect.maxX, 198, accuracy: 0.01)
    XCTAssertEqual(path.boundingRect.maxY, 81, accuracy: 0.01)
    var curves = 0
    path.cgPath.applyWithBlock { element in
      if element.pointee.type == .addQuadCurveToPoint { curves += 1 }
    }
    XCTAssertEqual(curves, 8, "both sides of all four corners should be drawn")
  }

  func testNoBorderIsAbsentFromPaths() {
    var format = TableFormat()
    format.innerBorder = TableBorder(width: 0)
    let paths = TableBorderDrawing.paths(
      segments: edges(format), size: CGSize(width: 200, height: 83))
    XCTAssertTrue(paths.keys.allSatisfy { $0.width > 0 })
    XCTAssertTrue(paths.keys.allSatisfy(\.outer))
  }

  func testMergedCellDoesNotDrawItsInternalBoundaryAndSharedSideSplits() {
    let merged = [
      TableBorderFrame(
        span: TableSpan(origin: TableCell(0, 0), rows: 2, columns: 1),
        rect: CGRect(x: 0, y: 0, width: 99, height: 83)),
      cells[1], cells[3],
    ]
    var format = TableFormat()
    format.merge(merged[0].span)
    format.setBorder(TableBorder(color: .palette(.red), width: 3), at: TableCell(0, 0))
    format.setBorder(TableBorder(color: .palette(.blue), width: 4), at: TableCell(1, 1))
    let segments = edges(format, merged)
    let middle = segments.filter { $0.axis == .horizontal && $0.boundary == 1 }
    XCTAssertEqual(middle.count, 1)
    XCTAssertEqual(middle[0].start.x, 99.5)
    XCTAssertEqual(middle[0].end.x, 200)
    let shared = segments.filter { $0.axis == .vertical && $0.boundary == 1 }
    XCTAssertEqual(shared.count, 2)
    XCTAssertEqual(shared.map(\.style.color), [.palette(.red), .palette(.blue)])
    XCTAssertEqual(shared.map(\.style.width), [3, 4])
  }
}
