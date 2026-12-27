import FolioSheets
import XCTest

@testable import FolioApp

@MainActor final class SheetFillHandleTests: XCTestCase {
  func testDragChoosesOneAxisOutsideTheSelection() {
    let first = CellAddress("B2")!
    let last = CellAddress("C3")!
    func target(_ pointer: String) -> CellAddress? {
      SheetFillHandle.target(first: first, last: last, pointer: CellAddress(pointer)!)
    }
    XCTAssertNil(target("B2"))
    XCTAssertNil(target("C3"))
    XCTAssertEqual(target("C6"), CellAddress("B6"))
    XCTAssertEqual(target("F3"), CellAddress("F2"))
    XCTAssertEqual(target("A1"), CellAddress("B1"))
    XCTAssertEqual(target("F1"), CellAddress("F2"))
    XCTAssertEqual(target("A6"), CellAddress("B6"))
  }

  func testReversedSelectionHasTheSameDirection() {
    XCTAssertEqual(
      SheetFillHandle.target(
        first: CellAddress("C3")!, last: CellAddress("B2")!, pointer: CellAddress("C6")!),
      CellAddress("B6"))
  }
}
