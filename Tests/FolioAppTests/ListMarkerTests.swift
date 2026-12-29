import AppKit
import FolioCore
import FolioEditor
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class ListMarkerTests: XCTestCase {
  func testMarkersLineUpWithTheText() async throws {
    for depth in 0...2 {
      let bullet = try await drawn(marker: "•", depth: depth, text: "E")
      XCTAssertEqual(middle(bullet.marker), middle(bullet.text), accuracy: 0.3, "level \(depth)")
    }
    let number = try await drawn(marker: "1.", depth: 0, text: "E")
    XCTAssertEqual(number.marker.upperBound, number.text.upperBound, accuracy: 0.5)
    let task = try await drawn(marker: "•", checked: false, depth: 0, text: "E")
    XCTAssertEqual(middle(task.marker), middle(task.text), accuracy: 0.3)
  }

  private func middle(_ range: Range<Double>) -> Double {
    (range.lowerBound + range.upperBound) / 2
  }

  /// The rows of points that the marker and the text cover, from the top of the line.
  private func drawn(marker: String, checked: Bool? = nil, depth: Int, text: String) async throws
    -> (marker: Range<Double>, text: Range<Double>)
  {
    _ = NSApplication.shared
    let domain = "FolioListMarker." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let block = ReadingBlock.list(
      marker: marker, checked: checked, line: 0, depth: depth, text: text)
    let size = NSSize(width: 200, height: 40)
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered,
      defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    let host = NSHostingView(
      rootView: TextBlockRow(block: block, typography: NoteTypography(), tint: .black) {
        NoteText(markdown: text, preferences: Preferences(defaults: defaults), onLink: { _ in })
      }.frame(width: size.width, height: size.height, alignment: .topLeading).background(.white))
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    defer {
      window.contentView = nil
      window.orderOut(nil)
    }
    try await Task.sleep(for: .milliseconds(200))
    let scale = 4
    let bitmap = try XCTUnwrap(
      NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale,
        pixelsHigh: Int(size.height) * scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    bitmap.size = size
    host.cacheDisplay(in: host.bounds, to: bitmap)
    // The marker has a column of 18 points, and the text begins 8 points after it.
    let edge = (2 + depth * 24 + 18 + 4) * scale
    func rows(_ columns: Range<Int>) throws -> Range<Double> {
      let inked = (0..<bitmap.pixelsHigh).filter { y in
        columns.contains { (bitmap.colorAt(x: $0, y: y)?.brightnessComponent ?? 1) < 0.92 }
      }
      let first = try XCTUnwrap(inked.first)
      let last = try XCTUnwrap(inked.last)
      return Double(first) / Double(scale)..<Double(last + 1) / Double(scale)
    }
    return (try rows(0..<edge), try rows(edge..<bitmap.pixelsWide))
  }
}
