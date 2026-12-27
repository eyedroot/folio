import AppKit
import XCTest

@testable import FolioEditor

@MainActor final class RichTextTests: XCTestCase {
  func testImageAddressesPastedInsideInlineCodeAndLinksKeepTheirContext() {
    let url = "https://cdn.example/test.png"
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    clipboard.setString(url, forType: .string)
    let controller = RichTextController()
    controller.onPasteImageLink = { _ in
      XCTFail("Pasting into code or links must not split the paragraph")
      return false
    }
    for source in ["앞 `가나`", "앞 [가나](target)"] {
      var result = ""
      let field = RichNativeView()
      field.configure(
        RichTextBlock(
          id: 1, markdown: source, controller: controller, font: .systemFont(ofSize: 15),
          accent: .blue, highlight: .yellow, onChange: { result = $0 }))
      field.setSelectedRange(NSRange(location: 3, length: 0))
      XCTAssertTrue(field.readSelection(from: clipboard))
      XCTAssertEqual(result, source.replacingOccurrences(of: "가나", with: "가" + url + "나"))
    }
  }

  func testRichTextRendersAndPreservesUntouchedMarkupWhileEditing() {
    var result = ""
    let controller = RichTextController()
    let block = RichTextBlock(
      id: 1, markdown: "앞 **굵게** [[문서|별칭]] [링크](url) 뒤", controller: controller,
      font: .systemFont(ofSize: 15), accent: .blue, highlight: .yellow,
      onChange: { result = $0 })
    let view = RichNativeView()
    view.configure(block)
    XCTAssertEqual(view.string, "앞 굵게 별칭 링크 뒤")
    view.setSelectedRange(NSRange(location: 3, length: 0))
    view.insertText("한", replacementRange: view.selectedRange())
    XCTAssertEqual(result, "앞 **굵한게** [[문서|별칭]] [링크](url) 뒤")
    XCTAssertEqual(view.string, "앞 굵한게 별칭 링크 뒤")
  }

  func testFormattingSelectionTogglesWithoutShowingMarkers() {
    var result = ""
    let block = RichTextBlock(
      id: 1, markdown: "한글", controller: RichTextController(), font: .systemFont(ofSize: 15),
      accent: .blue, highlight: .yellow, onChange: { result = $0 })
    let view = RichNativeView()
    view.configure(block)
    view.setSelectedRange(NSRange(location: 0, length: 2))
    view.performAction(.bold)
    XCTAssertEqual(result, "**한글**")
    XCTAssertEqual(view.string, "한글")
    view.performAction(.bold)
    XCTAssertEqual(result, "한글")
  }

  func testTypingKeepsDelimitersAndPreservesSupplementaryScalar() {
    var result = ""
    let block = RichTextBlock(
      id: 1, markdown: "\u{20000} 한글", controller: RichTextController(),
      font: .systemFont(ofSize: 15),
      accent: .blue, highlight: .yellow, onChange: { result = $0 })
    let view = RichNativeView()
    view.configure(block)
    XCTAssertEqual(view.string, "\u{20000} 한글")
    view.setSelectedRange(NSRange(location: 5, length: 0))
    view.insertText("*", replacementRange: view.selectedRange())
    XCTAssertEqual(result, "\u{20000} 한글*")
    XCTAssertEqual(view.string, "\u{20000} 한글*")
  }
  func testSplitAndDeleteAcrossFormattingAndLinkBoundaries() {
    let rendered = RichRendered(source: "앞 **굵은 [링크](target)** 뒤", plain: false)
    XCTAssertEqual(rendered.text, "앞 굵은 링크 뒤")
    let insideLink = (rendered.text as NSString).range(of: "링크")
    let fragments = rendered.fragments(for: NSRange(location: insideLink.location + 1, length: 0))
    XCTAssertEqual(fragments.0, "앞 **굵은 [링](target)**")
    XCTAssertEqual(fragments.1, "**[크](target)** 뒤")
    let across = NSRange(location: 0, length: insideLink.location + 1)
    let deleted = rendered.fragments(for: across)
    XCTAssertEqual(deleted.0 + deleted.1, "**[크](target)** 뒤")
  }

  func testKoreanMarkedTextCommitsOnce() {
    var changes: [String] = []
    let block = RichTextBlock(
      id: 1, markdown: "앞 ", controller: RichTextController(), font: .systemFont(ofSize: 15),
      accent: .blue, highlight: .yellow, onChange: { changes.append($0) })
    let view = RichNativeView()
    view.configure(block)
    view.setSelectedRange(NSRange(location: 2, length: 0))
    view.setMarkedText(
      "ㅎ", selectedRange: NSRange(location: 1, length: 0), replacementRange: view.selectedRange())
    view.setMarkedText(
      "한", selectedRange: NSRange(location: 1, length: 0), replacementRange: view.markedRange())
    XCTAssertTrue(changes.isEmpty)
    view.unmarkText()
    XCTAssertEqual(changes, ["앞 한"])
    XCTAssertEqual(view.string, "앞 한")
  }

  func testLinkTargetsAndEmptySelectionFormatting() {
    var result = ""
    let block = RichTextBlock(
      id: 1, markdown: "[[문서|별칭]] [링크](target)", controller: RichTextController(),
      font: .systemFont(ofSize: 15), accent: .blue, highlight: .yellow, onChange: { result = $0 })
    let view = RichNativeView()
    view.configure(block)
    XCTAssertEqual(view.textStorage?.attribute(.link, at: 0, effectiveRange: nil) as? String, "문서")
    XCTAssertEqual(
      view.textStorage?.attribute(.link, at: 3, effectiveRange: nil) as? String, "target")
    view.setSelectedRange(NSRange(location: 5, length: 0))
    view.performAction(.italic)
    view.insertText("한", replacementRange: view.selectedRange())
    XCTAssertEqual(result, "[[문서|별칭]] [링크*한*](target)")
  }
  func testIMECommitThroughInsertTextReplacesMarkedRangeOnce() {
    var edits = [String]()
    let field = RichTextBlock(
      id: 0, markdown: "한글 ", controller: RichTextController(), font: .systemFont(ofSize: 16),
      accent: .blue, highlight: .yellow, onChange: { edits.append($0) })
    let view = RichNativeView()
    view.configure(field)
    view.setSelectedRange(NSRange(location: 3, length: 0))
    view.setMarkedText(
      "ㄴ", selectedRange: NSRange(location: 1, length: 0), replacementRange: view.selectedRange())
    XCTAssertTrue(edits.isEmpty)
    view.insertText("노", replacementRange: view.markedRange())
    XCTAssertEqual(view.string, "한글 노")
    XCTAssertEqual(edits, ["한글 노"])
  }

  func testBoundariesAndTabAdvanceBetweenEditableFields() {
    var moves = [Bool]()
    var tabs = [Bool]()
    let block = RichTextBlock(
      id: 3, markdown: "문장", controller: RichTextController(),
      font: .systemFont(ofSize: 16), accent: .blue, highlight: .yellow,
      onChange: { _ in XCTFail("Navigation must not change text") },
      onBoundary: { moves.append($0) }, onTab: { tabs.append($0) })
    let view = RichNativeView()
    view.configure(block)
    view.setSelectedRange(NSRange(location: 0, length: 0))
    view.moveLeft(nil)
    view.setSelectedRange(NSRange(location: 2, length: 0))
    view.moveRight(nil)
    view.insertTab(nil)
    view.insertBacktab(nil)
    XCTAssertEqual(moves, [false, true])
    XCTAssertEqual(tabs, [true, false])
    XCTAssertEqual(view.string, "문장")
  }
}
