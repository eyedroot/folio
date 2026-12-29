import AppKit
import CoreText
import FolioEditor
import Observation
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor @Observable private final class CodeFixture {
  var text = String(repeating: "한글\twide-code ", count: 35)
  var wraps = false
  var numbers = true
  var editable = false
}

private struct CodeFixtureView: View {
  let fixture: CodeFixture
  var body: some View {
    CodeText(wraps: fixture.wraps) { width in
      RichTextBlock(
        id: 1, markdown: fixture.text, controller: nil, font: NoteTypography().codeFont,
        accent: .systemGreen, highlight: .yellow, isEditable: fixture.editable,
        codeLanguage: "swift", minimumWidth: width, numbersLines: fixture.numbers,
        onChange: { fixture.text = $0 })
    }.frame(width: 420, height: 120)
  }
}

@MainActor final class CodeBlockWidthTests: XCTestCase {
  func testHorizontalExtentTracksRenderedCodeInBothModes() async throws {
    _ = NSApplication.shared
    let fixture = CodeFixture()
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 500, height: 220),
      styleMask: [.titled], backing: .buffered, defer: false)
    let host = NSHostingView(rootView: CodeFixtureView(fixture: fixture))
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }

    func descendants(_ view: NSView) -> [NSView] {
      [view] + view.subviews.flatMap(descendants)
    }
    func check(_ label: String) async throws -> CGFloat {
      try await Task.sleep(for: .milliseconds(250))
      host.layoutSubtreeIfNeeded()
      let views = descendants(host)
      let text = try XCTUnwrap(views.compactMap { $0 as? RichNativeView }.first)
      let scroll = try XCTUnwrap(
        views.compactMap { $0 as? NSScrollView }.first {
          $0.documentView.map { descendants($0).contains(text) } ?? false
        })
      let actual = try XCTUnwrap(text.textStorage)
      var longest = 0.0
      actual.string.enumerateSubstrings(
        in: actual.string.startIndex..., options: [.byLines, .substringNotRequired]
      ) { _, range, _, _ in
        let attributed = actual.attributedSubstring(from: NSRange(range, in: actual.string))
        let line = CTLineCreateWithAttributedString(attributed)
        longest = max(longest, CTLineGetTypographicBounds(line, nil, nil, nil))
      }
      let renderedWidth = ceil(longest) + text.textContainerOrigin.x + 2
      XCTAssertLessThan(renderedWidth, 10_000, "\(label): independent glyph width")
      let contentWidth = try XCTUnwrap(scroll.documentView).frame.width
      let expected = max(scroll.contentView.bounds.width, renderedWidth)
      XCTAssertEqual(contentWidth, expected, accuracy: 3, "\(label): content width")
      let proposed = NSRect(
        origin: NSPoint(x: 1_000_000, y: 0), size: scroll.contentView.bounds.size)
      scroll.contentView.scroll(to: scroll.contentView.constrainBoundsRect(proposed).origin)
      scroll.reflectScrolledClipView(scroll.contentView)
      XCTAssertLessThanOrEqual(
        scroll.contentView.bounds.maxX, expected + 3, "\(label): right edge")
      if let folder = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"],
        ["reading", "editing", "shortened", "multiline with trailing newline"].contains(label)
      {
        try await Task.sleep(for: .milliseconds(70))
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
          to: URL(filePath: folder).appending(path: "Code-End-" + label + ".png"))
      }
      return contentWidth
    }

    let readingWidth = try await check("reading")
    fixture.editable = true
    let editingWidth = try await check("editing")
    XCTAssertEqual(readingWidth, editingWidth, accuracy: 3)
    fixture.numbers = false
    let withoutNumbers = try await check("without line numbers")
    XCTAssertLessThan(withoutNumbers, editingWidth)
    fixture.text =
      "a\n" + String(repeating: #"{"id":12345,"name":"item"}"#, count: 21) + "\nshort\n"
    let multiline = try await check("multiline with trailing newline")
    XCTAssertGreaterThan(multiline, 2_000)
    fixture.text = "짧은\t줄"
    let shortWidth = try await check("shortened")
    XCTAssertLessThan(shortWidth, withoutNumbers)
    fixture.wraps = true
    try await Task.sleep(for: .milliseconds(100))
    fixture.wraps = false
    _ = try await check("wrap toggled")
  }
}
