import AppKit
import FolioCore
import FolioEditor
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class AppearanceScopeTests: XCTestCase {
  func testFolderPathPreferenceDefaultsOnAndPersistsChanges() throws {
    let domain = "FolioFolderPaths." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let prefs = Preferences(defaults: defaults)
    XCTAssertTrue(prefs.showFolderPaths)
    prefs.showFolderPaths = false
    XCTAssertFalse(Preferences(defaults: defaults).showFolderPaths)
    prefs.showFolderPaths = true
    XCTAssertTrue(Preferences(defaults: defaults).showFolderPaths)
  }

  func testAppearanceFollowsSystemByDefaultAndRestoresOverrides() throws {
    let domain = "FolioAppearance." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let prefs = Preferences(defaults: defaults)
    XCTAssertEqual(prefs.appearance, .system)
    for choice in [AppAppearance.dark, .light, .system] {
      prefs.appearance = choice
      let restored = Preferences(defaults: defaults)
      XCTAssertEqual(restored.appearance, choice)
      var applied = [NSAppearance.Name?]()
      restored.observeAppearance { applied.append($0?.name) }
      XCTAssertEqual(applied, [choice == .system ? nil : choice == .dark ? .darkAqua : .aqua])
    }
    defaults.set("unknown", forKey: "appearance")
    XCTAssertEqual(Preferences(defaults: defaults).appearance, .system)
  }

  func testAppearanceChangesBothOpenWindowsWithoutReplacingTheEditor() async throws {
    let app = NSApplication.shared
    let previous = app.appearance
    let domain = "FolioAppearance." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let prefs = Preferences(defaults: defaults)
    prefs.observeAppearance { app.appearance = $0 }
    let system = app.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "Vault")
    let model = Workspace(preferences: prefs, support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.isReleasedWhenClosed = false
    model.mainWindow = window
    let settings = SettingsWindow(model: model)
    defer {
      for item in [settings, window] {
        item.orderOut(nil)
        item.contentView = nil
      }
      model.tearDown()
      app.appearance = previous
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    try vault.createFolder("여행")
    let source = "# 교토 여행\n\n기차는 오전 9시에 출발합니다.\n\n## 준비\n\n- [[일정]] 확인\n- 우산 챙기기"
    let path = try vault.create("여행/교토.md", text: source).path
    prefs.showFolders = true
    window.contentView = LibraryView.hostingView(for: model)
    window.orderBackOnBuiltInDisplay()
    settings.orderBackOnBuiltInDisplay()
    await model.connect(root, preferred: path)
    for _ in 0..<150 where model.current != path || model.indexing {
      try await Task.sleep(for: .milliseconds(20))
    }
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let host = try XCTUnwrap(window.contentView)
    let field = try XCTUnwrap(textViews(host).first { $0.string.hasPrefix("기차는") })
    XCTAssertTrue(window.makeFirstResponder(field))
    field.setMarkedText(
      "열차", selectedRange: NSRange(location: 2, length: 0),
      replacementRange: NSRange(location: 0, length: 2))
    let selection = field.selectedRange()
    for choice in [AppAppearance.dark, .light, .system] {
      prefs.appearance = choice
      try await Task.sleep(for: .milliseconds(280))
      let expected: NSAppearance.Name? =
        switch choice {
        case .system: system
        case .light: .aqua
        case .dark: .darkAqua
        }
      if choice == .system { XCTAssertNil(app.appearance) }
      XCTAssertIdentical(window.firstResponder, field)
      XCTAssertTrue(field.hasMarkedText())
      XCTAssertEqual(field.selectedRange(), selection)
      XCTAssertEqual(model.current, path)
      XCTAssertEqual(try vault.read(path).text, source)
      for (item, name) in [(window, "Editor"), (settings, "Settings")] {
        let view = try XCTUnwrap(item.contentView)
        XCTAssertEqual(view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]), expected)
        view.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let color = try XCTUnwrap(
          bitmap.colorAt(x: bitmap.pixelsWide - 16, y: 150)?.usingColorSpace(.sRGB))
        XCTAssertEqual(color.brightnessComponent < 0.5, expected == .darkAqua, name)
        if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
          try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
            to: URL(filePath: output).appending(path: "Theme-\(name)-\(choice.rawValue).png"))
        }
      }
    }
  }

  func testLinkColorPersistsAndCanFollowAccentAgain() throws {
    let domain = "FolioAppearance." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let prefs = Preferences(defaults: defaults)
    let accent = try XCTUnwrap(Preferences.accents.first)
    let link = try XCTUnwrap(Preferences.accents.first { $0.id != accent.id })
    prefs.accentID = accent.id
    XCTAssertNil(prefs.linkColorID)
    XCTAssertEqual(prefs.linkColor, prefs.accent)
    prefs.linkColorID = link.id
    XCTAssertEqual(prefs.linkColor, link.color)
    XCTAssertEqual(prefs.accent, accent.color)
    let reloaded = Preferences(defaults: defaults)
    XCTAssertEqual(reloaded.linkColorID, link.id)
    XCTAssertEqual(reloaded.linkColor, link.color)
    reloaded.linkColorID = nil
    XCTAssertNil(Preferences(defaults: defaults).linkColorID)
    XCTAssertEqual(reloaded.linkColor, reloaded.accent)
  }

  func testAgentScopeIncludesOnlyVisibleTopLevelFolders() {
    XCTAssertEqual(
      AgentSettings.scopeFolders(["", "Notes", "Notes/Child", ".hidden", "Work", "Work/Sub/Leaf"]),
      ["Notes", "Work"])
  }

  func testLinkColorsInDocumentModesAndRenderAppearances() async throws {
    _ = NSApplication.shared
    let domain = "FolioAppearance." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "Vault")
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let prefs = Preferences(defaults: defaults)
    let accent = try XCTUnwrap(Preferences.accents.first)
    let link = try XCTUnwrap(Preferences.accents.first { $0.id != accent.id })
    prefs.accentID = accent.id
    prefs.linkColorID = link.id
    let model = Workspace(preferences: prefs, support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    _ = try vault.create("Example.md", text: "# Example\n\n[[Target]] and #topic\n")
    _ = try vault.create("Target.md", text: "# Target\n")
    model.mainWindow = window
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.orderBackOnBuiltInDisplay()
    await model.connect(root, preferred: "Example.md")
    for _ in 0..<200 where model.current != "Example.md" || model.indexing {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertEqual(model.current, "Example.md")
    for appearance in [NSAppearance.Name.aqua, .darkAqua] {
      window.appearance = NSAppearance(named: appearance)
      for mode in [DocumentMode.reading, .visual, .source] {
        model.setMode(mode)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(model.mode, mode)
        let host = try XCTUnwrap(window.contentView)
        host.layoutSubtreeIfNeeded()
        let view = try XCTUnwrap(textViews(host).first { $0.string.contains("#topic") })
        let text = view.attributedString()
        let title = (text.string as NSString).range(of: "Target")
        let tag = (text.string as NSString).range(of: "#topic")
        XCTAssertNotEqual(title.location, NSNotFound)
        guard title.location != NSNotFound, tag.location != NSNotFound else { return }
        XCTAssertEqual(
          text.attribute(.foregroundColor, at: title.location, effectiveRange: nil) as? NSColor,
          link.color, "Note link in \(mode)")
        XCTAssertEqual(
          text.attribute(.foregroundColor, at: tag.location, effectiveRange: nil) as? NSColor,
          accent.color, "Tag in \(mode)")
        if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
          let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
          host.cacheDisplay(in: host.bounds, to: bitmap)
          let name = "Appearance-\(appearance.rawValue)-\(mode).png"
          try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
            to: URL(fileURLWithPath: output).appending(path: name))
        }
      }
    }
  }

  private func textViews(_ view: NSView) -> [NSTextView] {
    ((view as? NSTextView).map { [$0] } ?? []) + view.subviews.flatMap(textViews)
  }
}
