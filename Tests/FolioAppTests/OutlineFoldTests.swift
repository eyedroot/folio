import AppKit
import SwiftUI
import XCTest

@testable import FolioApp

private final class OutlineFoldWindow: NSWindow {
  override var isKeyWindow: Bool { true }
}

private final class OutlineFoldHost<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor final class OutlineFoldTests: XCTestCase {
  func testDraggingBothEdgesFoldsAndRestoresSavedWidth() async throws {
    _ = NSApplication.shared
    let domain = "FolioOutlineFold." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let prefs = Preferences(defaults: defaults)
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let model = Workspace(preferences: prefs, support: base, isolated: true)
    defer {
      model.tearDown()
      try? FileManager.default.removeItem(at: base)
    }
    let entries = [
      OutlineEntry(target: 0, level: 1, title: "One"),
      OutlineEntry(target: 1, level: 2, title: "Two"),
    ]
    let window = OutlineFoldWindow(
      contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = OutlineFoldHost(
      rootView: Color.clear.modifier(DocumentOutline(model: model, entries: entries) { _ in }))
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }

    func mouse(_ type: NSEvent.EventType, x: CGFloat) throws {
      let event = try XCTUnwrap(
        NSEvent.mouseEvent(
          with: type, location: NSPoint(x: x, y: 300), modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
      window.sendEvent(event)
    }
    func drag(from: CGFloat, to: CGFloat) async throws {
      try mouse(.leftMouseDown, x: from)
      for step in 1...8 {
        try mouse(.leftMouseDragged, x: from + (to - from) * CGFloat(step) / 8)
        try await Task.sleep(for: .milliseconds(20))
      }
      try mouse(.leftMouseUp, x: to)
      try await Task.sleep(for: .milliseconds(100))
    }

    for position in [OutlinePosition.left, .right] {
      prefs.outlinePosition = position
      prefs.outlineWidth = 200
      prefs.outlineFolded = false
      try await Task.sleep(for: .milliseconds(100))
      let left = position == .left
      try await drag(from: left ? 200 : 700, to: left ? 0 : 900)
      XCTAssertTrue(prefs.outlineFolded)
      XCTAssertEqual(try XCTUnwrap(prefs.outlineWidth), 200, accuracy: 1)
      XCTAssertTrue(Preferences(defaults: defaults).outlineFolded)
      window.setContentSize(NSSize(width: 600, height: 600))
      try await Task.sleep(for: .milliseconds(100))
      XCTAssertTrue(prefs.outlineFolded)
      window.setContentSize(NSSize(width: 900, height: 600))
      try await Task.sleep(for: .milliseconds(100))
      try await drag(from: left ? 4 : 896, to: left ? 80 : 820)
      XCTAssertFalse(prefs.outlineFolded)
      XCTAssertEqual(try XCTUnwrap(prefs.outlineWidth), 200, accuracy: 1)
    }
  }
}
