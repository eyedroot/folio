import AppKit
import FolioAgent
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class NativeViewTests: XCTestCase {
  private func focusedField(in window: NSWindow, replacing previous: NSTextView? = nil) async throws
    -> NSTextView
  {
    for _ in 0..<150 {
      window.contentView?.layoutSubtreeIfNeeded()
      if let field = window.firstResponder as? NSTextView, field !== previous { return field }
      try await Task.sleep(for: .milliseconds(20))
    }
    let field = try XCTUnwrap(window.firstResponder as? NSTextView)
    XCTAssertFalse(field === previous)
    return field
  }

  private func withNewParagraph(
    _ exercise: (NSWindow, VisualEditing, NSTextView) async throws -> Void
  ) async throws {
    _ = NSApplication.shared
    let domain = "FolioInput." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = UserDefaults(suiteName: domain)!
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1100, height: 735),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.orderBackOnBuiltInDisplay()
    let notes = base.appending(path: "Notes")
    try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
    await model.connect(notes)
    await model.newNote()
    let draft = try XCTUnwrap(model.visual)
    let title = try await focusedField(in: window)
    title.insertText("붙여넣기", replacementRange: title.selectedRange())
    title.insertNewline(nil)
    let field = try await focusedField(in: window, replacing: title)
    XCTAssertEqual(field.string, "")
    try await exercise(window, draft, field)
    _ = await model.flush()
  }

  func testPastingMermaidTransfersFocusToEditableCode() async throws {
    try await withNewParagraph { window, draft, field in
      let fullBlock = "```mermaid\nflowchart LR\n    A[시작] --> B[끝]\n```"
      field.insertText(fullBlock, replacementRange: field.selectedRange())
      let code = try await self.focusedField(in: window, replacing: field)
      XCTAssertEqual(draft.document.blocks.last?.language, "mermaid")
      XCTAssertEqual(draft.document.markdown, "# 붙여넣기\n\n" + fullBlock)
      XCTAssertEqual(code.string, "flowchart LR\n    A[시작] --> B[끝]")
      XCTAssertEqual(draft.controller.displayText, "flowchart LR\n    A[시작] --> B[끝]")
    }
  }

  func testParagraphGrowsAndShrinksWithoutLosingTheCaret() async throws {
    try await withNewParagraph { window, draft, field in
      try await Task.sleep(for: .milliseconds(120))
      let lineHeight = field.bounds.height
      XCTAssertGreaterThan(lineHeight, 0)
      let sentence = String(repeating: "기차는 오전 9시에 출발하고 교토역에서 만난다. ", count: 9)
      field.insertText(sentence, replacementRange: field.selectedRange())
      try await Task.sleep(for: .milliseconds(150))
      let container = try XCTUnwrap(field.textContainer)
      let layout = try XCTUnwrap(field.layoutManager)
      layout.ensureLayout(for: container)
      XCTAssertGreaterThan(field.bounds.height, lineHeight * 3)
      XCTAssertLessThanOrEqual(layout.usedRect(for: container).height, field.bounds.height)
      XCTAssertTrue(window.firstResponder === field)
      XCTAssertEqual(field.selectedRange(), NSRange(location: sentence.utf16.count, length: 0))

      field.setSelectedRange(NSRange(location: 0, length: sentence.utf16.count))
      field.setMarkedText(
        "한", selectedRange: NSRange(location: 1, length: 0),
        replacementRange: field.selectedRange())
      XCTAssertTrue(field.hasMarkedText())
      XCTAssertEqual(draft.document.markdown, "# 붙여넣기\n\n" + sentence)
      field.unmarkText()
      try await Task.sleep(for: .milliseconds(150))
      XCTAssertEqual(field.bounds.height, lineHeight, accuracy: 1)
      XCTAssertEqual(field.selectedRange(), NSRange(location: 1, length: 0))
      XCTAssertEqual(draft.document.markdown, "# 붙여넣기\n\n한")
      XCTAssertTrue(window.firstResponder === field)
    }
  }

  func testCalloutShortcutKeepsTypingInBody() async throws {
    try await withNewParagraph { window, draft, field in
      field.insertText("> [!notice]- 안내", replacementRange: field.selectedRange())
      field.insertNewline(nil)
      let body = try await self.focusedField(in: window, replacing: field)
      body.insertText("본문", replacementRange: body.selectedRange())
      XCTAssertEqual(draft.document.markdown, "# 붙여넣기\n\n> [!notice]- 안내\n> 본문")
    }
  }

  func testQuickFindSubmitsKoreanTextAndCancelKeepsTheCurrentNote() async throws {
    _ = NSApplication.shared
    let domain = "FolioQuickFind." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = UserDefaults(suiteName: domain)!
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1100, height: 735),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.orderBackOnBuiltInDisplay()
    await model.openExample()
    for _ in 0..<100 {
      if model.current == ExampleVault.home && !model.switching && !model.indexing { break }
      try await Task.sleep(for: .milliseconds(30))
    }
    XCTAssertEqual(model.current, ExampleVault.home)
    model.perform(.quick)
    let editor = try await focusedField(in: window)
    XCTAssertTrue(editor.isEditable)
    editor.insertText("교지", replacementRange: editor.selectedRange())
    XCTAssertEqual(editor.string, "교지")
    try await Task.sleep(for: .milliseconds(200))
    editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    for _ in 0..<100 {
      if model.search == nil && model.current == "여행/교토 맛집 지도.md" { break }
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertNil(model.search)
    XCTAssertEqual(model.current, "여행/교토 맛집 지도.md")
    model.perform(.quick)
    let reopened = try await focusedField(in: window)
    XCTAssertTrue(reopened.string.isEmpty)
    reopened.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
    XCTAssertNil(model.search)
    XCTAssertEqual(model.current, "여행/교토 맛집 지도.md")
  }

  func testNativeViews() async throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else {
      throw XCTSkip("Set FOLIO_SNAPSHOTS to render isolated native windows")
    }
    _ = NSApplication.shared
    let dir = URL(fileURLWithPath: output, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let domain = "FolioPreview." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = UserDefaults(suiteName: domain)!
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.appearance = NSAppearance(named: .aqua)
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.setFrame(NSRect(x: 0, y: 0, width: 1260, height: 820), display: false)
    window.center()
    window.orderBackOnBuiltInDisplay()
    await model.openExample()
    for _ in 0..<100 {
      if model.current == ExampleVault.home && !model.switching { break }
      try await Task.sleep(for: .milliseconds(30))
    }
    XCTAssertEqual(model.current, ExampleVault.home)
    XCTAssertEqual(model.mode, .reading)
    try await render(window, to: dir.appending(path: "Folio-Default.png"))
    model.preferences.showFolders = true
    try await render(window, to: dir.appending(path: "Folio-Reading.png"))
    XCTAssertNil(model.editor.text)
    XCTAssertEqual(model.readingHeader?.title, "교토에서 보낼 사흘")
    model.toggleTask(atLine: 13)
    XCTAssertTrue(model.session?.text.contains("- [x] 간사이") == true)
    _ = await model.flush()
    let vault = try XCTUnwrap(model.vault)
    XCTAssertTrue(try vault.read(ExampleVault.home).text.contains("- [x] 간사이"))
    model.perform(.preview)
    XCTAssertEqual(model.mode, .visual)
    try await render(window, to: dir.appending(path: "Folio-Visual.png"))
    let visual = try XCTUnwrap(model.visual)
    visual.controller.select(id: 1, range: NSRange(location: 0, length: 2))
    XCTAssertEqual(visual.controller.selectedText, "이번")
    model.perform(.bold)
    XCTAssertTrue(model.session?.text.contains("**이번** 여행") == true)
    XCTAssertFalse(visual.controller.displayText?.contains("**") == true)
    try await Task.sleep(for: .milliseconds(40))
    visual.undo.undo()
    XCTAssertFalse(model.session?.text.contains("**이번** 여행") == true)
    visual.undo.redo()
    XCTAssertTrue(model.session?.text.contains("**이번** 여행") == true)
    model.perform(.source)
    try await render(window, to: dir.appending(path: "Folio-Edit.png"))
    XCTAssertTrue(model.editor.text?.contains("**이번** 여행") == true)
    model.search = .quick
    try await render(window, to: dir.appending(path: "Folio-Search.png"))
    model.search = nil
    window.appearance = NSAppearance(named: .darkAqua)
    try await render(window, to: dir.appending(path: "Folio-Dark.png"))
    let settings = SettingsWindow(
      model: model, installer: AgentInstaller(home: dir.appending(path: "home")))
    settings.appearance = NSAppearance(named: .aqua)
    settings.orderBackOnBuiltInDisplay()
    defer { settings.close() }
    try await render(settings, to: dir.appending(path: "Folio-Settings.png"))
    XCTAssertTrue(settings.styleMask.contains(.resizable))
    let path = ExampleVault.notes[3].0
    await model.select(path)
    try await Task.sleep(for: .milliseconds(220))
    let session = try XCTUnwrap(model.session)
    let initialID = session.documentID
    let file = try vault.read(path)
    let normalized = file.text.decomposedStringWithCanonicalMapping
    XCTAssertFalse(file.text.utf8.elementsEqual(normalized.utf8))
    _ = try vault.save(path, text: normalized, expectedVersion: file.version)
    await session.checkForExternalChange()
    try await Task.sleep(for: .milliseconds(280))
    XCTAssertNotEqual(session.documentID, initialID)
    XCTAssertEqual(model.readingSnapshot?.documentID, session.documentID)
    XCTAssertTrue(model.readingSnapshot?.text.utf8.elementsEqual(normalized.utf8) == true)
  }

  private func render(_ window: NSWindow, to url: URL) async throws {
    try await Task.sleep(for: .milliseconds(350))
    let view = try XCTUnwrap(window.contentView?.superview)
    view.layoutSubtreeIfNeeded()
    window.displayIfNeeded()
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    if ["Folio-Default.png", "Folio-Reading.png", "Folio-Visual.png"].contains(
      url.lastPathComponent)
    {
      let twoColumns = url.lastPathComponent == "Folio-Default.png"
      let rightEdge: CGFloat = twoColumns ? 290 : 223 + 290
      let compose = rightEdge + (twoColumns ? -26 : 26)
      let menu = rightEdge - (twoColumns ? 114 : 26)
      let menuY = try glyphCenter(bitmap, width: view.bounds.width, x: menu)
      let composeY = try glyphCenter(bitmap, width: view.bounds.width, x: compose)
      XCTAssertEqual(menuY, composeY, accuracy: 0.6)
      XCTAssertEqual(menuY, 26, accuracy: 0.75)
      XCTAssertEqual(composeY, 26, accuracy: 0.75)
    }
    let bytes = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    XCTAssertGreaterThan(bytes.count, 10000)
    try bytes.write(to: url)
  }

  private func glyphCenter(_ bitmap: NSBitmapImageRep, width: CGFloat, x: CGFloat) throws -> CGFloat
  {
    let scale = CGFloat(bitmap.pixelsWide) / width
    var rows = Set<Int>()
    for y in Int(10 * scale)..<Int(44 * scale) {
      for column in Int((x - 13) * scale)..<Int((x + 13) * scale) {
        guard let color = bitmap.colorAt(x: column, y: y)?.usingColorSpace(.sRGB) else { continue }
        if color.alphaComponent > 0.5 && color.brightnessComponent < 0.52 {
          rows.insert(y)
          break
        }
      }
    }
    let top = try XCTUnwrap(rows.min())
    let bottom = try XCTUnwrap(rows.max())
    return CGFloat(top + bottom + 1) / (2 * scale)
  }
}
