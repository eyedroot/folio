import XCTest

@testable import FolioCore

final class TextDiffTests: XCTestCase {
  func testCountsAndMarksOnlyTheChangedPartOfALine() {
    let diff = TextDiff(old: "# 여행\n기차 9시\n숙소\n", new: "# 여행\n기차 10시\n숙소\n지도\n")
    XCTAssertEqual(diff.lines.map(\.kind), [.same, .removed, .added, .same, .added])
    XCTAssertEqual(diff.added, 2)
    XCTAssertEqual(diff.removed, 1)
    XCTAssertEqual(diff.lines[1].changed, 3..<4)
    XCTAssertEqual(diff.lines[2].changed, 3..<5)
    XCTAssertEqual(diff.lines[4].new, 3)
    XCTAssertNil(diff.lines[4].old)
  }

  func testEdgesDoNotInventChanges() {
    XCTAssertTrue(TextDiff(old: "", new: "").lines.isEmpty)
    XCTAssertEqual(TextDiff(old: "a\r\nb", new: "a\nb\n").added, 0)
    XCTAssertEqual(TextDiff(old: "", new: "a\nb").added, 2)
    XCTAssertEqual(TextDiff(old: "a\nb", new: "").removed, 2)
  }

  func testApplyingTheStepsRebuildsBothSides() {
    let old = (0..<600).map { "줄 \($0 % 37)" }
    let new = (0..<640).map { $0 % 9 == 0 ? "새 줄 \($0)" : "줄 \($0 % 41)" }
    let rewritten = (0..<1500).map { "완전히 다른 \($0)" }
    for (before, after) in [(old, new), (new, old), (rewritten, old + old), ([], new)] {
      let lines = TextDiff(oldLines: before, newLines: after).lines
      XCTAssertEqual(lines.filter { $0.kind != .added }.map(\.text), before)
      XCTAssertEqual(lines.filter { $0.kind != .removed }.map(\.text), after)
    }
  }

  func testFoldsUnchangedLinesAwayFromChanges() {
    var kinds = [TextDiff.Kind](repeating: .same, count: 12)
    kinds[5] = .added
    XCTAssertEqual(
      DiffRow.rows(kinds, context: 2),
      [.fold(0..<3), .item(3), .item(4), .item(5), .item(6), .item(7), .fold(8..<12)])
    XCTAssertEqual(DiffRow.rows([.same, .added], context: 0), [.item(0), .item(1)])
  }
}
