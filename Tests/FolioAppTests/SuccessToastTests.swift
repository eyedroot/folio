import AppKit
import FolioStrings
import XCTest

@testable import FolioApp

@MainActor final class SuccessToastTests: XCTestCase {
  func testPreferenceDefaultsOnAndPersists() {
    let domain = "FolioToast." + UUID().uuidString
    let defaults = UserDefaults(suiteName: domain)!
    defer { defaults.removePersistentDomain(forName: domain) }
    let preferences = Preferences(defaults: defaults)
    XCTAssertTrue(preferences.showSuccessMessages)
    preferences.showSuccessMessages = false
    XCTAssertFalse(Preferences(defaults: defaults).showSuccessMessages)
    preferences.showSuccessMessages = true
    XCTAssertTrue(Preferences(defaults: defaults).showSuccessMessages)
  }

  func testReplacementGetsItsOwnExpiryAndDisabledClears() async throws {
    let toast = SuccessToast()
    toast.show("First", enabled: true, duration: .milliseconds(150))
    try await Task.sleep(for: .milliseconds(100))
    toast.show("Second", enabled: true, duration: .milliseconds(300))
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertEqual(toast.message, "Second")
    try await Task.sleep(for: .milliseconds(250))
    XCTAssertNil(toast.message)
    toast.show("Third", enabled: true)
    toast.show("Disabled", enabled: false)
    XCTAssertNil(toast.message)
  }

  func testPinActionShowsBothOutcomesAndExampleDoesNotAnnounce() async throws {
    let domain = "FolioToastWorkspace." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = UserDefaults(suiteName: domain)!
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.openExample()
    let deadline = ContinuousClock.now + .seconds(3)
    while model.current == nil || model.switching || model.indexing, ContinuousClock.now < deadline
    {
      try await Task.sleep(for: .milliseconds(35))
    }
    let path = try XCTUnwrap(model.current)
    XCTAssertNil(model.successToast.message)
    XCTAssertEqual(model.preferences.shortcut(.pin), Shortcut("p", [.command, .shift]))
    let wasPinned = model.state.pins.contains(path)
    model.perform(.pin)
    XCTAssertNotEqual(model.state.pins.contains(path), wasPinned)
    let first = try XCTUnwrap(model.successToast.message)
    model.perform(.pin)
    XCTAssertEqual(model.state.pins.contains(path), wasPinned)
    XCTAssertNotEqual(model.successToast.message, first)
    model.preferences.showSuccessMessages = false
    model.perform(.pin)
    XCTAssertNil(model.successToast.message)
  }

  func testOnlyExplicitSuccessfulSaveAndCreationShowMessages() async throws {
    let domain = "FolioAction." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    let root = base.appending(path: "Vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    await model.start(root)
    XCTAssertEqual(model.successToast.message, L("Vault created"))
    model.successToast.clear()
    let session = try XCTUnwrap(model.session)
    session.edit("# 본문")
    let saved = await model.flush()
    XCTAssertTrue(saved)
    XCTAssertNil(model.successToast.message)
    session.edit("# 본문 변경")
    model.perform(.save)
    for _ in 0..<100 where model.successToast.message == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertEqual(model.successToast.message, L("Saved"))
    XCTAssertEqual(try model.vault?.read("본문.md").text, "# 본문 변경")
    await model.addFolder("문서")
    XCTAssertEqual(model.successToast.message, L("Folder created"))
    await model.createWorkbook(named: "일정")
    XCTAssertEqual(model.successToast.message, L("Spreadsheet created"))
    model.successToast.clear()
    await model.createWorkbook(named: "일정")
    XCTAssertNotNil(model.notice)
    XCTAssertNil(model.successToast.message)
  }
}
