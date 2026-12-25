import AppKit
import XCTest

@testable import FolioEditor

@MainActor final class MarkdownEditorTests: XCTestCase {
  private func editor(_ text: String) -> MarkdownTextView {
    let view = MarkdownTextView(usingTextLayoutManager: true)
    view.isEditable = true
    view.string = text
    return view
  }

  func testHighlightWrapsAndUnwrapsKoreanSelection() {
    let view = editor("앞 한글 뒤")
    view.setSelectedRange(NSRange(location: 2, length: 2))
    view.performEditorAction(.highlight)
    XCTAssertEqual(view.string, "앞 ==한글== 뒤")
    XCTAssertEqual(view.selectedRange(), NSRange(location: 4, length: 2))
    view.performEditorAction(.highlight)
    XCTAssertEqual(view.string, "앞 한글 뒤")
  }

  func testListContinuationPreservesCRLFAndIncrementsNumber() {
    let view = editor("1. 첫 항목\r\n2. 다음")
    view.setSelectedRange(NSRange(location: 7, length: 0))
    view.insertNewline(nil)
    XCTAssertEqual(view.string, "1. 첫 항목\r\n2. \r\n2. 다음")
  }

  func testEmptyCheckboxEndsList() {
    let view = editor("- [ ] ")
    view.setSelectedRange(NSRange(location: 6, length: 0))
    view.insertNewline(nil)
    XCTAssertEqual(view.string, "")
  }

  func testStylingPreservesMarkdownAndDoesNotLinkFencedCode() {
    let text = "# 제목\n```\n[example](target)\n```\n[[실제]]"
    let view = editor(text)
    view.styleAll()
    XCTAssertEqual(view.string, text)
    let source = text as NSString
    XCTAssertNil(
      view.textStorage?.attribute(
        .link, at: source.range(of: "example").location, effectiveRange: nil))
    XCTAssertNotNil(
      view.textStorage?.attribute(.link, at: source.range(of: "실제").location, effectiveRange: nil))
  }

  func testMarkdownAndImageLinkTargetsReachCallback() {
    let text = "[link](folder/note.md) ![image](images/photo.png) [[wiki]]"
    let view = editor(text)
    view.styleAll()
    let coordinator = MarkdownEditor.Coordinator()
    var targets: [String] = []
    coordinator.onLink = { targets.append($0) }
    for label in ["link", "image", "wiki"] {
      let index = (text as NSString).range(of: label).location
      guard
        let target = view.textStorage?.attribute(.link, at: index, effectiveRange: nil) as? String
      else {
        XCTFail("Missing link for \(label)")
        continue
      }
      XCTAssertTrue(coordinator.textView(view, clickedOnLink: target, at: index))
    }
    XCTAssertEqual(targets, ["folder/note.md", "images/photo.png", "wiki"])
  }

  func testMaximumNumberedItemDoesNotOverflow() {
    let item = "\(Int.max). item"
    let view = editor(item)
    view.setSelectedRange(NSRange(location: (item as NSString).length, length: 0))
    view.insertNewline(nil)
    XCTAssertEqual(view.string, item + "\n\(Int.max). ")
  }

  func testHeadingAndCompletedCheckboxAppearance() {
    let text = "## Heading\n- [x] Done"
    let view = editor(text)
    view.styleAll()
    let source = text as NSString
    let font =
      view.textStorage?.attribute(
        .font, at: source.range(of: "Heading").location, effectiveRange: nil) as? NSFont
    XCTAssertEqual(font?.pointSize, 21)
    let marker =
      view.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
    XCTAssertEqual(marker, NSColor.tertiaryLabelColor)
    let strike =
      view.textStorage?.attribute(
        .strikethroughStyle, at: source.range(of: "Done").location, effectiveRange: nil) as? Int
    XCTAssertEqual(strike, NSUnderlineStyle.single.rawValue)
  }

  func testSourceTypographyKeepsBodyAndHeadingsLegibleWithoutChangingMarkdown() {
    let text = "# 제목\n본문 **강조**\n## 소제목"
    let view = editor(text)
    view.styleAll()
    let source = text as NSString
    for (word, size) in [("제목", 26.0), ("본문", 16.0), ("강조", 16.0), ("소제목", 21.0)] {
      let index = source.range(of: word).location
      let font = view.textStorage?.attribute(.font, at: index, effectiveRange: nil) as? NSFont
      XCTAssertEqual(font?.pointSize, CGFloat(size), word)
    }
    XCTAssertEqual(view.string, text)
  }

  func testCheckboxToggleOnEmptyLine() {
    let view = editor("")
    view.performEditorAction(.checkbox)
    XCTAssertEqual(view.string, "- [ ] ")
    view.setSelectedRange(NSRange(location: 6, length: 0))
    view.performEditorAction(.checkbox)
    XCTAssertEqual(view.string, "")
  }

  func testReturnPreservesCRLFInPlainParagraph() {
    let view = editor("first\r\nsecond")
    view.setSelectedRange(NSRange(location: 3, length: 0))
    view.insertNewline(nil)
    XCTAssertEqual(view.string, "fir\r\nst\r\nsecond")
  }

  func testCompositionReportsOnlyCommittedText() {
    let view = editor("")
    let coordinator = MarkdownEditor.Coordinator()
    var changes: [String] = []
    coordinator.onChange = { changes.append($0) }
    view.delegate = coordinator
    view.compositionEnded = { coordinator.reportChange(view) }
    view.setMarkedText(
      "ㅎ", selectedRange: NSRange(location: 1, length: 0),
      replacementRange: NSRange(location: NSNotFound, length: 0))
    XCTAssertTrue(changes.isEmpty)
    view.insertText("한", replacementRange: view.markedRange())
    XCTAssertEqual(changes, ["한"])
  }

  func testReadOnlyCommandsDoNotChangeText() {
    let view = editor("text")
    view.isEditable = false
    view.setSelectedRange(NSRange(location: 0, length: 4))
    view.performEditorAction(.bold)
    XCTAssertEqual(view.string, "text")
  }

  func testInsertedListPrefixDoesNotSelectAndOverwriteItself() {
    let view = editor("")
    view.performEditorAction(.checkbox)
    view.replaceSelection("일정")
    XCTAssertEqual(view.string, "- [ ] 일정")
  }

  func testInsertedMultilineTextAdoptsExistingNewlines() {
    let view = editor("기존\r\n")
    view.setSelectedRange(NSRange(location: 4, length: 0))
    view.replaceSelection("추가\n두 번째\n")
    XCTAssertEqual(view.string, "기존\r\n추가\r\n두 번째\r\n")
  }

  func testFragmentTargetsHeadingBeforeMatchingProseOrCode() {
    let view = editor("일정 메모\n```\n# 일정\n```\n## 일정\n상세 ^details")
    let controller = EditorController()
    controller.textView = view
    controller.reveal("일정")
    XCTAssertEqual(
      view.selectedRange(), (view.string as NSString).range(of: "일정", options: .backwards))
    controller.reveal("^details")
    XCTAssertEqual(controller.selectedText, "^details")
  }

  func testEquivalentUnicodeScalarsStillReportAnExplicitEdit() {
    let view = editor("가".decomposedStringWithCanonicalMapping)
    let coordinator = MarkdownEditor.Coordinator()
    coordinator.lastReportedText = "가"
    var changed = false
    coordinator.onChange = { _ in changed = true }
    coordinator.reportChange(view)
    XCTAssertTrue(changed)
  }
}
