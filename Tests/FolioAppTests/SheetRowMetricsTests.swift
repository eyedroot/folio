import AppKit
import FolioSheets
import XCTest

@testable import FolioApp

final class SheetRowMetricsTests: XCTestCase {
  func testVariableHeightsDriveHitTestingAndVisibleRows() {
    let metrics = SheetGridMetrics(
      columnCount: 3, rowCount: 5, columnWidths: [:], rowHeights: [0: 40, 2: 16, 4: 60])
    XCTAssertEqual((0...5).map(metrics.rowOffset), [0, 40, 66, 82, 108, 168])
    XCTAssertEqual((0..<5).map { metrics.height(of: $0) }, [40, 26, 16, 26, 60])
    XCTAssertEqual(
      metrics.cellRect(CellAddress("B3")!), NSRect(x: 112, y: 66, width: 112, height: 16))
    XCTAssertEqual(metrics.address(at: NSPoint(x: 0, y: 39.999)), CellAddress("A1"))
    XCTAssertEqual(metrics.address(at: NSPoint(x: 0, y: 40)), CellAddress("A2"))
    XCTAssertEqual(metrics.address(at: NSPoint(x: 0, y: 82)), CellAddress("A4"))
    XCTAssertNil(metrics.address(at: NSPoint(x: 0, y: 168)))
    XCTAssertEqual(metrics.visibleRows(in: NSRect(x: 0, y: 40, width: 1, height: 42)), 1..<3)
    XCTAssertEqual(metrics.visibleRows(in: NSRect(x: 0, y: 39, width: 1, height: 2)), 0..<2)
    XCTAssertEqual(
      metrics.selectionRect(from: CellAddress("B2")!, to: CellAddress("A4")!),
      NSRect(x: 0, y: 40, width: 224, height: 68))
  }

  func testSparseHeightsAtExcelLimit() {
    let last = CellAddress.rowCount - 1
    let metrics = SheetGridMetrics(
      columnCount: 1, rowCount: CellAddress.rowCount, columnWidths: [:],
      rowHeights: [1: 300, last: 400, -1: 40, last + 1: 90, 4: .infinity])
    XCTAssertEqual(metrics.rowOffset(last), CGFloat(last) * 26 + 274)
    XCTAssertEqual(metrics.height, CGFloat(CellAddress.rowCount) * 26 + 274 + 374)
    XCTAssertEqual(metrics.height(of: last), 400)
    XCTAssertEqual(metrics.address(at: NSPoint(x: 0, y: metrics.height - 1))?.row, last)
    XCTAssertEqual(
      metrics.visibleRows(in: NSRect(x: 0, y: metrics.height - 200, width: 1, height: 200)),
      last..<(last + 1))
  }
}
