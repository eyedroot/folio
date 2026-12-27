import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

final class ResizeGuideTests: XCTestCase {
  private let measure = NoteMeasure(column: 736, pane: 1100)

  func testStandardAndPeerGuidesStayVisibleAndBounded() {
    let guides = ResizeGuides(
      measure: measure, placement: nil, minimum: 60, maximum: 6000,
      peers: [500, 510, 520, 500, 1200])
    XCTAssertEqual(guides.widths, [500, 510, 368, 552, 736, 918, 1100])
    XCTAssertTrue(guides.widths.allSatisfy { $0 <= 1100 })
  }

  func testCenteredAndAlignedDragAndOversizedTransition() {
    var centered = ResizeGuides(
      measure: measure, placement: nil, minimum: 60, maximum: 1100, peers: [])
    XCTAssertEqual(centered.width(from: 400, drag: 50, leading: false, bypass: true), 500)
    XCTAssertEqual(centered.width(from: 400, drag: 900, leading: false, bypass: true), 1100)
    var right = ResizeGuides(
      measure: measure, placement: .right, minimum: 60, maximum: 6000, peers: [])
    XCTAssertEqual(right.width(from: 400, drag: -50, leading: true, bypass: true), 450)
    XCTAssertEqual(right.width(from: 700, drag: -46, leading: true, bypass: true), 756)
    XCTAssertEqual(right.width(from: 800, drag: 42, leading: true, bypass: true), 726)
    XCTAssertEqual(right.width(from: 800, drag: -3000, leading: true, bypass: true), 6000)
  }

  func testSnapHysteresisAndBypass() {
    var guides = ResizeGuides(
      measure: measure, placement: .left, minimum: 60, maximum: 1100, peers: [500])
    XCTAssertEqual(guides.width(from: 400, drag: 96, leading: false, bypass: false), 500)
    XCTAssertEqual(guides.width(from: 400, drag: 109, leading: false, bypass: false), 500)
    XCTAssertEqual(guides.width(from: 400, drag: 111, leading: false, bypass: false), 511)
    XCTAssertNil(guides.snapped)
    XCTAssertEqual(guides.width(from: 400, drag: 100, leading: false, bypass: true), 500)
    XCTAssertNil(guides.snapped)
    XCTAssertEqual(guides.width(from: 400, drag: 334, leading: false, bypass: false), 736)
  }

  func testOffsetsAndNarrowBounds() {
    let centered = ResizeGuides(
      measure: measure, placement: nil, minimum: 60, maximum: 1100, peers: [])
    XCTAssertEqual(centered.offsets(for: 500), [-250, 250])
    let left = ResizeGuides(
      measure: measure, placement: .left, minimum: 60, maximum: 1100, peers: [])
    XCTAssertEqual(left.offsets(for: 500), [132])
    XCTAssertEqual(left.offsets(for: 800), [-400, 400])
    let right = ResizeGuides(
      measure: measure, placement: .right, minimum: 60, maximum: 1100, peers: [])
    XCTAssertEqual(right.offsets(for: 500), [-132])
    var narrow = ResizeGuides(
      measure: NoteMeasure(column: 40, pane: 50), placement: nil, minimum: 60, maximum: 50,
      peers: [])
    XCTAssertTrue(narrow.widths.isEmpty)
    XCTAssertEqual(narrow.width(from: 80, drag: -100, leading: false, bypass: false), 60)
  }
}
