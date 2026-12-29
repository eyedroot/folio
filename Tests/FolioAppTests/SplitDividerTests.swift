import AppKit
import XCTest

@testable import FolioApp

@MainActor final class SplitDividerTests: XCTestCase {
  func testNarrowSplitCanResizeBothWays() {
    let centered = SplitLayout(width: 510, proportion: 0.5)
    let left = SplitLayout(width: 510, proportion: 0)
    let right = SplitLayout(width: 510, proportion: 1)

    XCTAssertLessThan(left.left, centered.left)
    XCTAssertGreaterThan(right.left, centered.left)
    XCTAssertEqual(left.left, left.minimum)
    XCTAssertEqual(right.left, right.available - right.minimum)
    XCTAssertEqual(centered.available + SplitLayout.dividerWidth, 510)
  }

  func testWideSplitKeepsMinimumPaneWidths() {
    let left = SplitLayout(width: 1000, proportion: 0)
    let right = SplitLayout(width: 1000, proportion: 1)

    XCTAssertEqual(left.left, 290)
    XCTAssertEqual(right.available - right.left, 290)
  }

  func testPointerEnteringDividerChangesCursorAndHighlightsBeforePress() throws {
    _ = NSApplication.shared
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 120, height: 320), styleMask: [.titled],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let divider = SplitDividerView(
      frame: NSRect(x: 50, y: 0, width: SplitLayout.dividerWidth, height: 320))
    divider.accent = .systemGreen
    window.contentView?.addSubview(divider)
    window.orderBackOnBuiltInDisplay()
    let previous = NSCursor.current
    defer {
      previous.set()
      window.contentView = nil
      window.orderOut(nil)
    }
    func sample() throws -> NSColor {
      let image = try XCTUnwrap(divider.bitmapImageRepForCachingDisplay(in: divider.bounds))
      divider.cacheDisplay(in: divider.bounds, to: image)
      return try XCTUnwrap(
        image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2)?.usingColorSpace(.sRGB))
    }
    let before = try sample()
    let entered = try XCTUnwrap(
      NSEvent.enterExitEvent(
        with: .mouseEntered, location: CGPoint(x: 51, y: 85), modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
    NSCursor.iBeam.set()
    divider.mouseEntered(with: entered)
    XCTAssertEqual(NSCursor.current, NSCursor.columnResize)
    let during = try sample()
    XCTAssertNotEqual(before, during)
    XCTAssertGreaterThan(during.greenComponent, during.redComponent)
    divider.mouseExited(with: entered)
    XCTAssertEqual(try sample(), before)
  }

  func testDividerDragUsesInitialPosition() throws {
    let divider = SplitDividerView(frame: NSRect(x: 0, y: 0, width: 12, height: 400))
    divider.left = 250
    var received: [(CGFloat, CGFloat)] = []
    divider.onDrag = { received.append(($0, $1)) }
    func event(_ type: NSEvent.EventType, x: CGFloat) throws -> NSEvent {
      try XCTUnwrap(
        NSEvent.mouseEvent(
          with: type, location: NSPoint(x: x, y: 10), modifierFlags: [], timestamp: 0,
          windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
    divider.mouseDown(with: try event(.leftMouseDown, x: 5))
    divider.left = 260
    divider.mouseDragged(with: try event(.leftMouseDragged, x: 25))
    XCTAssertEqual(received.first?.0, 20)
    XCTAssertEqual(received.first?.1, 250)
  }
}
