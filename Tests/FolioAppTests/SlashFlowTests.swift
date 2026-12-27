import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class SlashFlowTests: XCTestCase {
  private var window: NSWindow!
  private var model: Workspace!
  private var vault: Vault!

  private func withEditor(_ text: String, _ exercise: () async throws -> Void) async throws {
    _ = NSApplication.shared
    let domain = "FolioSlash." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let root = base.appending(path: "보관함")
    try FileManager.default.createDirectory(
      at: root.appending(path: "업무"), withIntermediateDirectories: true)
    vault = try Vault(root: root)
    _ = try vault.create("업무/회의.md", text: "# 주간 회의\n\n안건을 정리한다.")
    _ = try vault.create("현재.md", text: text)
    model = Workspace(preferences: Preferences(defaults: defaults), support: base, isolated: true)
    window = NSWindow(
      contentRect: NSRect(x: 100, y: 100, width: 1200, height: 760),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.orderBackOnBuiltInDisplay()
    defer {
      window.contentView = nil
      window.orderOut(nil)
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.connect(root, preferred: "현재.md")
    try await wait { self.model.current == "현재.md" && !self.model.indexing }
    try await exercise()
  }

  private func wait(_ check: () -> Bool, line: UInt = #line) async throws {
    for _ in 0..<150 where !check() { try await Task.sleep(for: .milliseconds(20)) }
    XCTAssertTrue(check(), line: line)
  }

  private func press(_ characters: String, code: UInt16 = 0) async throws {
    let event = try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: characters,
        charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
    try XCTUnwrap(window.firstResponder).keyDown(with: event)
    try await Task.sleep(for: .milliseconds(30))
  }

  private func type(_ text: String) async throws {
    for character in text { try await press(String(character)) }
  }

  func testVisualCommandsInsertTablesAndEmbedsAndKeepTyping() async throws {
    try await withEditor("앞 문단") {
      model.setMode(.visual)
      let editor = try XCTUnwrap(model.visual)
      editor.insertBlock("")
      try await wait { self.window.firstResponder is NSTextView }
      try await type("/embed ")
      let menu = try XCTUnwrap(window.childWindows?.first)
      XCTAssertFalse(menu.canBecomeKey)
      try await snap(menu)
      try await press("\r", code: 36)
      try await wait { self.window.childWindows?.isEmpty != false }
      try await wait { editor.controller.displayText == "" }
      try await type("next")
      XCTAssertEqual(editor.document.markdown, "앞 문단\n\n![[업무/회의.md]]\n\nnext")
      try await type(" /table")
      try await press("\r", code: 36)
      try await wait { editor.document.blocks.last?.table != nil }
      try await wait { editor.controller.displayText == "항목" }
      let saved = await model.flush()
      XCTAssertTrue(saved)
      XCTAssertEqual(
        try vault.read("현재.md").text,
        "앞 문단\n\n![[업무/회의.md]]\n\nnext \n\n| 항목 | 내용 |\n| --- | --- |\n|  |  |")
      editor.undo.undo()
      XCTAssertNil(editor.document.blocks.last?.table)
    }
  }

  func testTypingBeforeTheEmbedRedrawKeepsTheCaretAfterTheFirstLetter() async throws {
    try await withEditor("앞 문단") {
      model.setMode(.visual)
      let editor = try XCTUnwrap(model.visual)
      editor.insertBlock("")
      try await wait {
        editor.controller.displayText == "" && self.window.firstResponder is NSTextView
      }
      editor.insertCommandBlock("![[업무/회의.md]]")
      editor.controller.insert("n")
      try await Task.sleep(for: .milliseconds(100))
      editor.controller.insert("ext")
      XCTAssertEqual(editor.document.markdown, "앞 문단\n\n![[업무/회의.md]]\n\nnext")
    }
  }

  func testSourceFocusSurvivesDelayedMount() async throws {
    try await withEditor("앞 문단") {
      window.contentView = nil
      model.setMode(.source)
      try await Task.sleep(for: .milliseconds(80))
      window.contentView = NSHostingView(rootView: LibraryView(model: model))
      try await wait { self.model.editor.text != nil && self.window.firstResponder is NSTextView }
    }
  }

  func testSourceCommandsUseArrowsEscapeAndUndo() async throws {
    try await withEditor("앞 문단") {
      model.setMode(.source)
      try await wait { self.model.editor.text != nil && self.window.firstResponder is NSTextView }
      model.editor.focusAtEnd()
      try await type(" /heading")
      try await press("", code: 125)
      try await press("\r", code: 36)
      XCTAssertEqual(model.editor.text, "## 앞 문단 ")
      try await type("/link ")
      try await press("\r", code: 36)
      XCTAssertEqual(model.editor.text, "## 앞 문단 [[업무/회의.md]]")
      try await type(" /")
      XCTAssertEqual(window.childWindows?.count, 1)
      try await press("\u{1B}", code: 53)
      XCTAssertNotEqual(window.childWindows?.count, 1)
      XCTAssertEqual(model.editor.text, "## 앞 문단 [[업무/회의.md]] /")
      let saved = await model.flush()
      XCTAssertTrue(saved)
      XCTAssertEqual(try vault.read("현재.md").text, "## 앞 문단 [[업무/회의.md]] /")
    }
  }

  private func snap(_ menu: NSWindow) async throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    try await Task.sleep(for: .milliseconds(300))
    for (name, target) in [("Editor", window!), ("Menu", menu)] {
      let view = try XCTUnwrap(target.contentView)
      let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: bitmap)
      try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        .write(to: URL(fileURLWithPath: output).appending(path: "Slash-\(name).png"))
    }
  }
}
