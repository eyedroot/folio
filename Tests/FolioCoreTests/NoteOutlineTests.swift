import XCTest

@testable import FolioCore

final class NoteOutlineTests: XCTestCase {
  func testHeadingsKeepLinesOfTheFile() throws {
    let text =
      "---\r\ntitle: 계획\r\n---\r\n# 계획\r\n\r\n```\r\n# 코드\r\n```\r\n## 월요일\r\n- [ ] 전화\r\n  - [x] 번호 확인\r\n\r\n밑줄 제목\r\n---\r\n본문\r\n# 끝"
    let outline = NoteOutline(text)
    XCTAssertEqual(outline.headings.map(\.title), ["계획", "월요일", "밑줄 제목", "끝"])
    XCTAssertEqual(outline.headings.map(\.line), [4, 9, 13, 16])
    XCTAssertEqual(outline.headings.map(\.bodyLine), [5, 10, 15, 17])
    XCTAssertEqual(outline.headings.map(\.endLine), [15, 12, 15, 16])
    XCTAssertEqual(outline.tasks.map(\.line), [10, 11])
    XCTAssertEqual(outline.tasks.map(\.text), ["전화", "번호 확인"])
    XCTAssertEqual(outline.tasks.map(\.done), [false, true])
    XCTAssertEqual(outline.tasks[0].heading, "월요일")
    XCTAssertEqual(
      NoteOutline.settingTask(text, line: 10, done: true),
      text.replacingOccurrences(of: "- [ ] 전화", with: "- [x] 전화"))
    XCTAssertNil(NoteOutline.settingTask(text, line: 7, done: true))
  }

  func testHeadingPathTellsEqualTitlesApart() {
    let outline = NoteOutline("# 가\n## 메모\n# 나\n## 메모\n### 메모\n")
    XCTAssertEqual(outline.headings(matching: "메모").count, 3)
    XCTAssertEqual(outline.headings(matching: "가 > 메모").map(\.line), [2])
    XCTAssertEqual(outline.headings(matching: "나 > 메모 > 메모").map(\.line), [5])
    XCTAssertTrue(outline.headings(matching: "다").isEmpty)
  }

  func testTagsComeFromTextAndProperties() {
    let text = """
      ---
      tags: [여행, "일본/교토"]
      ---
      # 제목
      #할일 그리고 `#코드` 와 a#b, #2026 (#project/a)
      ```
      #comment
      ```
      """
    XCTAssertEqual(NoteOutline.tags(text), ["여행", "일본/교토", "할일", "project/a"])
  }

  func testPropertiesChangeWithoutTouchingOthers() throws {
    let text =
      "---\n# 설명\ntitle: \"가: 나\"\ntags:\n  - 하나\n  - 둘\nnested:\n  a: 1\n---\n\n본문\n"
    let front = try XCTUnwrap(FrontMatter(text))
    XCTAssertEqual(front.properties.map(\.key), ["title", "tags", "nested"])
    XCTAssertEqual(front.properties[0].values, ["가: 나"])
    XCTAssertEqual(front.properties[1].values, ["하나", "둘"])
    let changed = try XCTUnwrap(
      FrontMatter.updating(
        text, [("tags", .list(["셋"])), ("status", .scalar("yes")), ("title", nil)]))
    XCTAssertEqual(
      changed,
      "---\n# 설명\ntags:\n  - 셋\nnested:\n  a: 1\nstatus: \"yes\"\n---\n\n본문\n")
    XCTAssertEqual(
      FrontMatter.updating("본문", [("count", .literal("3"))]), "---\ncount: 3\n---\n본문")
    XCTAssertNil(FrontMatter.updating("---\na: 1\na: 2\n---\n", [("a", .scalar("3"))]))
  }
}
