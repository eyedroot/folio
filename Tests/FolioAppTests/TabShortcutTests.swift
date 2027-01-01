import AppKit
import FolioCore
import XCTest

@testable import FolioApp

@MainActor final class TabShortcutTests: XCTestCase {
  private func scenario(_ body: (Workspace, Vault, NSWindow, AppDelegate) async throws -> Void)
    async throws
  {
    _ = NSApplication.shared
    let domain = "FolioTabShortcuts." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "Vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    for index in 1...10 { _ = try vault.create("\(index).md", text: "# Note \(index)") }
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 840, height: 540),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.orderBackOnBuiltInDisplay()
    model.mainWindow = window
    let delegate = AppDelegate(preferences: model.preferences)
    delegate.mainWindow = window
    delegate.workspace = model
    defer {
      window.contentView = nil
      window.orderOut(nil)
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.connect(root, preferred: "1.md")
    try await wait { !model.indexing && model.current == "1.md" }
    try await body(model, vault, window, delegate)
  }

  private func wait(_ condition: () -> Bool) async throws {
    for _ in 0..<200 {
      if condition() { return }
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertTrue(condition())
  }

  private func key(_ number: Int, in window: NSWindow, modifiers: NSEvent.ModifierFlags = .command)
    throws -> NSEvent
  {
    let codes: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
    let digit = String(number)
    return try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: modifiers,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, characters: digit, charactersIgnoringModifiers: digit, isARepeat: false,
        keyCode: codes[number - 1]))
  }

  func testHistoryShortcutsNavigateNotesAndHTMLInEachTab() async throws {
    try await scenario { model, vault, window, delegate in
      _ = try vault.addAttachment("Page.html", data: Data("<h1>Page</h1>".utf8))
      await model.select("Page.html", opening: .folio)
      XCTAssertEqual(model.current, "Page.html")
      func bracket(_ back: Bool) throws -> NSEvent {
        let character = back ? "[" : "]"
        return try XCTUnwrap(
          NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: character, charactersIgnoringModifiers: character,
            isARepeat: false, keyCode: back ? 33 : 30))
      }
      XCTAssertNil(delegate.monitor(try bracket(true)))
      try await wait { model.current == "1.md" }
      XCTAssertNil(delegate.monitor(try bracket(false)))
      try await wait { model.current == "Page.html" }
      await model.newTab(opening: "2.md")
      XCTAssertFalse(model.canGoBack)
      await model.select("3.md")
      XCTAssertTrue(model.canGoBack)
      await model.navigateHistory(back: true)
      XCTAssertEqual(model.current, "2.md")
      await model.select("4.md")
      XCTAssertFalse(model.canGoForward)
      await model.selectTab(model.tabs[0].id)
      XCTAssertEqual(model.current, "Page.html")
      XCTAssertTrue(model.canGoBack)
      XCTAssertFalse(model.canGoForward)
      model.updateTabPaths { $0 == "1.md" ? "5.md" : $0 }
      await model.navigateHistory(back: true)
      XCTAssertEqual(model.current, "5.md")
      model.updateTabPaths { $0 == "Page.html" ? nil : $0 }
      XCTAssertFalse(model.canGoForward)
      XCTAssertEqual(model.preferences.action(for: Shortcut("[")), .back)
      XCTAssertEqual(model.preferences.action(for: Shortcut("]")), .forward)
      XCTAssertEqual(
        model.preferences.action(for: Shortcut("[", [.command, .option])), .outdent)
      XCTAssertEqual(
        model.preferences.action(for: Shortcut("]", [.command, .option])), .indent)
    }
  }

  func testNumberedShortcutsSaveAndSelectTheExactTab() async throws {
    try await scenario { model, vault, window, delegate in
      for index in 2...10 { await model.newTab(opening: "\(index).md") }
      XCTAssertEqual(model.tabs.count, 10)
      model.setMode(.source)
      model.session?.edit("Edited tenth note")
      XCTAssertNil(delegate.monitor(try key(9, in: window)))
      try await wait { model.current == "9.md" }
      XCTAssertEqual(try vault.read("10.md").text, "Edited tenth note")
      XCTAssertNil(delegate.monitor(try key(1, in: window)))
      try await wait { model.current == "1.md" }
      XCTAssertNil(delegate.monitor(try key(2, in: window)))
      try await wait { model.current == "2.md" }
    }
  }

  func testUnavailableNumberIsConsumedWithoutChangingTheDocument() async throws {
    try await scenario { model, vault, window, delegate in
      await model.newTab(opening: "2.md")
      model.setMode(.source)
      let before = model.session?.text
      XCTAssertNil(delegate.monitor(try key(6, in: window)))
      try await Task.sleep(for: .milliseconds(100))
      XCTAssertEqual(model.current, "2.md")
      XCTAssertEqual(model.session?.text, before)
      XCTAssertEqual(try vault.read("2.md").text, before)
    }
  }

  func testConflictingSaveStopsNumberedTabSwitch() async throws {
    try await scenario { model, vault, window, delegate in
      await model.newTab(opening: "2.md")
      let version = try vault.read("2.md").version
      model.setMode(.source)
      model.session?.edit("Local edit")
      _ = try vault.save("2.md", text: "External edit", expectedVersion: version)
      XCTAssertNil(delegate.monitor(try key(1, in: window)))
      try await wait { model.showComparison }
      XCTAssertEqual(model.current, "2.md")
      XCTAssertEqual(model.session?.text, "Local edit")
      XCTAssertEqual(try vault.read("2.md").text, "External edit")
    }
  }

  func testCellFormatRemainsAvailableAlongsideNumberedTabs() async throws {
    try await scenario { model, _, window, delegate in
      await model.newTab()
      await model.createWorkbook(named: "Budget")
      let sheet = try XCTUnwrap(model.spreadsheet)
      XCTAssertNil(delegate.monitor(try key(1, in: window, modifiers: [.command, .option])))
      XCTAssertTrue(sheet.showingFormat)
      sheet.showingFormat = false
      XCTAssertNil(delegate.monitor(try key(1, in: window)))
      try await wait { model.current == "1.md" }
      XCTAssertFalse(sheet.showingFormat)
      XCTAssertNil(delegate.monitor(try key(2, in: window)))
      try await wait { model.current == "Budget.xlsx" }
      await model.closeTab(model.tabs[0].id)
      XCTAssertNil(delegate.monitor(try key(1, in: window)))
      XCTAssertTrue(try XCTUnwrap(model.spreadsheet).showingFormat)
    }
  }

  func testCustomShortcutWinsOverAlternateHeadingKey() async throws {
    try await scenario { model, _, _, _ in
      let prefs = model.preferences
      let alternate = Shortcut("2", [.command, .option])
      XCTAssertEqual(prefs.action(for: alternate, tabNavigation: true), .h2)
      prefs.assign(alternate, to: .quick)
      XCTAssertNil(prefs.shortcutError)
      XCTAssertEqual(prefs.action(for: alternate, tabNavigation: true), .quick)
      XCTAssertEqual(prefs.help(.h2, tabNavigation: true), FolioAction.h2.title)
      prefs.assign(Shortcut("j", [.command, .shift]), to: .tab2)
      XCTAssertEqual(prefs.action(for: Shortcut("2"), tabNavigation: true), .h2)
    }
  }

  func testShortcutsApplyToTheFocusedSplitAndRespectOverrides() async throws {
    try await scenario { model, _, window, delegate in
      await model.openOnRight("2.md")
      let right = try XCTUnwrap(model.rightPane)
      await right.newTab(opening: "3.md")
      XCTAssertTrue(model.focusedPane === right)
      model.preferences.assign(Shortcut("1", [.command, .option]), to: .tab1)
      XCTAssertNil(model.preferences.shortcutError)
      XCTAssertNil(delegate.monitor(try key(1, in: window, modifiers: [.command, .option])))
      try await wait { right.current == "2.md" }
      XCTAssertEqual(model.current, "1.md")
      XCTAssertNil(delegate.monitor(try key(2, in: window)))
      try await wait { right.current == "3.md" }
      XCTAssertEqual(model.current, "1.md")
    }
  }

  func testCompositionAndSearchPreventTabChanges() async throws {
    try await scenario { model, _, window, delegate in
      await model.newTab(opening: "2.md")
      let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 100))
      window.contentView = editor
      XCTAssertTrue(window.makeFirstResponder(editor))
      editor.setMarkedText(
        "기차", selectedRange: NSRange(location: 2, length: 0),
        replacementRange: NSRange(location: 0, length: 0))
      XCTAssertTrue(editor.hasMarkedText())
      XCTAssertNil(delegate.monitor(try key(1, in: window)))
      try await Task.sleep(for: .milliseconds(100))
      XCTAssertEqual(model.current, "2.md")
      XCTAssertTrue(editor.hasMarkedText())
      editor.unmarkText()
      model.search = .quick
      XCTAssertNotNil(delegate.monitor(try key(1, in: window)))
      try await Task.sleep(for: .milliseconds(100))
      XCTAssertEqual(model.current, "2.md")
    }
  }

  func testSavedFormattingOverrideTakesPriorityOverDefaultTabShortcut() async throws {
    try await scenario { model, _, _, _ in
      let defaults = model.preferences.defaults
      defaults.set(try JSONEncoder().encode(["h1": Shortcut("2")]), forKey: "shortcuts")
      let preferences = Preferences(defaults: defaults)
      XCTAssertEqual(preferences.action(for: Shortcut("2"), tabNavigation: true), .h1)
      XCTAssertTrue(preferences.help(.h1, tabNavigation: true).contains("⌘2"))
      XCTAssertEqual(preferences.action(for: Shortcut("2")), .h1)
    }
  }
}
