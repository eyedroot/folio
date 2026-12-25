import AppKit
import FolioCore
import FolioStrings
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class LanguageSwitchTests: XCTestCase {
  func testChoosingALanguageChangesTheOpenWindowAndSurvivesARestart() async throws {
    let domain = "FolioTests." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let start = Language.current
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    model.preferences.showFolders = true
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    let settings = SettingsWindow(model: model)
    defer {
      for item in [window, settings] {
        item.orderOut(nil)
        item.contentView = nil
      }
      model.tearDown()
      Language.use(nil)
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    let notes = base.appending(path: "Vault")
    try FileManager.default.createDirectory(
      at: notes.appending(path: "Work"), withIntermediateDirectories: true)
    try Data("# Plan\n\n> [!warning]\n> Check the date.\n\n#work\n".utf8).write(
      to: notes.appending(path: "Work/Plan.md"))
    window.contentView = NSHostingView(
      rootView: Localized(model.preferences) { LibraryView(model: model) })
    window.orderBackOnBuiltInDisplay()
    settings.orderBackOnBuiltInDisplay()
    model.preferences.languageChanged = { model.refresh() }
    await model.connect(notes)
    await model.select("Work/Plan.md")

    for code in ["en", "ja", "zh-Hans", "zh-Hant", "de", "ru", "hi", "ko"] {
      model.preferences.language = code
      XCTAssertEqual(Language.current, code)
      try await Task.sleep(for: .milliseconds(300))
      let today = L("Today")
      for _ in 0..<80 where model.rows.sections.first?.id != today {
        try await Task.sleep(for: .milliseconds(25))
      }
      XCTAssertEqual(model.rows.sections.first?.id, today, code)
      XCTAssertEqual(model.current, "Work/Plan.md", "the note stays open")
      try capture(window, "Language-\(code)")
      try capture(settings, "Language-\(code)-Settings")
    }
    XCTAssertEqual(FolioAction.newNote.title, "새 메모")
    XCTAssertEqual(Preferences(defaults: defaults).language, "ko")
    model.preferences.language = nil
    XCTAssertEqual(Language.current, start)
    XCTAssertNil(defaults.string(forKey: "language"))
  }

  private func capture(_ window: NSWindow, _ name: String) throws {
    guard let folder = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    let view = try XCTUnwrap(window.contentView)
    view.layoutSubtreeIfNeeded()
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
      to: URL(fileURLWithPath: folder).appending(path: name + ".png"))
  }
}
