import AppKit
import FolioAgent
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class FileOpeningSettingsTests: XCTestCase {
  func testFileOpeningChoicesPersistPerKindAndReset() throws {
    let domain = "FolioFileOpening." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let expected: Set<String> = ["md", "xlsx", "html", "htm", "pdf", "json", "csv", "xls"]
    XCTAssertEqual(Set(VaultFileKind.allCases.flatMap(\.extensions)), expected)
    XCTAssertEqual(
      Set(Preferences.configurableKinds.flatMap(\.extensions)), expected.subtracting(["md"]))
    defaults.set(["docx", "mp3", "txt", "md"], forKey: "externalFileExtensions")
    let prefs = Preferences(defaults: defaults)
    for ext in expected {
      XCTAssertFalse(prefs.opensExternally("file.\(ext)"), ext)
    }
    for ext in ["docx", "mp3", "txt", "md"] {
      XCTAssertFalse(prefs.opensExternally("file.\(ext)"))
      prefs.setOpensExternally(true, forExtension: ext)
    }
    prefs.setOpensExternally(true, forExtension: ".HTML")
    prefs.setOpensExternally(true, forExtension: "JSON")
    let restored = Preferences(defaults: defaults)
    XCTAssertTrue(restored.opensExternally("folder/file.HTML"))
    XCTAssertTrue(restored.opensExternally("folder/file.htm"))
    XCTAssertTrue(restored.opensExternally("folder/file.json"))
    XCTAssertFalse(restored.opensExternally("folder/file.csv"))
    XCTAssertEqual(defaults.stringArray(forKey: "externalFileExtensions"), ["html", "json"])
    restored.setOpensExternally(false, forExtension: "htm")
    XCTAssertFalse(restored.opensExternally("file.htm"))
    XCTAssertFalse(restored.opensExternally("file.html"))
    XCTAssertTrue(restored.opensExternally("file.json"))
    restored.resetFileOpening()
    XCTAssertFalse(Preferences(defaults: defaults).opensExternally("file.json"))
  }

  func testOlderHTMPreferenceAppliesToBothWebPageExtensions() throws {
    let domain = "FolioWebOpening." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    defaults.set(["htm"], forKey: "externalFileExtensions")
    let prefs = Preferences(defaults: defaults)
    XCTAssertTrue(prefs.opensExternally("페이지.htm"))
    XCTAssertTrue(prefs.opensExternally("페이지.HTML"))
    prefs.setOpensExternally(false, forExtension: "html")
    XCTAssertFalse(Preferences(defaults: defaults).opensExternally("페이지.HTM"))
  }

  func testFileOpeningSettingsRenderInBothAppearances() async throws {
    guard let folder = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    _ = NSApplication.shared
    let domain = "FolioFileOpening." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    model.preferences.setOpensExternally(true, forExtension: "html")
    let installer = AgentInstaller(home: base, searchesSystem: false)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 860, height: 820),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(
      rootView: SettingsView(model: model, installer: installer, page: .files))
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    window.orderBackOnBuiltInDisplay()
    for (name, appearance) in [("Light", NSAppearance.Name.aqua), ("Dark", .darkAqua)] {
      window.appearance = NSAppearance(named: appearance)
      try await Task.sleep(for: .milliseconds(300))
      let view = try XCTUnwrap(window.contentView)
      view.layoutSubtreeIfNeeded()
      let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: bitmap)
      try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
        to: URL(fileURLWithPath: folder).appending(path: "File-Opening-\(name).png"))
    }
  }
}
