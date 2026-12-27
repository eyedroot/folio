import AppKit
import FolioCore
import FolioStrings
import SwiftUI
import XCTest

@testable import FolioApp

private struct CellFrames: PreferenceKey {
  static let defaultValue: [Int: CGRect] = [:]
  static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
    value.merge(nextValue(), uniquingKeysWith: { _, next in next })
  }
}

@MainActor private final class FrameCapture {
  var frames: [Int: CGRect] = [:]
}

@MainActor final class TableGridTests: XCTestCase {
  func testWeightedWidthsRespectMinimumAndAvailableWidth() {
    let widths = TableGeometry.widths(count: 3, total: 300, weights: [1, 1, 8])
    XCTAssertEqual(widths[0], 60, accuracy: 0.001)
    XCTAssertEqual(widths[1], 60, accuracy: 0.001)
    XCTAssertEqual(widths[2], 180, accuracy: 0.001)
    XCTAssertEqual(TableGeometry.widths(count: 2, total: 50, weights: []), [60, 60])
    XCTAssertEqual(TableGeometry.widths(count: 2, total: 200, weights: [0, 2]), [100, 100])
    XCTAssertEqual(TableGeometry.widths(count: 0, total: 200, weights: []), [])
  }

  func testResizeChangesOnlyAdjacentColumnsAndClampsBothDirections() {
    XCTAssertEqual(TableGeometry.resized([100, 100, 100], divider: 1, delta: 100), [100, 140, 60])
    XCTAssertEqual(
      TableGeometry.resized([100, 100, 100], divider: 1, delta: -100), [100, 60, 140])
    XCTAssertEqual(TableGeometry.resized([100, 100], divider: 2, delta: 20), [100, 100])
  }

  func testRenderedSpansHaveEnoughHeightAndOnePointGaps() async throws {
    _ = NSApplication.shared
    let spans = [
      TableSpan(origin: TableCell(0, 0), rows: 2, columns: 2),
      TableSpan(origin: TableCell(0, 2), rows: 1, columns: 1),
      TableSpan(origin: TableCell(1, 2), rows: 1, columns: 1),
      TableSpan(origin: TableCell(2, 0), rows: 1, columns: 3),
    ]
    let received = expectation(description: "Rendered cell frames")
    let capture = FrameCapture()
    let grid = TableGrid(spans: spans, rows: 3, widths: [100, 100, 100], minimumHeight: 20) {
      ForEach(0..<4) { index in
        Color.clear.frame(height: [100, 30, 40, 25][index])
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background {
            GeometryReader { geometry in
              Color.clear.preference(
                key: CellFrames.self, value: [index: geometry.frame(in: .named("grid"))])
            }
          }
      }
    }
    .coordinateSpace(name: "grid")
    .onPreferenceChange(CellFrames.self) { value in
      Task { @MainActor in
        if value.count == 4 && capture.frames.isEmpty {
          capture.frames = value
          received.fulfill()
        }
      }
    }
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled],
      backing: .buffered, defer: false)
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }
    window.contentView = NSHostingView(rootView: grid.fixedSize())
    window.orderBackOnBuiltInDisplay()
    await fulfillment(of: [received], timeout: 3)
    let merged = try XCTUnwrap(capture.frames[0])
    let upper = try XCTUnwrap(capture.frames[1])
    let lower = try XCTUnwrap(capture.frames[2])
    let bottom = try XCTUnwrap(capture.frames[3])
    XCTAssertEqual(merged.width, 199, accuracy: 0.5)
    XCTAssertGreaterThanOrEqual(merged.height, 100)
    XCTAssertGreaterThanOrEqual(upper.height, 30)
    XCTAssertGreaterThanOrEqual(lower.height, 40)
    XCTAssertGreaterThanOrEqual(bottom.height, 25)
    XCTAssertEqual(upper.minX - merged.maxX, 1, accuracy: 0.5)
    XCTAssertEqual(lower.minY - upper.maxY, 1, accuracy: 0.5)
    XCTAssertEqual(bottom.minY - merged.maxY, 1, accuracy: 0.5)
    XCTAssertEqual(bottom.width, 300, accuracy: 0.5)
  }

  func testMergeCanExtendASelectionButCannotCutOtherMerges() throws {
    let cell = TableCell(0, 0)
    let top = TableSpan(origin: cell, rows: 1, columns: 2)
    var format = try XCTUnwrap(TableFormat().merging(top, rows: 3, columns: 3))
    XCTAssertEqual(format.visibleSpans(rows: 3, columns: 3).count, 8)
    XCTAssertNil(
      format.merging(TableSpan(origin: TableCell(0, 1), rows: 2, columns: 1), rows: 3, columns: 3))
    XCTAssertNil(format.merging(TableSpan(origin: cell, rows: 4, columns: 3), rows: 3, columns: 3))
    let area = TableSpan(origin: cell, rows: 2, columns: 2)
    format = try XCTUnwrap(format.merging(area, rows: 3, columns: 3))
    XCTAssertEqual(format.visibleSpans(rows: 3, columns: 3).count, 6)
    format = format.filling(area, with: .green)
    format.unmerge(at: TableCell(1, 1))
    XCTAssertTrue(format.merges.isEmpty)
    XCTAssertTrue(area.cells.allSatisfy { format.fill(at: $0) == .green })
    XCTAssertNil(format.fill(at: TableCell(2, 2)))
  }

  func testInspectorRendersWithMergedCells() async throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    let span = TableSpan(origin: TableCell(1, 1), rows: 1, columns: 2)
    var style = TableFormat().filling(span, with: .blue)
    style.merge(span)
    style.banded = true
    style.header = .both
    let inspector = TableInspector(
      selection: TableSelection(area: span, format: style, rowCount: 4, columnCount: 4),
      shownWidth: 595,
      maximumWidth: 800, textWidth: 595, placement: nil, alignment: .left,
      tint: .teal, update: { _ in }, place: { _ in }, align: { _ in }, perform: { _ in },
      editBorders: { _ in })
    let host = NSHostingView(rootView: inspector.background(Color(nsColor: .windowBackgroundColor)))
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: host.fittingSize),
      styleMask: [.borderless], backing: .buffered, defer: false)
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    try await Task.sleep(for: .milliseconds(250))
    host.layoutSubtreeIfNeeded()
    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
      to: URL(filePath: output).appending(path: "Table-Inspector.png"))
  }

  func testTableSelectionMenuAppliesToTheWholeRangeAndKeepsATable() throws {
    let source = "| 이름 | 월 | 화 |\n| --- | --- | --- |\n| 개발 | 구현 | 검토 |\n| 운영 | 공지 | 배포 |"
    let region = TableSpan(origin: TableCell(1, 1), rows: 2, columns: 2)
    let selection = TableSelection(area: region, format: TableFormat(), rowCount: 3, columnCount: 3)
    let menu = selection.menu(perform: { _ in }, inspect: { _ in })
    XCTAssertNotNil(menu.item(withTitle: L("Delete Rows (\(2))")))
    XCTAssertNotNil(menu.item(withTitle: L("Delete Columns (\(2))")))
    XCTAssertTrue(try XCTUnwrap(menu.item(withTitle: L("Merge Cells"))).isEnabled)
    XCTAssertFalse(try XCTUnwrap(menu.item(withTitle: L("Unmerge Cells"))).isEnabled)
    for command in [TableCommand.deleteRows, .deleteColumns] {
      var block = try XCTUnwrap(VisualDocument(source).blocks.first)
      let focus = selection.apply(command, to: &block)
      let table = try XCTUnwrap(VisualDocument(block.markdown).blocks.first?.table)
      XCTAssertEqual(focus, command == .deleteRows ? TableCell(0, 1) : TableCell(1, 0))
      XCTAssertEqual(table.rowCount, command == .deleteRows ? 1 : 3)
      XCTAssertEqual(table.columnCount, command == .deleteColumns ? 1 : 3)
      XCTAssertFalse(block.markdown.contains("구현"))
      XCTAssertFalse(block.markdown.contains("배포"))
      XCTAssertEqual(table.cell(0, 0), "이름")
      let remaining = TableSelection(
        area: TableSpan(origin: TableCell(0, 0), rows: 1, columns: 1),
        format: block.tableFormat, rowCount: table.rowCount, columnCount: table.columnCount)
      let next = remaining.menu(perform: { _ in }, inspect: { _ in })
      XCTAssertFalse(try XCTUnwrap(next.item(withTitle: remaining.title(command))).isEnabled)
      let before = block.markdown
      XCTAssertNil(remaining.apply(command, to: &block))
      XCTAssertEqual(block.markdown, before)
    }
  }

  func testCellAlignmentMenuAppliesAndResetsTheSelectedCells() throws {
    _ = NSApplication.shared
    let source = "| A | B | C |\r\n| --- | :---: | ---: |\r\n| a | b | c |\r\n| d | e | f |"
    let area = TableSpan(origin: TableCell(1, 1), rows: 2, columns: 2)
    var block = try XCTUnwrap(VisualDocument(source).blocks.first)
    let selection = TableSelection(
      area: area, format: block.tableFormat, rowCount: 3, columnCount: 3)
    var commands: [TableCommand] = []
    let menu = selection.menu(perform: { commands.append($0) }, inspect: { _ in })
    let align = try XCTUnwrap(menu.item(withTitle: L("Cell alignment"))?.submenu)
    XCTAssertEqual(try XCTUnwrap(align.item(withTitle: L("Default"))).state, .on)
    let center = try XCTUnwrap(align.item(withTitle: MediaAlignment.center.name))
    XCTAssertEqual(center.state, .off)
    align.performActionForItem(at: align.index(of: center))
    XCTAssertEqual(commands, [.align(.center)])
    XCTAssertNil(selection.apply(try XCTUnwrap(commands.last), to: &block))
    XCTAssertTrue(area.cells.allSatisfy { block.tableFormat.alignment(at: $0) == .center })
    XCTAssertNil(block.tableFormat.alignment(at: TableCell(0, 0)))
    let reopened = try XCTUnwrap(VisualDocument(block.markdown).blocks.first)
    XCTAssertEqual(reopened.table?.alignment(1), .center)
    XCTAssertEqual(reopened.table?.alignment(2), .right)
    XCTAssertEqual(reopened.tableFormat, block.tableFormat)
    let centered = TableSelection(
      area: area, format: block.tableFormat, rowCount: 3, columnCount: 3)
    XCTAssertTrue(centered.isAligned(.center))
    XCTAssertFalse(centered.isAligned(nil))
    let centeredMenu = centered.menu(perform: { commands.append($0) }, inspect: { _ in })
    let centeredAlign = try XCTUnwrap(centeredMenu.item(withTitle: L("Cell alignment"))?.submenu)
    XCTAssertEqual(
      try XCTUnwrap(centeredAlign.item(withTitle: MediaAlignment.center.name)).state, .on)
    let reset = try XCTUnwrap(centeredAlign.item(withTitle: L("Default")))
    centeredAlign.performActionForItem(at: centeredAlign.index(of: reset))
    XCTAssertEqual(commands.last, .align(nil))
    XCTAssertNil(centered.apply(try XCTUnwrap(commands.last), to: &block))
    XCTAssertEqual(block.markdown, source)
  }

  func testMixedAndMergedCellAlignmentPreservesSelectionAndRejectsStaleActions() throws {
    let source = "| A | B | C |\n| --- | --- | --- |\n| a | b | c |\n| d | e | f |"
    var block = try XCTUnwrap(VisualDocument(source).blocks.first)
    let area = TableSpan(origin: TableCell(1, 1), rows: 1, columns: 2)
    var format = block.tableFormat
    format.merge(area)
    format.setAlignment(.left, at: TableCell(1, 1))
    block.setTableFormat(format)
    let selection = TableSelection(area: area, format: format, rowCount: 3, columnCount: 3)
    XCTAssertFalse(selection.isAligned(.left))
    XCTAssertFalse(selection.isAligned(nil))
    let menu = selection.menu(perform: { _ in }, inspect: { _ in })
    let alignment = try XCTUnwrap(menu.item(withTitle: L("Cell alignment"))?.submenu)
    for title in [
      L("Default"), MediaAlignment.left.name, MediaAlignment.center.name, MediaAlignment.right.name,
    ] {
      XCTAssertEqual(try XCTUnwrap(alignment.item(withTitle: title)).state, .off)
    }
    XCTAssertNil(selection.apply(.align(.right), to: &block))
    XCTAssertTrue(area.cells.allSatisfy { block.tableFormat.alignment(at: $0) == .right })
    XCTAssertEqual(block.tableFormat.merges, [area])
    let previous = block.markdown
    XCTAssertNil(selection.apply(.align(.center), to: &block))
    XCTAssertEqual(block.markdown, previous)
    let invalid = TableSelection(
      area: TableSpan(origin: TableCell(3, 0), rows: 1, columns: 1), format: block.tableFormat,
      rowCount: 3, columnCount: 3)
    XCTAssertFalse(invalid.canPerform(.align(.center)))
    XCTAssertNil(invalid.apply(.align(.center), to: &block))
    XCTAssertEqual(block.markdown, previous)
  }

  func testOversizedSelectionCannotWriteUnreadableAlignmentMetadata() {
    let region = TableSpan(origin: TableCell(0, 0), rows: 1000, columns: 100)
    var style = TableFormat()
    style.setAlignment(.right, at: TableCell(1000, 0))
    let other = TableSelection(area: region, format: style, rowCount: 1001, columnCount: 100)
    XCTAssertFalse(other.canPerform(.align(.center)))
    XCTAssertTrue(other.canPerform(.align(nil)))
    style.setAlignment(nil, at: TableCell(1000, 0))
    style.setAlignment(.left, at: TableCell(10, 3))
    let included = TableSelection(area: region, format: style, rowCount: 1001, columnCount: 100)
    XCTAssertTrue(included.canPerform(.align(.right)))
  }

  func testMenuInsertsOnEachSideOfTheSelection() throws {
    let source = "| a | b | c |\n| --- | --- | --- |\n| d | e | f |\n| g | h | i |"
    let area = TableSpan(origin: TableCell(1, 1), rows: 1, columns: 1)
    let selection = TableSelection(area: area, format: TableFormat(), rowCount: 3, columnCount: 3)
    for (command, inserted, original) in [
      (TableCommand.addRowAbove, TableCell(1, 1), TableCell(2, 1)),
      (.addRowBelow, TableCell(2, 1), TableCell(1, 1)),
      (.addColumnLeft, TableCell(1, 1), TableCell(1, 2)),
      (.addColumnRight, TableCell(1, 2), TableCell(1, 1)),
    ] {
      var block = try XCTUnwrap(VisualDocument(source).blocks.first)
      XCTAssertEqual(selection.apply(command, to: &block), inserted)
      let table = try XCTUnwrap(VisualDocument(block.markdown).blocks.first?.table)
      XCTAssertEqual(table.cell(inserted.row, inserted.column), "")
      XCTAssertEqual(table.cell(original.row, original.column), "e")
      XCTAssertEqual(table.cell(table.rowCount - 1, table.columnCount - 1), "i")
    }
  }
}
