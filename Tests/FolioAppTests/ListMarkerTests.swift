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

  func testMarkersFollowDocumentFont() async throws {
    for family: String? in [nil, "Apple SD Gothic Neo"] {
      for size in [12, 14, 28] {
        var choice = FontChoice.Use.content.standard
        choice.family = family
        choice.size = size
        let tolerance = max(1, Double(size) / 20)
        let number = try await drawn(marker: "1.", depth: 0, text: "E", choice: choice)
        XCTAssertEqual(
          number.marker.upperBound, number.text.upperBound, accuracy: tolerance, "\(choice)")
        let task = try await drawn(
          marker: "•", checked: false, depth: 0, text: "문서", choice: choice)
        XCTAssertEqual(middle(task.marker), middle(task.text), accuracy: tolerance, "\(choice)")
        for text in ["E", "문서"] {
          let bullet = try await drawn(marker: "•", depth: 0, text: text, choice: choice)
          XCTAssertEqual(
            middle(bullet.marker), middle(bullet.text), accuracy: tolerance, "\(choice) \(text)")
        }
      }
    }
  }

  private func middle(_ range: Range<Double>) -> Double {
    (range.lowerBound + range.upperBound) / 2
  }

  /// The rows of points that the marker and the text cover, from the top of the line.
  private func drawn(
    marker: String, checked: Bool? = nil, depth: Int, text: String,
    choice: FontChoice = FontChoice.Use.content.standard
  ) async throws
    -> (marker: Range<Double>, text: Range<Double>)
  {
    _ = NSApplication.shared
    let domain = "FolioListMarker." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let block = ReadingBlock.list(
      marker: marker, checked: checked, line: 0, depth: depth, text: text)
    let preferences = Preferences(defaults: defaults)
    preferences.contentText = choice
    let typography = preferences.typography
    let size = NSSize(width: 136, height: 52)
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered,
      defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    let host = NSHostingView(
      rootView: TextBlockRow(block: block, typography: typography, tint: .black) {
        NoteText(markdown: text, preferences: preferences, onLink: { _ in })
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
    // Split the bitmap in the gap between the marker and the text.
    let edge = (2 + depth * 24 + max(18, 18 * choice.size / 16) + 4) * scale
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
