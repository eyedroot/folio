import XCTest

@testable import FolioApp

@MainActor final class OutlinePreferencesTests: XCTestCase {
  func testOutlinePositionDefaultsToRightAndPersistsChoices() throws {
    let domain = "FolioOutline." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }

    let preferences = Preferences(defaults: defaults)
    XCTAssertEqual(preferences.outlinePosition, .right)
    for position in OutlinePosition.allCases {
      preferences.outlinePosition = position
      XCTAssertEqual(Preferences(defaults: defaults).outlinePosition, position)
    }
  }
}
