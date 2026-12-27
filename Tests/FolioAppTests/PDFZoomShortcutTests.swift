import AppKit
import XCTest

@testable import FolioApp

@MainActor final class PDFZoomShortcutTests: XCTestCase {
  func testZoomKeysAndOverrides() throws {
    let domain = "FolioPDFZoom." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let preferences = Preferences(defaults: defaults)
    func event(_ code: UInt16, characters: String, modifiers: NSEvent.ModifierFlags) throws
      -> NSEvent
    {
      try XCTUnwrap(
        NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
          windowNumber: 0, context: nil, characters: characters,
          charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
    }
    let equals = try event(24, characters: "=", modifiers: [.command])
    let keypadPlus = try event(69, characters: "+", modifiers: [.command, .numericPad])
    let keypadMinus = try event(78, characters: "-", modifiers: [.command, .numericPad])
    XCTAssertEqual(preferences.action(for: try XCTUnwrap(Shortcut(event: equals))), .pdfZoomIn)
    XCTAssertEqual(preferences.action(for: Shortcut("=", [.command, .shift])), .pdfZoomIn)
    XCTAssertEqual(preferences.action(for: try XCTUnwrap(Shortcut(event: keypadPlus))), .pdfZoomIn)
    XCTAssertEqual(
      preferences.action(for: try XCTUnwrap(Shortcut(event: keypadMinus))), .pdfZoomOut)
    preferences.assign(Shortcut("=", [.command, .shift]), to: .quick)
    XCTAssertNil(preferences.shortcutError)
    XCTAssertEqual(preferences.action(for: Shortcut("=", [.command, .shift])), .quick)
    preferences.assign(Shortcut("j", [.command, .shift]), to: .pdfZoomIn)
    XCTAssertNil(preferences.shortcutError)
    XCTAssertNil(preferences.action(for: Shortcut("+")))
    XCTAssertEqual(preferences.action(for: Shortcut("j", [.command, .shift])), .pdfZoomIn)
  }
}
