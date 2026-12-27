import FolioCore
import XCTest

@testable import FolioApp

@MainActor final class TableDragSelectionTests: XCTestCase {
  func testSelectionExpandsThroughIntersectingMergedCells() {
    let start = TableSpan(origin: TableCell(1, 1), rows: 2, columns: 2)
    let first = TableSpan(origin: TableCell(1, 0), rows: 1, columns: 2)
    let second = TableSpan(origin: TableCell(2, 0), rows: 2, columns: 1)
    let unrelated = TableSpan(origin: TableCell(3, 3), rows: 1, columns: 2)

    XCTAssertEqual(
      TableDragTracker.expanded(start, merges: [second, first, unrelated]),
      TableSpan(origin: TableCell(1, 0), rows: 3, columns: 3))
  }
}
