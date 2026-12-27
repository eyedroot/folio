import AppKit
import FolioCore
import FolioSheets
import XCTest

@testable import FolioApp

@MainActor private final class CellDrawingFixture: NSView {
  let grid: SheetGridDocument
  init(grid: SheetGridDocument) {
    self.grid = grid
    super.init(frame: NSRect(x: 0, y: 0, width: 336, height: 104))
  }
  required init?(coder: NSCoder) { nil }
  override var isFlipped: Bool { true }
  override func draw(_ dirtyRect: NSRect) {
    NSColor.textBackgroundColor.setFill()
    bounds.fill()
    grid.drawCellContents(in: dirtyRect, editing: nil)
  }
}

@MainActor final class SheetCellDrawingTests: XCTestCase {
  func testBlankCellFillAndColoredBorderRender() async throws {
    _ = NSApplication.shared
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = try Vault(root: root)
    let session = try await SpreadsheetSession.create(vault: vault, path: "drawing.xlsx")
    session.setFormat {
      $0.fill = 0xCC2200
      $0.borders.bottom = SheetBorder(line: .thick, color: 0x00CC00)
    }
    let grid = SheetGridDocument(session: session, accent: .systemTeal)
    let view = CellDrawingFixture(grid: grid)
    let window = NSWindow(
      contentRect: view.bounds, styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = view
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    let rendered = try XCTUnwrap(NSBitmapImageRep(data: png))
    @MainActor func sample(_ x: Int, _ y: Int) throws -> NSColor {
      let scale = CGFloat(rendered.pixelsWide) / view.bounds.width
      return try XCTUnwrap(
        rendered.colorAt(x: Int(CGFloat(x) * scale), y: Int(CGFloat(y) * scale))?.usingColorSpace(
          .sRGB))
    }
    let fill = try sample(44, 12)
    let edge = try sample(44, 26)
    let adjacent = try sample(160, 12)
    XCTAssertGreaterThan(fill.redComponent - fill.greenComponent, 0.3)
    XCTAssertGreaterThan(edge.greenComponent - edge.redComponent, 0.3)
    XCTAssertEqual(adjacent.redComponent, adjacent.greenComponent, accuracy: 0.05)
    if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
      let folder = URL(fileURLWithPath: output)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try png.write(to: folder.appending(path: "Sheet-Formatted-Cells.png"))
    }
  }
}
