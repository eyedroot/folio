import XCTest

@testable import FolioCore

final class NoteTitleTests: XCTestCase {
  func testReplacesHeadingWithoutChangingFrontMatterOrLineEndings() throws {
    let text = "---\r\nalias: Example\r\n---\r\n\r\n# Old *title*\r\nBody\r\n"
    XCTAssertEqual(
      try NoteTitle.replacing(in: text, with: "New title"),
      "---\r\nalias: Example\r\n---\r\n\r\n# New title\r\nBody\r\n")
  }

  func testSkipsCommentsAndFencedCode() throws {
    let text = "<!--\n# Hidden\n-->\n```md\n# Code\n```\n# Real\nTail\n"
    XCTAssertEqual(
      try NoteTitle.replacing(in: text, with: "New"),
      "<!--\n# Hidden\n-->\n```md\n# Code\n```\n# New\nTail\n")
  }

  func testReplacesSetextHeadingKeepingUnderline() throws {
    XCTAssertEqual(
      try NoteTitle.replacing(in: "Old\n===\nBody\n", with: "New"),
      "New\n===\nBody\n")
  }

  func testInsertsAfterFrontMatterAndEscapesMarkdown() throws {
    XCTAssertEqual(
      try NoteTitle.replacing(in: "---\na: b\n---\nBody\n", with: "A * B"),
      "---\na: b\n---\n# A \\* B\n\nBody\n")
  }

  func testRejectsInvalidAndUnsafeInput() {
    for title in ["", " two", "a\nb", "`code`"] {
      XCTAssertThrowsError(try NoteTitle.replacing(in: "# Old\n", with: title))
    }
    XCTAssertThrowsError(try NoteTitle.replacing(in: "---\na: b\n", with: "New"))
    XCTAssertThrowsError(try NoteTitle.replacing(in: "> # Old\n", with: "New"))
    XCTAssertThrowsError(try NoteTitle.replacing(in: "# Old <!-- keep -->\n", with: "New"))
  }

  func testFileNameFollowsOnlyTheTitleItCameFrom() {
    func stem(_ path: String, _ old: String, _ new: String) -> String? {
      Vault.fileStem(path, matching: old, changedTo: new)
    }
    XCTAssertEqual(stem("일/Se.md", "# Se", "# Security Key"), "Security Key")
    XCTAssertEqual(stem("Se 2.md", "# Se", "# 보안: 키/변경"), "보안  키 변경")
    XCTAssertEqual(stem("회의".decomposedStringWithCanonicalMapping + ".md", "# 회의", "# 일정"), "일정")
    XCTAssertNil(stem("Se.md", "# Se", "# Se\n\n본문"), "the title stayed the same")
    XCTAssertNil(stem("Se.md", "# Se", "본문만"), "a deleted title does not rename the file")
    XCTAssertNil(stem("Set.md", "# Se", "# 새 제목"))
    XCTAssertNil(stem("Se 초안.md", "# Se", "# 새 제목"))
  }
}
