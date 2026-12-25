import AppKit
import XCTest

@testable import FolioEditor

@MainActor final class SlashMenuTests: XCTestCase {
  func testSlashAtStartOfParagraphAcceptsKoreanAndFolderSearch() {
    let text = "앞 문단\n  /링크 프로젝트/회의"
    let result = SlashMenu.query(
      in: text, selection: NSRange(location: (text as NSString).length, length: 0))
    XCTAssertEqual(result?.0, "링크 프로젝트/회의")
    XCTAssertEqual(result?.1, NSRange(location: 7, length: 11))
  }

  func testSlashInsideTextAndURLDoesNotOpenCommands() {
    for text in ["주소 https://example.com", "a/b", "hello/path"] {
      XCTAssertNil(
        SlashMenu.query(
          in: text, selection: NSRange(location: (text as NSString).length, length: 0)))
    }
  }

  func testSlashAfterTextOpensCommandsAtTheCaret() {
    let text = "다른 메모 /링크 회의"
    let result = SlashMenu.query(
      in: text, selection: NSRange(location: (text as NSString).length, length: 0))
    XCTAssertEqual(result?.0, "링크 회의")
    XCTAssertEqual(result?.1.location, 6)
  }

  func testQueryFollowsCaretAndRejectsSelection() {
    let text = "/제목 남은 텍스트"
    XCTAssertEqual(SlashMenu.query(in: text, selection: NSRange(location: 3, length: 0))?.0, "제목")
    XCTAssertNil(SlashMenu.query(in: text, selection: NSRange(location: 1, length: 1)))
    XCTAssertNil(SlashMenu.query(in: text, selection: NSRange(location: NSNotFound, length: 0)))
    XCTAssertNil(SlashMenu.query(in: text, selection: NSRange(location: 100, length: 0)))
  }

  func testLiteralSlashWithSupplementaryCharactersUsesUTF16Ranges() {
    let text = "🌱\n/임베드 노트"
    let result = SlashMenu.query(
      in: text, selection: NSRange(location: (text as NSString).length, length: 0))
    XCTAssertEqual(result?.0, "임베드 노트")
    XCTAssertEqual(result?.1.location, 3)
    XCTAssertEqual(result?.1.length, 7)
  }

  func testLatestSlashStartsTheCommandAndDivisionDoesNot() {
    func query(_ text: String) -> String? {
      SlashMenu.query(
        in: text, selection: NSRange(location: (text as NSString).length, length: 0))?.0
    }
    XCTAssertEqual(query("1 / 2 그리고 /제목"), "제목")
    XCTAssertNil(query("1 / 2"))
    XCTAssertNil(query("1 / "))
    XCTAssertNil(query("`cd /usr"))
    XCTAssertEqual(query("`cd /usr` 다음 /표"), "표")
  }

  private let commands = [
    SlashItem(
      id: "h1", title: "제목 1", detail: "", symbol: "textformat", action: .format(.heading(1))),
    SlashItem(
      id: "table", title: "표", detail: "", symbol: "tablecells",
      action: .block("| 항목 |\n| --- |\n|  |")),
  ]

  private func provider(_ query: String) -> [SlashItem] {
    commands.filter { query.isEmpty || $0.title.contains(query) }
  }

  private func key(_ code: UInt16, _ characters: String) -> NSEvent {
    NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
      context: nil, characters: characters, charactersIgnoringModifiers: characters,
      isARepeat: false, keyCode: code)!
  }

  private func withWindow(_ view: NSTextView, _ exercise: () throws -> Void) rethrows {
    _ = NSApplication.shared
    let window = NSWindow(
      contentRect: NSRect(x: 200, y: 200, width: 500, height: 300), styleMask: [.titled],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)
    window.contentView = view
    window.orderBackOnBuiltInDisplay()
    window.makeFirstResponder(view)
    defer {
      window.contentView = nil
      window.orderOut(nil)
    }
    try exercise()
  }

  func testReturnWhileComposingKoreanChoosesTheCommandInSource() throws {
    let view = MarkdownTextView(usingTextLayoutManager: true)
    let coordinator = MarkdownEditor.Coordinator()
    view.delegate = coordinator
    view.compositionEnded = { [weak view] in view.map(coordinator.reportChange) }
    view.slashProvider = provider
    withWindow(view) {
      view.insertText("/", replacementRange: view.selectedRange())
      XCTAssertEqual(view.slashMenu?.titles, ["제목 1", "표"])
      view.insertText("제", replacementRange: view.selectedRange())
      view.setMarkedText(
        "ㅁ", selectedRange: NSRange(location: 1, length: 0),
        replacementRange: NSRange(location: NSNotFound, length: 0))
      XCTAssertEqual(view.slashMenu?.titles, ["제목 1"])
      view.setMarkedText(
        "목", selectedRange: NSRange(location: 1, length: 0),
        replacementRange: NSRange(location: NSNotFound, length: 0))
      view.keyDown(with: key(36, "\r"))
      XCTAssertEqual(view.string, "# ")
      XCTAssertEqual(view.slashMenu?.isShowing, false)
      XCTAssertFalse(view.hasMarkedText())
    }
  }

  func testReturnWhileComposingKoreanChoosesTheCommandInVisualBlock() throws {
    var markdown = ""
    var chosen: [String] = []
    var split = false
    let controller = RichTextController()
    controller.slashProvider = provider
    controller.slashAction = { chosen.append($0.id) }
    let view = RichNativeView()
    view.delegate = view
    view.configure(
      RichTextBlock(
        id: 1, markdown: "", controller: controller, font: .systemFont(ofSize: 15),
        accent: .systemTeal, highlight: .yellow, slashEnabled: true,
        onChange: { markdown = $0 }, onSplit: { _, _ in split = true }))
    withWindow(view) {
      view.insertText("앞 /", replacementRange: view.selectedRange())
      view.setMarkedText(
        "표", selectedRange: NSRange(location: 1, length: 0),
        replacementRange: NSRange(location: NSNotFound, length: 0))
      XCTAssertEqual(view.slashMenu?.titles, ["표"])
      view.keyDown(with: key(36, "\r"))
      XCTAssertEqual(chosen, ["table"])
      XCTAssertEqual(markdown, "앞 ")
      XCTAssertFalse(split)
    }
  }

  func testEscapeKeepsTextAndStaysDismissedUntilAnotherSlash() {
    let view = MarkdownTextView(usingTextLayoutManager: true)
    let coordinator = MarkdownEditor.Coordinator()
    view.delegate = coordinator
    view.slashProvider = provider
    withWindow(view) {
      view.insertText("/", replacementRange: view.selectedRange())
      view.keyDown(with: key(125, ""))
      view.keyDown(with: key(53, ""))
      XCTAssertEqual(view.slashMenu?.isShowing, false)
      view.insertText("표", replacementRange: view.selectedRange())
      XCTAssertEqual(view.slashMenu?.isShowing, false)
      XCTAssertEqual(view.string, "/표")
      view.insertText(" /", replacementRange: view.selectedRange())
      XCTAssertEqual(view.slashMenu?.isShowing, true)
      view.setSelectedRange(NSRange(location: 0, length: 0))
      XCTAssertEqual(view.slashMenu?.isShowing, false)
    }
  }

  func testCommandsStayClosedInsideFencedCode() {
    let view = MarkdownTextView(usingTextLayoutManager: true)
    let coordinator = MarkdownEditor.Coordinator()
    view.delegate = coordinator
    view.slashProvider = provider
    withWindow(view) {
      view.insertText("```\n/", replacementRange: view.selectedRange())
      XCTAssertNotEqual(view.slashMenu?.isShowing, true)
    }
  }

  func testSourceBlocksKeepBlankLinesAndPlaceTheCaret() {
    func insert(_ markdown: String, into text: String, caret marker: String = "/표") -> (
      String, Int
    ) {
      let view = MarkdownTextView(usingTextLayoutManager: true)
      view.string = text
      view.insertBlock(markdown, replacing: (text as NSString).range(of: marker))
      return (view.string, view.selectedRange().location)
    }
    XCTAssertEqual(insert("---", into: "문단\n/표\n다음").0, "문단\n\n---\n\n다음")
    XCTAssertEqual(insert("---", into: "문단 /표").0, "문단\n\n---\n\n")
    XCTAssertEqual(insert("---", into: "문단\r\n/표\r\n다음").0, "문단\r\n\r\n---\r\n\r\n다음")
    let next = insert("---", into: "/표\n다음")
    XCTAssertEqual((next.0 as NSString).substring(from: next.1), "다음")
    let code = insert("```\n\n```", into: "/표")
    XCTAssertEqual(code.0, "```\n\n```\n\n")
    XCTAssertEqual(code.1, 4)
  }
}
