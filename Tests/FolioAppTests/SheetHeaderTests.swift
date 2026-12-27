import AppKit
import FolioCore
import FolioSheets
import FolioStrings
import XCTest

@testable import FolioApp

@MainActor final class SheetHeaderTests: XCTestCase {
  private func withGrid(
    _ body: @MainActor (SheetGridContainer, SpreadsheetSession, NSWindow) async throws -> Void
  ) async throws {
    _ = NSApplication.shared
    let base = FileManager.default.temporaryDirectory.appending(
      path: "FolioHeaders-" + UUID().uuidString)
    let root = base.appending(path: "vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let book = Workbook(sheets: [
      Worksheet(
        name: "Sheet1",
        cells: [
          CellAddress("A1")!: "a long entry to auto-fit the first column",
          CellAddress("A3")!: "third",
          CellAddress("B1")!: "second",
        ])
    ])
    let file = try vault.createWorkbook("book.xlsx", bytes: XLSXCodec.encode(book))
    let session = SpreadsheetSession(vault: vault, file: file, book: book)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 650, height: 400), styleMask: [.titled],
      backing: .buffered, defer: false)
    let container = SheetGridContainer(session: session, accent: .systemTeal)
    window.contentView = container
    window.orderBackOnBuiltInDisplay()
    container.layoutSubtreeIfNeeded()
    update(container, session)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      try? FileManager.default.removeItem(at: base)
    }
    try await body(container, session, window)
  }

  private func update(_ container: SheetGridContainer, _ session: SpreadsheetSession) {
    container.update(
      session: session, accent: .systemTeal, revision: session.revision,
      sheetIndex: session.activeSheet, selection: session.selection, anchor: session.anchor,
      focus: session.gridFocus)
  }

  private func event(
    _ type: NSEvent.EventType, header: SheetGridHeader, point: NSPoint,
    count: Int = 1, modifiers: NSEvent.ModifierFlags = []
  ) throws -> NSEvent {
    let window = try XCTUnwrap(header.window)
    return try XCTUnwrap(
      NSEvent.mouseEvent(
        with: type, location: header.convert(point, to: nil), modifierFlags: modifiers,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, eventNumber: 0, clickCount: count, pressure: type == .leftMouseUp ? 0 : 1))
  }

  private func click(
    _ header: SheetGridHeader, at start: NSPoint, to end: NSPoint? = nil,
    count: Int = 1, modifiers: NSEvent.ModifierFlags = []
  ) throws {
    let window = try XCTUnwrap(header.window)
    if count == 1 || header.axis == .rows {
      window.postEvent(try event(.leftMouseUp, header: header, point: end ?? start), atStart: true)
      if let end {
        window.postEvent(try event(.leftMouseDragged, header: header, point: end), atStart: true)
      }
    }
    header.mouseDown(
      with: try event(
        .leftMouseDown, header: header, point: start, count: count, modifiers: modifiers))
  }

  private func menu(_ header: SheetGridHeader, at point: NSPoint) throws -> NSMenu {
    try XCTUnwrap(header.menu(for: event(.rightMouseDown, header: header, point: point)))
  }

  private func choose(_ title: String, in menu: NSMenu) throws {
    let item = try XCTUnwrap(menu.items.first { $0.title == title })
    XCTAssertTrue(item.isEnabled)
    NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item)
  }

  func testAccessibilityTracksHeadersAndWorksheetChangesWithoutAnotherGridClick() async throws {
    try await withGrid { container, session, window in
      XCTAssertTrue(window.makeFirstResponder(container.grid))
      @MainActor func label() -> String? { container.grid.accessibilityValue() as? String }
      XCTAssertEqual(label(), "A1, a long entry to auto-fit the first column")
      try self.click(container.columns, at: NSPoint(x: 57, y: 12), to: NSPoint(x: 169, y: 12))
      XCTAssertTrue(label()?.hasPrefix("A:B") == true)
      session.addSheet()
      self.update(container, session)
      XCTAssertEqual(label(), "A1")
      session.paste("12")
      self.update(container, session)
      XCTAssertEqual(label(), "A1, 12")
    }
  }

  func testEachTabKeepsItsRangeAndScrollOffsetThroughRenameAndReorder() async throws {
    try await withGrid { container, session, _ in
      XCTAssertTrue(session.go(to: "C35:E40"))
      self.update(container, session)
      let clip = container.scroll.contentView
      clip.scroll(to: NSPoint(x: 75, y: 802))
      container.scroll.reflectScrolledClipView(clip)
      let old = clip.bounds.origin
      XCTAssertGreaterThan(old.y, 700)
      session.addSheet()
      self.update(container, session)
      XCTAssertEqual(session.selectionLabel, "A1")
      XCTAssertEqual(clip.bounds.origin, .zero)
      session.selectHeader(.columns, index: 1)
      session.selectHeader(.columns, index: 3, extending: true)
      self.update(container, session)
      XCTAssertTrue(session.renameSheet(0, to: "회계"))
      XCTAssertTrue(session.moveSheet(from: 0, to: 1))
      session.useSheet(1)
      self.update(container, session)
      XCTAssertEqual(session.selectionLabel, "C35:E40")
      XCTAssertEqual(clip.bounds.origin.x, old.x, accuracy: 1)
      XCTAssertEqual(clip.bounds.origin.y, old.y, accuracy: 1)
      session.useSheet(0)
      self.update(container, session)
      XCTAssertEqual(session.selectedAxis, .columns)
      XCTAssertEqual(session.selectionLabel, "B:D")
    }
  }

  func testHeaderDragShiftAndContextMenuTarget() async throws {
    try await withGrid { container, session, _ in
      try self.click(container.rows, at: NSPoint(x: 15, y: 13), to: NSPoint(x: 15, y: 65))
      XCTAssertEqual(session.selectedAxis, .rows)
      XCTAssertEqual(session.selectedIndices(.rows), 0...2)
      let inside = try self.menu(container.rows, at: NSPoint(x: 15, y: 39))
      XCTAssertEqual(session.selectedIndices(.rows), 0...2)
      XCTAssertTrue(inside.items.contains { $0.title == L("Delete Rows (\(3))") })
      let outside = try self.menu(container.rows, at: NSPoint(x: 15, y: 117))
      XCTAssertEqual(session.selectedIndices(.rows), 4...4)
      XCTAssertTrue(outside.items.contains { $0.title == L("Add Row Above") })
      try self.click(container.rows, at: NSPoint(x: 15, y: 13))
      try self.click(container.rows, at: NSPoint(x: 15, y: 65), modifiers: .shift)
      XCTAssertEqual(session.selectedIndices(.rows), 0...2)
    }
  }

  func testContextMenuInsertAndClearWholeColumn() async throws {
    try await withGrid { container, session, _ in
      let menu = try self.menu(container.columns, at: NSPoint(x: 56, y: 13))
      XCTAssertEqual(session.selectedAxis, .columns)
      try self.choose(L("Add Column to the Left"), in: menu)
      XCTAssertNil(session.sheet.cells[CellAddress("A1")!])
      XCTAssertEqual(
        session.sheet.cells[CellAddress("B1")!], "a long entry to auto-fit the first column")
      session.undo.undo()
      let reset = try self.menu(container.columns, at: NSPoint(x: 56, y: 13))
      try self.choose(L("Clear Contents"), in: reset)
      XCTAssertNil(session.sheet.cells[CellAddress("A1")!])
      XCTAssertNil(session.sheet.cells[CellAddress("A3")!])
      XCTAssertEqual(session.sheet.cells[CellAddress("B1")!], "second")
      session.undo.undo()
      XCTAssertNotNil(session.sheet.cells[CellAddress("A1")!])
    }
  }

  func testResizeRowsAndDoubleClickColumnAutoFit() async throws {
    try await withGrid { container, session, _ in
      try self.click(container.rows, at: NSPoint(x: 15, y: 26), to: NSPoint(x: 15, y: 50))
      XCTAssertEqual(session.sheet.rowHeights[0], 50)
      self.update(container, session)
      XCTAssertEqual(container.grid.metrics.rowOffset(1), 50)
      let menu = try self.menu(container.rows, at: NSPoint(x: 15, y: 20))
      try self.choose(L("Reset"), in: menu)
      XCTAssertNil(session.sheet.rowHeights[0])
      try self.click(container.columns, at: NSPoint(x: 112, y: 13), count: 2)
      XCTAssertGreaterThan(session.sheet.columnWidths[0] ?? 0, 16)
    }
  }

  func testHeaderDoesNotMoveSelectionDuringMarkedText() async throws {
    try await withGrid { container, session, window in
      container.grid.beginEditing(replace: false)
      let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
      editor.setMarkedText(
        "한", selectedRange: NSRange(location: 1, length: 0),
        replacementRange: editor.selectedRange())
      XCTAssertTrue(editor.hasMarkedText())
      let before = session.selection
      let down = try self.event(
        .leftMouseDown, header: container.rows, point: NSPoint(x: 15, y: 39))
      container.rows.mouseDown(with: down)
      XCTAssertEqual(session.selection, before)
      XCTAssertTrue(window.firstResponder === editor)
      XCTAssertTrue(editor.hasMarkedText())
      XCTAssertNil(try self.menuEvent(container.rows, at: NSPoint(x: 15, y: 39)))
      editor.unmarkText()
    }
  }

  private func menuEvent(_ header: SheetGridHeader, at point: NSPoint) throws -> NSMenu? {
    header.menu(for: try event(.rightMouseDown, header: header, point: point))
  }
}
