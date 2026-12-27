import AppKit
import XCTest

@testable import FolioApp

final class NoteListSelectionTests: XCTestCase {
  private let files = ["Pinned.md", "Work/A.md", "Home/B.md", "Home/C.PDF", "D.md"]

  func testCommandClickTogglesAndNeverFallsBackAfterRemovingTheLastItem() {
    var selection = NoteListSelection()
    selection.click(files[2], current: files[0], order: files, modifiers: .command)
    XCTAssertEqual(selection.paths, [files[0], files[2]])
    selection.click(files[0], current: files[0], order: files, modifiers: .command)
    XCTAssertEqual(selection.paths, [files[2]])
    selection.click(files[2], current: files[0], order: files, modifiers: .command)
    XCTAssertEqual(selection.paths, [])
    XCTAssertTrue(selection.targets(current: files[0]).isEmpty)
  }

  func testShiftSelectionUsesTheDisplayedOrderAndCanShrinkAndExtend() {
    var selection = NoteListSelection()
    selection.click(files[0], current: files[2], order: files, modifiers: .shift)
    XCTAssertEqual(selection.paths, Set(files[0...2]))
    selection.click(files[1], current: files[2], order: files, modifiers: .shift)
    XCTAssertEqual(selection.paths, Set(files[1...2]))
    selection.click(files[4], current: files[2], order: files, modifiers: .shift)
    XCTAssertEqual(selection.paths, Set(files[2...4]))
    selection.click(files[0], current: files[2], order: files, modifiers: .command)
    selection.click(files[1], current: files[2], order: files, modifiers: [.shift, .command])
    XCTAssertEqual(selection.paths, Set(files))
  }

  func testUnselectedContextRowOnlyTargetsItselfAndSelectionDoesNotLeakToAnotherScope() {
    var selection = NoteListSelection()
    selection.click(files[2], current: files[0], order: files, modifiers: .command)
    XCTAssertEqual(selection.targets(current: files[0], clicked: files[2]), [files[0], files[2]])
    XCTAssertEqual(selection.targets(current: files[0], clicked: files[3]), [files[3]])
    selection.retainVisible { $0.hasPrefix("Home/") }
    XCTAssertEqual(selection.paths, [files[2]])
    selection.retainVisible { _ in false }
    XCTAssertEqual(selection.targets(current: files[0]), [])
    XCTAssertNil(selection.lead)
  }

  func testSelectAllAndRangeSelectionAfterResorting() {
    var selection = NoteListSelection()
    selection.selectAll(files, current: files[2])
    XCTAssertEqual(selection.paths, Set(files))
    XCTAssertEqual(selection.lead, files[2], "Selecting the list should keep the open row in view")
    let sorted = [files[0], files[2], files[4], files[1], files[3]]
    selection.click(files[1], current: files[2], order: sorted, modifiers: .shift)
    XCTAssertEqual(selection.paths, Set(sorted[1...3]))
    selection.click(files[0], current: files[2], order: sorted, modifiers: [])
    XCTAssertEqual(selection.paths, nil)
  }
}
