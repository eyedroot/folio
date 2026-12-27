import AppKit
import FolioStrings
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class FolderAppearanceTests: XCTestCase {
  func testAppearanceRoundTripsAndUsesDefaultAccent() throws {
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    let preferences = Preferences(defaults: defaults)
    let original = FolderAppearance(symbol: "book", colorID: FolderAppearance.colors[0].id)
    XCTAssertEqual(
      try JSONDecoder().decode(FolderAppearance.self, from: JSONEncoder().encode(original)),
      original)
    XCTAssertEqual(FolderAppearance().tint(preferences), preferences.accent)
    XCTAssertEqual(original.tint(preferences), FolderAppearance.colors[0].color)
    XCTAssertEqual(
      FolderAppearance(symbol: "folder", colorID: "unknown").tint(preferences), preferences.accent)
  }

  func testCuratedSymbolsExistAndSearchByNameAndIdentifier() {
    let previous = Language.current
    defer { Language.use(previous) }
    Language.use("en")
    let symbols = FolderSymbol.all
    XCTAssertNotNil(NSImage(systemSymbolName: FolderSymbol.vault, accessibilityDescription: nil))
    XCTAssertFalse(symbols.contains { $0.id == FolderSymbol.vault })
    XCTAssertEqual(Set(symbols.map(\.id)).count, symbols.count)
    XCTAssertTrue(
      symbols.allSatisfy { NSImage(systemSymbolName: $0.id, accessibilityDescription: nil) != nil })
    XCTAssertEqual(FolderSymbol.matching("  BOOK ").map(\.id), ["book", "bookmark"])
    XCTAssertTrue(FolderSymbol.matching("graduationcap").contains { $0.id == "graduationcap" })
    XCTAssertTrue(FolderSymbol.matching("no such symbol").isEmpty)
    Language.use("ko")
    XCTAssertTrue(FolderSymbol.matching("폴더").contains { $0.id == "folder" })
  }

  func testPickerRendersInBothAppearances() throws {
    guard let folder = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    _ = NSApplication.shared
    let preferences = Preferences(defaults: UserDefaults(suiteName: UUID().uuidString)!)
    for (name, appearance) in [("Light", NSAppearance.Name.aqua), ("Dark", .darkAqua)] {
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 300, height: 330), styleMask: [.titled],
        backing: .buffered, defer: false)
      defer {
        window.orderOut(nil)
        window.contentView = nil
      }
      window.appearance = NSAppearance(named: appearance)
      window.contentView = NSHostingView(
        rootView: FolderAppearancePicker(
          appearance: .constant(FolderAppearance()), preferences: preferences
        )
        .background(Color(nsColor: .windowBackgroundColor)))
      window.orderBackOnBuiltInDisplay()
      let view = try XCTUnwrap(window.contentView)
      view.layoutSubtreeIfNeeded()
      let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: bitmap)
      try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
        to: URL(fileURLWithPath: folder).appending(path: "FolderAppearance-\(name).png"))
    }
  }
}
