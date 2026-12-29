import AppKit
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class UpdatesTests: XCTestCase {
  func testAVersionPutOffStaysUntilItIsInstalledOrSkipped() throws {
    let domain = "FolioUpdates." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let updates = Updates(defaults: defaults, build: "9")
    XCTAssertNil(updates.version)
    updates.found(build: "10", version: "0.3")
    XCTAssertEqual(updates.version, "0.3")
    XCTAssertEqual(Updates(defaults: defaults, build: "9").version, "0.3", "after a restart")
    XCTAssertNil(Updates(defaults: defaults, build: "10").version, "after installing it")
    updates.found(build: "9", version: "0.2")
    XCTAssertNil(updates.version, "the same version is no update")
    updates.found(build: "11", version: "0.4")
    updates.clear()
    XCTAssertNil(Updates(defaults: defaults, build: "9").version, "after skipping it")
  }

  func testChecksEveryHalfHour() {
    let now = Date()
    func delay(_ sparkle: TimeInterval, last: TimeInterval?) -> TimeInterval? {
      Updates.delay(
        sparkleDelay: sparkle, sparkleInterval: 86400,
        lastCheck: last.map { now.addingTimeInterval(-$0) }, now: now)
    }
    XCTAssertEqual(delay(86400, last: 0), 1800, "right after a check")
    XCTAssertEqual(delay(85800, last: 600), 1200, "reopened ten minutes later")
    XCTAssertEqual(delay(80000, last: 6400), 1, "reopened after the check was due")
    XCTAssertEqual(delay(5, last: 0), 5, "Sparkle's own check comes first")
    XCTAssertNil(delay(604800, last: 0), "a downloaded version waits to be installed")
  }

  func testAVersionPutOffDoesNotOpenItsWindowAtEveryCheck() throws {
    let domain = "FolioUpdates." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let now = Date()
    Updates(defaults: defaults, build: "9").putOff(build: "10", now: now)
    let updates = Updates(defaults: defaults, build: "9")
    XCTAssertTrue(updates.isPutOff(build: "10", now: now.addingTimeInterval(1800)))
    XCTAssertFalse(updates.isPutOff(build: "10", now: now.addingTimeInterval(86400)), "a day later")
    XCTAssertFalse(updates.isPutOff(build: "11", now: now.addingTimeInterval(1800)), "newer")
  }

  func testABuildWithoutThePublicKeyDoesNotCheck() throws {
    let updates = Updates(defaults: .standard, build: "1")
    updates.start()
    XCTAssertFalse(updates.isActive)
  }

  func testTheLibraryShowsAWaitingVersion() async throws {
    let domain = "FolioUpdates." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    model.preferences.language = "ko"
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    let notes = base.appending(path: "메모")
    try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
    try Data("# 메모\n".utf8).write(to: notes.appending(path: "메모.md"))
    await model.connect(notes)
    window.titlebarAppearsTransparent = true
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.orderBackOnBuiltInDisplay()
    for folders in [true, false] {
      model.preferences.showFolders = folders
      model.updates.clear()
      try await Task.sleep(for: .milliseconds(700))
      let before = try footer(window)
      model.updates.found(build: "999999", version: "9.9")
      try await Task.sleep(for: .milliseconds(500))
      let after = try footer(window)
      XCTAssertNotEqual(before.tiffRepresentation, after.tiffRepresentation, "folders: \(folders)")
      if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
        try XCTUnwrap(after.representation(using: .png, properties: [:]))
          .write(to: URL(filePath: output).appending(path: "Update-\(folders).png"))
      }
    }
  }

  private func footer(_ window: NSWindow) throws -> NSBitmapImageRep {
    let view = try XCTUnwrap(window.contentView)
    let area = NSRect(
      x: 0, y: view.isFlipped ? view.bounds.height - 60 : 0, width: 520, height: 60)
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: area))
    view.cacheDisplay(in: area, to: bitmap)
    return bitmap
  }
}
