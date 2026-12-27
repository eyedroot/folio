import AppKit
import FolioCore
import FolioSheets
import XCTest

@testable import FolioApp

@MainActor final class SheetDrawingLayerTests: XCTestCase {
  func testCornerResizeKeepsOppositeCornerAndImageAspectRatio() {
    let frame = NSRect(x: 100, y: 100, width: 200, height: 100)
    let resized = SheetDrawingLayer.resizedFrame(
      frame, corner: .topLeft, to: NSPoint(x: 50, y: 75), preserveAspect: true,
      minimum: NSSize(width: 12, height: 12))
    XCTAssertEqual(resized.maxX, frame.maxX)
    XCTAssertEqual(resized.maxY, frame.maxY)
    XCTAssertEqual(resized.width / resized.height, 2, accuracy: 0.0001)
    let crossing = SheetDrawingLayer.resizedFrame(
      frame, corner: .bottomRight, to: NSPoint(x: -500, y: -500), preserveAspect: false,
      minimum: NSSize(width: 100, height: 80))
    XCTAssertEqual(crossing.origin, frame.origin)
    XCTAssertEqual(crossing.size, NSSize(width: 100, height: 80))
  }

  private func withLayer(
    _ run: (SheetDrawingLayer, SheetGridDocument, SpreadsheetSession, NSWindow, [SheetDrawing])
      throws -> Void
  ) throws {
    _ = NSApplication.shared
    let base = FileManager.default.temporaryDirectory.appending(
      path: "FolioDrawing-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let root = base.appending(path: "Vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let file = try vault.createWorkbook("Test.xlsx", bytes: XLSXCodec.encode(Workbook()))
    var sheet = Worksheet(name: "Sheet1")
    sheet.drawings = [
      SheetDrawing(
        content: .shape(.rect), frame: NSRect(x: 100, y: 100, width: 160, height: 100),
        fill: 0xFF0000, stroke: 0x000000),
      SheetDrawing(
        content: .shape(.ellipse), frame: NSRect(x: 130, y: 100, width: 100, height: 100),
        fill: 0x00FF00, stroke: 0x000000),
    ]
    let session = SpreadsheetSession(vault: vault, file: file, book: Workbook(sheets: [sheet]))
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 650, height: 400),
      styleMask: [.titled], backing: .buffered, defer: false)
    let container = SheetGridContainer(session: session, accent: .systemTeal)
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }
    window.contentView = container
    window.orderBackOnBuiltInDisplay()
    container.layoutSubtreeIfNeeded()
    container.update(
      session: session, accent: .systemTeal, revision: session.revision,
      sheetIndex: session.activeSheet, selection: session.selection, anchor: session.anchor,
      focus: session.gridFocus)
    try run(SheetDrawingLayer(), container.grid, session, window, sheet.drawings)
  }

  func testTopmostHitAndTransparentShapeCorners() throws {
    try withLayer { layer, grid, session, _, drawings in
      XCTAssertEqual(layer.hit(at: NSPoint(x: 180, y: 150), in: grid), drawings[1].id)
      XCTAssertEqual(layer.hit(at: NSPoint(x: 131, y: 101), in: grid), drawings[0].id)
      XCTAssertNil(layer.hit(at: NSPoint(x: 10, y: 10), in: grid))
      session.selectedDrawingID = drawings[1].id
      XCTAssertEqual(layer.hit(at: NSPoint(x: 130, y: 100), in: grid), drawings[1].id)
    }
  }

  func testDragAndResizeCommitOnceAndUndo() throws {
    try withLayer { layer, grid, session, window, drawings in
      @MainActor func event(_ type: NSEvent.EventType, _ point: NSPoint) throws -> NSEvent {
        try XCTUnwrap(
          NSEvent.mouseEvent(
            with: type, location: grid.convert(point, to: nil),
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
            pressure: type == .leftMouseUp ? 0 : 1))
      }
      let start = NSPoint(x: 180, y: 150)
      let end = NSPoint(x: 220, y: 180)
      window.postEvent(try event(.leftMouseUp, end), atStart: true)
      window.postEvent(try event(.leftMouseDragged, end), atStart: true)
      XCTAssertTrue(layer.mouseDown(with: try event(.leftMouseDown, start), in: grid))
      XCTAssertEqual(session.selectedDrawingID, drawings[1].id)
      XCTAssertEqual(session.sheet.drawings[1].frame.origin, NSPoint(x: 170, y: 130))
      session.undo.undo()
      XCTAssertEqual(session.sheet.drawings[1].frame, drawings[1].frame)
      session.undo.redo()
      let resizedStart = NSPoint(x: 270, y: 230)
      let resizedEnd = NSPoint(x: 310, y: 250)
      window.postEvent(try event(.leftMouseUp, resizedEnd), atStart: true)
      window.postEvent(try event(.leftMouseDragged, resizedEnd), atStart: true)
      XCTAssertTrue(layer.mouseDown(with: try event(.leftMouseDown, resizedStart), in: grid))
      XCTAssertEqual(session.sheet.drawings[1].frame.size, NSSize(width: 140, height: 120))
      session.undo.undo()
      XCTAssertEqual(session.sheet.drawings[1].frame.size, drawings[1].frame.size)
    }
  }
}
