import XCTest

@testable import FolioApp

@MainActor final class SidebarPreferencesTests: XCTestCase {
  func testSidebarPositionDefaultsToLeftAndPersistsBothChoices() throws {
    let domain = "FolioSidebar." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }

    let preferences = Preferences(defaults: defaults)
    XCTAssertFalse(preferences.sidebarOnRight)
    preferences.sidebarOnRight = true
    let reloaded = Preferences(defaults: defaults)
    XCTAssertTrue(reloaded.sidebarOnRight)
    reloaded.sidebarOnRight = false
    XCTAssertFalse(Preferences(defaults: defaults).sidebarOnRight)
  }
}
