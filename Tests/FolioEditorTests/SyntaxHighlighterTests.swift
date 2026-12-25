import AppKit
import XCTest

@testable import FolioEditor

@MainActor final class SyntaxHighlighterTests: XCTestCase {
  private func color(_ word: String, in text: NSAttributedString) -> NSColor? {
    let range = (text.string as NSString).range(of: word)
    guard range.location != NSNotFound else { return nil }
    return text.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? NSColor
  }

  func testAliasesAndStringsAndMultilineComments() {
    let text = SyntaxHighlighter.attributedString(
      "const value = \"return\"\n/*\nreturn\n*/\nreturn value", language: "ts")
    XCTAssertNotEqual(color("const", in: text), NSColor.labelColor)
    XCTAssertNotEqual(color("\"return\"", in: text), color("const", in: text))
    let source = text.string as NSString
    let commentReturn = source.range(
      of: "return", options: [], range: source.range(of: "/*\nreturn\n*/"))
    XCTAssertEqual(
      text.attribute(.foregroundColor, at: commentReturn.location, effectiveRange: nil) as? NSColor,
      color("/*", in: text))
  }

  func testPlainAndUnknownLanguagesRemainPlain() {
    for language: String? in ["text", "plain", "unknown"] {
      let text = SyntaxHighlighter.attributedString("let value = 1", language: language)
      XCTAssertEqual(color("let", in: text), NSColor.labelColor)
    }
  }

  func testUntaggedFenceHighlightsCodeOnly() {
    let source = "let outside = 1\n```\nlet inside = \"return\"\n# return\n```\nlet after = 2"
    let view = MarkdownTextView(usingTextLayoutManager: true)
    view.string = source
    view.styleAll()
    let text = view.textStorage!
    let nsSource = source as NSString
    let inside = nsSource.range(of: "let inside")
    XCTAssertNotEqual(
      text.attribute(.foregroundColor, at: inside.location, effectiveRange: nil) as? NSColor,
      NSColor.labelColor)
    XCTAssertEqual(color("let outside", in: text), NoteTypography.textColor)
    XCTAssertEqual(color("let after", in: text), NoteTypography.textColor)
    XCTAssertNotEqual(color("\"return\"", in: text), color("let inside", in: text))
    XCTAssertNotEqual(color("# return", in: text), color("let inside", in: text))
  }

  func testMermaidDiagramKeywordsAndCommentsUseDifferentColors() {
    let text = SyntaxHighlighter.attributedString(
      "sequenceDiagram\n  %% 메모\n  participant A as 작성자", language: "Mermaid")
    XCTAssertNotEqual(color("sequenceDiagram", in: text), NSColor.labelColor)
    XCTAssertEqual(color("participant", in: text), color("sequenceDiagram", in: text))
    XCTAssertNotEqual(color("%%", in: text), color("participant", in: text))
  }

  func testMissingLanguageUsesCommonTokens() {
    for language: String? in [nil, "", "  "] {
      let text = SyntaxHighlighter.attributedString("let value = 1", language: language)
      XCTAssertNotEqual(color("let", in: text), NSColor.labelColor)
    }
  }

  func testFenceRequiresMatchingLengthAndEmptyClosingSuffix() {
    let source =
      "````swift\nlet first = 1\n```\nlet second = 2\n````suffix\nlet third = 3\n````\nlet outside = 4"
    let view = MarkdownTextView(usingTextLayoutManager: true)
    view.string = source
    view.styleAll()
    let text = view.textStorage!
    XCTAssertNotEqual(color("let second", in: text), NSColor.labelColor)
    XCTAssertNotEqual(color("let third", in: text), NSColor.labelColor)
    XCTAssertEqual(color("let outside", in: text), NoteTypography.textColor)
  }

  func testSourceOnlyHighlightsInsideTaggedFence() {
    let text = "let outside = 1\n`let inline`\n```swift\nlet inside = 1\n```\nlet after = 2"
    let view = MarkdownTextView(usingTextLayoutManager: true)
    view.string = text
    view.styleAll()
    let storage = view.textStorage!
    XCTAssertEqual(color("outside", in: storage), NoteTypography.textColor)
    XCTAssertEqual(color("inline", in: storage), NoteTypography.textColor)
    let source = text as NSString
    let inside = source.range(of: "let inside")
    XCTAssertNotEqual(
      storage.attribute(.foregroundColor, at: inside.location, effectiveRange: nil) as? NSColor,
      NSColor.labelColor)
    XCTAssertEqual(color("after", in: storage), NoteTypography.textColor)
  }
}
