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
}
