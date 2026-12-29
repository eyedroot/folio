import AppKit
import XCTest

@testable import FolioEditor

@MainActor final class InlineMarkdownTests: XCTestCase {
  private var source = ""

  private func field(_ markdown: String = "", language: String? = nil, numbers: Bool = false)
    -> RichNativeView
  {
    source = markdown
    let view = RichNativeView()
    view.configure(
      RichTextBlock(
        id: 1, markdown: markdown, controller: RichTextController(),
        font: .systemFont(ofSize: NoteTypography.standardBody), accent: .blue, highlight: .yellow,
        codeLanguage: language, numbersLines: numbers,
        onChange: { [weak self] in self?.source = $0 }
      ))
    view.setSelectedRange(NSRange(location: (view.string as NSString).length, length: 0))
    return view
  }
  private func type(_ text: String, into view: RichNativeView) {
    for character in text {
      view.insertText(String(character), replacementRange: view.selectedRange())
    }
  }

  func testTypedMarkersAreStoredAsTypedAndStyleTheirText() {
    for (typed, shown) in [
      ("앞 `code` 뒤", "앞 code 뒤"), ("**굵게** 뒤", "굵게 뒤"), ("*기울임* 뒤", "기울임 뒤"),
      ("~~취소~~ 뒤", "취소 뒤"), ("==강조== 뒤", "강조 뒤"), ("[[문서]] 뒤", "문서 뒤"),
      ("[이름](주소) 뒤", "이름 뒤"), ("a = b * c ~ [d]", "a = b * c ~ [d]"),
    ] {
      let view = field()
      type(typed, into: view)
      XCTAssertEqual(source, typed)
      XCTAssertEqual(view.string, shown)
    }
    let view = field()
    type("`", into: view)
    XCTAssertEqual(source, "`")
    XCTAssertEqual(view.string, "`")
  }

  func testHangulAfterClosingMarkerStaysOutside() {
    let view = field()
    type("`x`", into: view)
    view.setMarkedText(
      "ㅇ", selectedRange: NSRange(location: 1, length: 0), replacementRange: view.selectedRange())
    view.setMarkedText(
      "은", selectedRange: NSRange(location: 1, length: 0), replacementRange: view.markedRange())
    view.insertText("은", replacementRange: view.markedRange())
    XCTAssertEqual(source, "`x`은")
    XCTAssertEqual(view.string, "x은")
  }

  func testInlineRulesFollowMarkdown() {
    for (markdown, shown) in [
      ("a * b * c", "a * b * c"), ("snake_case_name", "snake_case_name"), ("_기울임_ 뒤", "기울임 뒤"),
      ("**\"가\"**은", "\"가\"은"), ("**가 `**` 나**", "가 ** 나"), ("``a`b``", "a`b"),
      ("**가 *나***", "가 나"), ("\\# \\_ \\*", "# _ *"), ("줄<br>바꿈", "줄\n바꿈"), ("A &amp; B", "A & B"),
      ("[이름](a_(b).md \"설명\")", "이름"), ("<https://a.com>", "https://a.com"),
      ("[ ] [^1]", "[ ] [^1]"),
    ] {
      let rendered = RichRendered(source: markdown, plain: false)
      XCTAssertEqual(rendered.text, shown, markdown)
      let all = NSRange(location: 0, length: (rendered.text as NSString).length)
      XCTAssertGreaterThanOrEqual(rendered.sourceRange(for: all).length, all.length, markdown)
    }
    let link = RichRendered(source: "보기 https://a.com/x. 끝", plain: false)
    XCTAssertTrue(link.spans.contains { $0.styles.contains("target:https://a.com/x") })
    let titled = RichRendered(source: "[이름](a_(b).md \"설명\")", plain: false)
    XCTAssertTrue(titled.spans.contains { $0.styles.contains("target:a_(b).md") })
  }

  func testLineNumbersAreNotPartOfTheText() throws {
    let code = "let a = 1\nlet b = 2\n"
    let view = field(code, language: "swift", numbers: true)
    XCTAssertGreaterThan(view.textContainerOrigin.x, 20)
    view.selectAll(nil)
    let selected = view.attributedSubstring(
      forProposedRange: view.selectedRange(), actualRange: nil)
    XCTAssertEqual(selected?.string, code)
    view.drawsBackground = false
    view.frame = NSRect(x: 0, y: 0, width: 400, height: 80)
    let page = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: page)
    let scale = CGFloat(page.pixelsWide) / 400
    let numbered = stride(from: 0, to: page.pixelsHigh, by: 1).filter { y in
      (0..<Int((view.textContainerOrigin.x - 8) * scale)).contains {
        (page.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.1
      }
    }
    var rows = 0
    for (index, y) in numbered.enumerated() where index == 0 || y - numbered[index - 1] > 4 {
      rows += 1
    }
    XCTAssertEqual(rows, 3, "each line has a number, the empty last one too")
    let plain = field(code, language: "swift")
    XCTAssertEqual(plain.textContainerOrigin.x, 0)
  }

  func testCodeTakesItsOwnWidthUnlessItWraps() throws {
    let view = field(String(repeating: "abcdefghij ", count: 30), language: "", numbers: true)
    let natural = try XCTUnwrap(view.size(fitting: nil))
    let wrapped = try XCTUnwrap(view.size(fitting: 400))
    XCTAssertGreaterThan(natural.width, 1500)
    XCTAssertEqual(wrapped.width, 400)
    XCTAssertGreaterThan(wrapped.height, natural.height * 4)
  }

  func testReturnOnAnEmptyLastLineLeavesAQuote() {
    var left = 0
    var text = "인용\n"
    let view = RichNativeView()
    view.configure(
      RichTextBlock(
        id: 1, markdown: text, controller: RichTextController(), font: .systemFont(ofSize: 16),
        accent: .blue, highlight: .yellow, onChange: { text = $0 }, onExit: { left += 1 }))
    view.setSelectedRange(NSRange(location: 3, length: 0))
    view.insertNewline(nil)
    XCTAssertEqual(left, 1)
    XCTAssertEqual(text, "인용")
  }
}
