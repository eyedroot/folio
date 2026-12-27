import AppKit
import FolioSheets
import XCTest

@testable import FolioApp

@MainActor private final class ChartFixtureView: NSView {
  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.windowBackgroundColor.setFill()
    bounds.fill()
    let cells: [CellAddress: SheetValue] = [
      CellAddress("A2")!: .text("1월"), CellAddress("A3")!: .text("2월"),
      CellAddress("A4")!: .text("3월"), CellAddress("A5")!: .text("4월"),
      CellAddress("B1")!: .text("수입"), CellAddress("C1")!: .text("지출"),
      CellAddress("B2")!: .number(35), CellAddress("B3")!: .number(70),
      CellAddress("B4")!: .number(-25), CellAddress("B5")!: .number(90),
      CellAddress("C2")!: .number(20), CellAddress("C3")!: .number(35),
      CellAddress("C4")!: .number(40), CellAddress("C5")!: .number(10),
    ]
    for (index, kind) in SheetChart.Kind.allCases.enumerated() {
      let chart = SheetChart(
        kind: kind, first: CellAddress("A1")!, last: CellAddress("C5")!, hasHeader: true,
        hasCategories: true)
      let column = index % 2
      let row = index / 2
      let frame = NSRect(x: 12 + column * 400, y: 12 + row * 280, width: 390, height: 270)
      SheetChartDrawing.draw(
        chart, title: "2026년 매출과 비용", values: cells, in: frame, accent: .systemTeal)
    }
  }
}

@MainActor final class SheetChartDrawingTests: XCTestCase {
  func testScaleUsesRoundStepsAndIncludesZeroForMixedAndSmallValues() {
    XCTAssertEqual(
      SheetChartDrawing.ticks(minimum: 12000, maximum: 17210),
      [0, 5000, 10000, 15000, 20000])
    XCTAssertEqual(SheetChartDrawing.ticks(minimum: -25, maximum: 90), [-50, 0, 50, 100])
    let small = SheetChartDrawing.ticks(minimum: -0.0001, maximum: 0.0002)
    XCTAssertTrue(small.contains(0))
    XCTAssertTrue(small.allSatisfy(\.isFinite))
    XCTAssertEqual(SheetChartDrawing.ticks(minimum: 0, maximum: 0).last, 1)
    XCTAssertLessThanOrEqual(
      SheetChartDrawing.ticks(minimum: 0, maximum: .greatestFiniteMagnitude).count, 7)
  }

  func testChartsRenderInLightAndDarkAppearance() throws {
    _ = NSApplication.shared
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 824, height: 572), styleMask: [.titled],
      backing: .buffered, defer: false)
    let view = ChartFixtureView(frame: NSRect(x: 0, y: 0, width: 824, height: 572))
    window.contentView = view
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }
    for (name, appearance) in [("Light", NSAppearance.Name.aqua), ("Dark", .darkAqua)] {
      window.appearance = NSAppearance(named: appearance)
      view.needsDisplay = true
      let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: bitmap)
      for row in 0..<2 {
        for column in 0..<2 {
          let startX = Int((12 + column * 400) * bitmap.pixelsWide / 824)
          let endX = Int((402 + column * 400) * bitmap.pixelsWide / 824)
          let startY = Int((12 + row * 280) * bitmap.pixelsHigh / 572)
          let endY = Int((282 + row * 280) * bitmap.pixelsHigh / 572)
          var colorful = 0
          for y in stride(from: startY, to: min(endY, bitmap.pixelsHigh), by: 3) {
            for x in stride(from: startX, to: min(endX, bitmap.pixelsWide), by: 3) {
              guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
              if color.saturationComponent > 0.25 && color.brightnessComponent > 0.2 {
                colorful += 1
              }
            }
          }
          XCTAssertGreaterThan(colorful, 80, "Chart at row \(row), column \(column), \(name)")
        }
      }
      if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
        let folder = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
          .write(to: folder.appending(path: "Sheet-Charts-\(name).png"))
      }
    }
  }
}
