import XCTest

@testable import FolioCore

final class HeadingFoldsTests: XCTestCase {
  private let text =
    "# 제목\n\n도입\n\n## 준비\n\n가\n\n### `mc` 로 **세부** \\*보기*\n\n나\n\n## 실행\n\n다\n\n## 준비\n\n라\n\n## 빈 제목"

  func testASectionEndsAtTheNextHeadingOfItsLevel() throws {
    let document = ReadingDocument(text)
    let blocks = document.records.map(\.block)
    let folds = HeadingFolds(document)
    func index(_ title: String, last: Bool = false) throws -> Int {
      func matches(_ block: ReadingBlock) -> Bool {
        if case .heading(_, title) = block { true } else { false }
      }
      return try XCTUnwrap(
        last ? blocks.lastIndex(where: matches) : blocks.firstIndex(where: matches))
    }
    let first = try index("준비")
    let detail = try XCTUnwrap(
      blocks.firstIndex { if case .heading(3, _) = $0 { true } else { false } })
    let second = try index("준비", last: true)
    XCTAssertNil(folds.bodies[try index("제목")], "the title does not fold the whole note")
    XCTAssertNil(folds.bodies[try index("빈 제목")])
    XCTAssertEqual(folds.bodies[first], first + 1..<(try index("실행")))
    XCTAssertEqual(folds.bodies[detail], detail + 1..<(try index("실행")))
    XCTAssertNotEqual(folds.keys[first], folds.keys[second], "equal titles fold separately")

    let folded: Set<String> = [try XCTUnwrap(folds.keys[first])]
    XCTAssertEqual(folds.hidden(folded), IndexSet(integersIn: first + 1..<(try index("실행"))))
    XCTAssertEqual(folds.hidden([]), [])
    XCTAssertEqual(
      folds.headings(above: detail + 1),
      [try XCTUnwrap(folds.keys[first]), try XCTUnwrap(folds.keys[detail])])
  }

  func testReadingAndVisualEditingShareTheirFolds() {
    let reading = HeadingFolds(ReadingDocument(text))
    let visual = HeadingFolds(VisualDocument(text))
    XCTAssertEqual(Set(reading.keys.values), Set(visual.keys.values))
    XCTAssertEqual(reading.keys.count, 5)
  }
}
