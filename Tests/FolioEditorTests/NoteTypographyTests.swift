import AppKit
import SwiftUI
import XCTest

@testable import FolioEditor

@MainActor final class NoteTypographyTests: XCTestCase {
  func testInlineCodeBackgroundStopsBeforeFollowingHangul() throws {
    for type in [
      NoteTypography(), NoteTypography(family: "Georgia", codeFamily: "Apple SD Gothic Neo"),
    ] {
      let view = try render("`scene.rml`을 수정하고 `useMascotState`에 전달한다.", type)
      let layout = try XCTUnwrap(view.layoutManager)
      let container = try XCTUnwrap(view.textContainer)
      layout.ensureLayout(for: container)
      let image = try XCTUnwrap(
        NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: 600, pixelsHigh: 100,
          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
          colorSpaceName: .deviceRGB,
          bytesPerRow: 0, bitsPerPixel: 0))
      let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: image))
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = context
      layout.drawBackground(forGlyphRange: layout.glyphRange(for: container), at: .zero)
      NSGraphicsContext.restoreGraphicsState()
      for word in ["을", "에"] {
        let index = (view.string as NSString).range(of: word).location
        let glyph = layout.glyphIndexForCharacter(at: index)
        let x = Int(layout.location(forGlyphAt: glyph).x.rounded(.up))
        XCTAssertGreaterThan(try XCTUnwrap(image.colorAt(x: x - 5, y: 90)).alphaComponent, 0)
        XCTAssertEqual(try XCTUnwrap(image.colorAt(x: x + 1, y: 90)).alphaComponent, 0, word)
      }
    }
  }

  func testStandardSizesStayTheSame() {
    let type = NoteTypography()
    XCTAssertEqual(type.bodyFont, .systemFont(ofSize: 16))
    XCTAssertEqual(type.codeFont, .monospacedSystemFont(ofSize: 14, weight: .regular))
    XCTAssertEqual([1, 2, 3].map(type.heading), [26, 21, 17])
    XCTAssertEqual(type.lineHeight, 19)
    XCTAssertEqual(type.lineSpacing, 6)
    XCTAssertEqual(InterfaceFont().lineScale, 1)
  }

  func testAMissingFamilyFallsBackToTheSystemFont() {
    let type = NoteTypography(family: "No Such Font", codeFamily: "No Such Font")
    XCTAssertEqual(type.bodyFont, .systemFont(ofSize: 16))
    XCTAssertEqual(type.codeFont, .monospacedSystemFont(ofSize: 14, weight: .regular))
  }

  func testReadingTextUsesTheChosenFonts() throws {
    let type = NoteTypography(family: "Georgia", body: 20, codeFamily: "Menlo", code: 12)
    let text = try render("plain **bold** *slanted* `code`", type).textStorage
    XCTAssertEqual(try font("plain", in: text).familyName, "Georgia")
    XCTAssertEqual(try font("plain", in: text).pointSize, 20)
    XCTAssertTrue(try font("bold", in: text).fontDescriptor.symbolicTraits.contains(.bold))
    XCTAssertTrue(try font("slanted", in: text).fontDescriptor.symbolicTraits.contains(.italic))
    XCTAssertEqual(try font("code", in: text).familyName, "Menlo")
    XCTAssertEqual(try font("code", in: text).pointSize, 18, "follows the text around it")
  }

  func testEmphasisStaysVisibleWithoutBoldAndItalicFaces() throws {
    let text = try render("plain **bold** *slanted*", NoteTypography(family: "Monaco")).textStorage
    XCTAssertNil(try attribute(.strokeWidth, "plain", in: text))
    XCTAssertNotNil(try attribute(.strokeWidth, "bold", in: text))
    XCTAssertNotNil(try attribute(.obliqueness, "slanted", in: text))
  }

  func testBoldHangulStaysBoldWhenTheFontHasNoHangul() throws {
    let text = try render("보통 **굵은 bold**", NoteTypography(family: "Georgia")).textStorage
    XCTAssertNil(try attribute(.strokeWidth, "보통", in: text))
    XCTAssertNotNil(try attribute(.strokeWidth, "굵은", in: text))
    XCTAssertNil(try attribute(.strokeWidth, "bold", in: text), "Georgia has a bold face")
  }

  func testSourceRestylesWhenTheFontsChangeAndKeepsTheTextAndSelection() throws {
    let source = "# Title\nbody `inline`\n```\nfenced\n```\n"
    func editor(_ type: NoteTypography) -> MarkdownEditor {
      MarkdownEditor(
        controller: EditorController(), documentID: "a", text: source, isEditable: true,
        typography: type, accent: .red, highlight: .yellow, onChange: { _ in }, onLink: { _ in })
    }
    let host = NSHostingView(rootView: editor(NoteTypography()))
    host.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
    host.layoutSubtreeIfNeeded()
    let view = try XCTUnwrap(find(MarkdownTextView.self, in: host))
    view.setSelectedRange(NSRange(location: 10, length: 2))
    XCTAssertEqual(try font("body", in: view.textStorage).pointSize, 16)
    host.rootView = editor(
      NoteTypography(family: "Georgia", body: 24, codeFamily: "Menlo", code: 30))
    host.layoutSubtreeIfNeeded()
    XCTAssertEqual(try font("body", in: view.textStorage).familyName, "Georgia")
    XCTAssertEqual(try font("Title", in: view.textStorage).pointSize, 39)
    XCTAssertEqual(try font("fenced", in: view.textStorage).familyName, "Menlo")
    XCTAssertEqual(try font("fenced", in: view.textStorage).pointSize, 30)
    let code = try XCTUnwrap(
      attribute(.paragraphStyle, "fenced", in: view.textStorage) as? NSParagraphStyle)
    XCTAssertGreaterThanOrEqual(code.maximumLineHeight, 35, "large code is not cut off")
    XCTAssertEqual(view.string, source)
    XCTAssertEqual(view.selectedRange(), NSRange(location: 10, length: 2))
  }

  private func render(_ markdown: String, _ type: NoteTypography) throws -> RichNativeView {
    let host = NSHostingView(
      rootView: RichTextBlock(
        id: 0, markdown: markdown, controller: nil, font: type.bodyFont, typography: type,
        accent: .red, highlight: .yellow, onChange: { _ in }))
    host.frame = NSRect(x: 0, y: 0, width: 600, height: 100)
    host.layoutSubtreeIfNeeded()
    return try XCTUnwrap(find(RichNativeView.self, in: host))
  }

  private func font(_ word: String, in text: NSTextStorage?) throws -> NSFont {
    try XCTUnwrap(attribute(.font, word, in: text) as? NSFont)
  }

  private func attribute(_ key: NSAttributedString.Key, _ word: String, in text: NSTextStorage?)
    throws -> Any?
  {
    let text = try XCTUnwrap(text)
    let range = (text.string as NSString).range(of: word)
    guard range.location != NSNotFound else { throw CocoaError(.formatting) }
    return text.attribute(key, at: range.location, effectiveRange: nil)
  }

  private func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
    (view as? T) ?? view.subviews.lazy.compactMap { self.find(type, in: $0) }.first
  }
}
