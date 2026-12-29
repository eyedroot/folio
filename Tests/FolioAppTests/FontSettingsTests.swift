import AppKit
import FolioEditor
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class FontSettingsTests: XCTestCase {
  private var domain = ""
  private var defaults: UserDefaults!

  override func setUp() async throws {
    domain = "FolioFonts." + UUID().uuidString
    defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
  }

  override func tearDown() async throws { defaults.removePersistentDomain(forName: domain) }

  func testChoicesStayAfterARestartAndResetTogether() {
    let first = Preferences(defaults: defaults)
    XCTAssertTrue(first.usesStandardFonts)
    first.interfaceText.size = 15
    first.contentText.family = "Georgia"
    first.contentText.size = 20
    first.codeText.family = "Menlo"
    first.codeText.size = 12
    let second = Preferences(defaults: defaults)
    XCTAssertEqual(second.interfaceFont, InterfaceFont(size: 15))
    XCTAssertEqual(
      second.typography, NoteTypography(family: "Georgia", body: 20, codeFamily: "Menlo", code: 12))
    second.resetFonts()
    XCTAssertEqual(second.typography, NoteTypography())
    XCTAssertTrue(Preferences(defaults: defaults).usesStandardFonts)
  }

  func testSizesOutsideTheRangeAreLimited() {
    defaults.set(400, forKey: "contentFontSize")
    defaults.set(1, forKey: "codeFontSize")
    let preferences = Preferences(defaults: defaults)
    XCTAssertEqual(preferences.contentText.size, 28)
    XCTAssertEqual(preferences.codeText.size, 10)
  }

  func testTheMenuListsFamiliesOnlyWhileItIsOpen() throws {
    var chosen: String? = "Menlo"
    let picker = FontFamilyPicker(
      monospaced: true, family: Binding(get: { chosen }, set: { chosen = $0 }))
    let coordinator = picker.makeCoordinator()
    let button = NSPopUpButton()
    let menu = try XCTUnwrap(button.menu)
    coordinator.showChoice(in: menu)
    XCTAssertEqual(menu.items.map(\.title), ["Menlo"])
    coordinator.menuNeedsUpdate(menu)
    let families = menu.items.compactMap { $0.representedObject as? String }
    XCTAssertTrue(families.contains("Georgia"))
    XCTAssertLessThan(
      try XCTUnwrap(families.firstIndex(of: "Monaco")),
      try XCTUnwrap(families.firstIndex(of: "Arial")), "fonts of one width come first")
    XCTAssertEqual(menu.items.first { $0.state == .on }?.representedObject as? String, "Menlo")
    button.select(menu.items.first { $0.representedObject as? String == "Monaco" })
    coordinator.choose(button)
    XCTAssertEqual(chosen, "Monaco")
    XCTAssertEqual(menu.items.map(\.title), ["Monaco"])
    coordinator.menuNeedsUpdate(menu)
    button.select(menu.items.first)
    coordinator.choose(button)
    XCTAssertNil(chosen, "the first item is the system font")
  }

  func testAnOpenWindowFollowsTheFonts() async throws {
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    model.preferences.language = "ko"
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 860),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    window.titlebarAppearsTransparent = true
    let settings = SettingsWindow(model: model)
    defer {
      for item in [window, settings] {
        item.orderOut(nil)
        item.contentView = nil
      }
      model.tearDown()
      try? FileManager.default.removeItem(at: base)
    }
    let notes = base.appending(path: "메모")
    try FileManager.default.createDirectory(
      at: notes.appending(path: "폴더"), withIntermediateDirectories: true)
    let body = """
      # 교토 Kyoto 여행

      기차는 오전 9시에 출발한다. The train leaves at nine, **굵은 bold** 글씨와 *기울인 slanted* 글씨, `inline 코드`.

      ## 준비 List

      - 기차 예약 Tickets
      - [ ] 우산 Umbrella

      1. 역에서 만나기

      > 서두르지 않는다. No rush.

      | 이름 | Name |
      | --- | --- |
      | 역 | Station |

      ```swift
      let train = 9
      print(train)
      ```

      마지막 문단 Last.
      """
    try Data(body.utf8).write(to: notes.appending(path: "여행.md"))
    try Data("# 다른 메모 Another\n\n본문 text 한 줄\n둘째 줄".utf8)
      .write(to: notes.appending(path: "폴더/다른.md"))
    await model.connect(notes)
    model.preferences.showFolders = true
    window.contentView = NSHostingView(
      rootView: Localized(model.preferences) { LibraryView(model: model) })
    window.orderBackOnBuiltInDisplay()
    settings.orderBackOnBuiltInDisplay()
    await model.select("여행.md")
    try await settle()
    try capture(window, "Fonts-Standard")

    model.preferences.contentText.family = "Georgia"
    model.preferences.contentText.size = 21
    model.preferences.codeText.family = "Menlo"
    model.preferences.codeText.size = 18
    model.preferences.interfaceText.family = "Avenir Next"
    model.preferences.interfaceText.size = 17
    try await settle()
    try capture(window, "Fonts-Reading")
    settings.setContentSize(NSSize(width: 860, height: 1500))
    try await settle()
    try capture(settings, "Fonts-Settings")
    let reading = pageTexts(window)
    let paragraph = try XCTUnwrap(reading.first { $0.string.hasPrefix("기차는") })
    let code = try XCTUnwrap(reading.first { $0.string.hasPrefix("let train") })
    XCTAssertEqual(latinFont(paragraph, "The")?.familyName, "Georgia")
    XCTAssertEqual(latinFont(paragraph, "The")?.pointSize, 21)
    XCTAssertEqual(latinFont(code, "let")?.familyName, "Menlo")
    XCTAssertEqual(latinFont(code, "let")?.pointSize, 18)
    let readingFrames = frames(reading)

    model.setMode(.visual)
    try await settle()
    try capture(window, "Fonts-Visual")
    let visualFrames = frames(pageTexts(window))
    XCTAssertEqual(Set(readingFrames.keys), Set(visualFrames.keys))
    for (text, frame) in readingFrames {
      let other = try XCTUnwrap(visualFrames[text])
      XCTAssertEqual(other.minY, frame.minY, accuracy: 1, text)
      XCTAssertEqual(other.height, frame.height, accuracy: 1, text)
    }

    model.setMode(.source)
    try await settle()
    try capture(window, "Fonts-Source")
    XCTAssertEqual(try Data(contentsOf: notes.appending(path: "여행.md")), Data(body.utf8))

    model.setMode(.reading)
    window.setContentSize(NSSize(width: 840, height: 540))
    try await settle()
    try capture(window, "Fonts-Narrow")
    window.setContentSize(NSSize(width: 1260, height: 860))
    model.preferences.resetFonts()
    model.preferences.interfaceText.size = 11
    model.preferences.contentText.size = 12
    model.preferences.codeText.size = 10
    try await settle()
    try capture(window, "Fonts-Small")
    let small = try XCTUnwrap(pageTexts(window).first { $0.string.hasPrefix("기차는") })
    XCTAssertEqual(latinFont(small, "The")?.pointSize, 12)
  }

  private func settle() async throws { try await Task.sleep(for: .milliseconds(700)) }

  private func pageTexts(_ window: NSWindow) -> [NSTextView] {
    func collect(_ view: NSView) -> [NSTextView] {
      ((view as? NSTextView).map { [$0] } ?? []) + view.subviews.flatMap(collect)
    }
    return window.contentView.map(collect) ?? []
  }

  private func frames(_ views: [NSTextView]) -> [String: NSRect] {
    Dictionary(
      views.filter { !$0.string.isEmpty }.map { ($0.string, $0.convert($0.bounds, to: nil)) },
      uniquingKeysWith: { first, _ in first })
  }

  private func latinFont(_ view: NSTextView, _ word: String) -> NSFont? {
    let place = (view.string as NSString).range(of: word).location
    guard place != NSNotFound else { return nil }
    return view.textStorage?.attribute(.font, at: place, effectiveRange: nil) as? NSFont
  }

  private func capture(_ window: NSWindow, _ name: String) throws {
    guard let folder = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    let view = try XCTUnwrap(window.contentView)
    view.layoutSubtreeIfNeeded()
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
      .write(to: URL(filePath: folder).appending(path: name + ".png"))
  }
}
