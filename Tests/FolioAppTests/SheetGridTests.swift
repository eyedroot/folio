import AppKit
import FolioCore
import FolioSheets
import XCTest

@testable import FolioApp

@MainActor final class SheetGridTests: XCTestCase {
  func testColumnWidthsClampAndBoundariesPickTheNextCell() {
    let metrics = SheetGridMetrics(
      columnCount: 4, rowCount: 4, columnWidths: [0: 2, 1: 200, 2: 10])
    XCTAssertEqual(metrics.width(of: 0), 46)
    XCTAssertEqual(metrics.width(of: 1), 550)
    XCTAssertEqual(metrics.width(of: 2), 78)
    XCTAssertEqual(metrics.width(of: 3), 112)
    XCTAssertEqual(metrics.address(at: NSPoint(x: 0, y: 0)), CellAddress(row: 0, column: 0))
    XCTAssertEqual(metrics.address(at: NSPoint(x: 45.99, y: 25.99)), CellAddress(row: 0, column: 0))
    XCTAssertEqual(metrics.address(at: NSPoint(x: 46, y: 26)), CellAddress(row: 1, column: 1))
    XCTAssertEqual(metrics.address(at: NSPoint(x: 596, y: 52)), CellAddress(row: 2, column: 2))
    XCTAssertNil(metrics.address(at: NSPoint(x: -1, y: 0)))
    XCTAssertNil(metrics.address(at: NSPoint(x: metrics.width, y: 0)))
    XCTAssertNil(metrics.address(at: NSPoint(x: 0, y: metrics.height)))
  }

  func testVisibleAreaAndSelectionUseVariableColumnWidths() {
    let metrics = SheetGridMetrics(columnCount: 4, rowCount: 100, columnWidths: [1: 30])
    let selection = metrics.selectionRect(
      from: CellAddress(row: 3, column: 2), to: CellAddress(row: 1, column: 0))
    XCTAssertEqual(selection, NSRect(x: 0, y: 26, width: 112 + 218 + 112, height: 78))
    XCTAssertEqual(metrics.visibleRows(in: NSRect(x: 110, y: 52, width: 5, height: 26)), 2..<3)
    XCTAssertEqual(metrics.visibleColumns(in: NSRect(x: 110, y: 52, width: 5, height: 26)), 0..<2)
    XCTAssertEqual(metrics.visibleColumns(in: NSRect(x: 112, y: 0, width: 218, height: 10)), 1..<2)
  }

  func testSheetExtentsRemainInsideExcelLimits() {
    XCTAssertEqual(SheetGridMetrics.minimumColumns, 26)
    XCTAssertEqual(SheetGridMetrics.minimumRows, 200)
    XCTAssertEqual(SheetGridMetrics.columnCount(used: 16_383, selected: 0), 16_384)
    XCTAssertEqual(SheetGridMetrics.rowCount(used: 1_048_575, selected: 0), 1_048_576)
    XCTAssertEqual(SheetGridMetrics.columnCount(used: 0, selected: 26), 47)
    XCTAssertEqual(SheetGridMetrics.rowCount(used: 0, selected: 200), 301)
  }
  private func key(_ code: UInt16, characters: String = "", modifiers: NSEvent.ModifierFlags = [])
    -> NSEvent
  {
    NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
      windowNumber: 0, context: nil, characters: characters,
      charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
  }

  private func withGrid(
    _ exercise: @MainActor (SheetGridContainer, SpreadsheetSession, NSWindow) async throws -> Void
  ) async throws {
    _ = NSApplication.shared
    let base = FileManager.default.temporaryDirectory.appending(
      path: "FolioGrid-" + UUID().uuidString)
    let vaultRoot = base.appending(path: "Vault")
    try FileManager.default.createDirectory(at: vaultRoot, withIntermediateDirectories: true)
    let vault = try Vault(root: vaultRoot)
    let book = Workbook(sheets: [Worksheet(name: "Sheet1", cells: [CellAddress("A1")!: "기존"])])
    let file = try vault.createWorkbook("테스트.xlsx", bytes: XLSXCodec.encode(book))
    let session = SpreadsheetSession(vault: vault, file: file, book: book)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 650, height: 400),
      styleMask: [.titled], backing: .buffered, defer: false)
    let grid = SheetGridContainer(session: session, accent: .systemTeal)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      try? FileManager.default.removeItem(at: base)
    }
    window.contentView = grid
    window.orderBackOnBuiltInDisplay()
    grid.layoutSubtreeIfNeeded()
    grid.update(
      session: session, accent: .systemTeal, revision: session.revision,
      sheetIndex: session.activeSheet, selection: session.selection, anchor: session.anchor,
      focus: session.gridFocus)
    try await exercise(grid, session, window)
    let saved = await session.flush()
    XCTAssertTrue(saved)
  }

  private func point(
    _ grid: SheetGridDocument, at start: String, to end: String? = nil,
    modifiers: NSEvent.ModifierFlags = []
  ) throws {
    let window = try XCTUnwrap(grid.window)
    @MainActor func event(_ type: NSEvent.EventType, _ label: String) throws -> NSEvent {
      let cell = grid.metrics.cellRect(try XCTUnwrap(CellAddress(label)))
      let location = grid.convert(NSPoint(x: cell.midX, y: cell.midY), to: nil)
      return try XCTUnwrap(
        NSEvent.mouseEvent(
          with: type, location: location, modifierFlags: modifiers,
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
    }
    window.postEvent(try event(.leftMouseUp, end ?? start), atStart: true)
    if let end { window.postEvent(try event(.leftMouseDragged, end), atStart: true) }
    grid.mouseDown(with: try event(.leftMouseDown, start))
  }

  func testInlineFormulaPicksCellsWithoutChangingDestinationOrCommittingEarly() async throws {
    try await withGrid { container, session, window in
      let grid = container.grid
      session.paste("1\t2\t3")
      let d1 = try XCTUnwrap(CellAddress("D1"))
      session.select(d1)
      grid.keyDown(with: self.key(24, characters: "="))
      let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
      XCTAssertEqual(editor.string, "=")
      let before = session.revision
      try self.point(grid, at: "A1")
      XCTAssertTrue(window.firstResponder === editor)
      XCTAssertEqual(session.formula, "=A1")
      XCTAssertEqual(session.selectionLabel, "D1")
      XCTAssertEqual(session.revision, before)
      XCTAssertNil(session.sheet.cells[d1])
      guard window.firstResponder === editor else { return }
      editor.insertText("+(", replacementRange: editor.selectedRange())
      try self.point(grid, at: "B1")
      editor.insertText("*", replacementRange: editor.selectedRange())
      try self.point(grid, at: "C1")
      editor.insertText(")", replacementRange: editor.selectedRange())
      XCTAssertEqual(editor.string, "=A1+(B1*C1)")
      editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      XCTAssertEqual(session.values[d1], .number(7))
      XCTAssertEqual(session.selectionLabel, "D2")
      XCTAssertTrue(window.firstResponder === grid)
      session.undo.undo()
      XCTAssertNil(session.sheet.cells[d1])
      XCTAssertEqual(session.sheet.cells[CellAddress("A1")!], "1")
      session.undo.redo()
      let saved = await session.flush()
      XCTAssertTrue(saved)
      let reopened = try await SpreadsheetSession.open(vault: session.vault, path: session.path)
      XCTAssertEqual(reopened.sheet.cells[d1], "=A1+(B1*C1)")
      XCTAssertEqual(reopened.values[d1], .number(7))
    }
  }

  func testDragAndReplacePickedRangeThenEscapeLeavesOriginalCell() async throws {
    try await withGrid { container, session, window in
      session.select(CellAddress("D1")!)
      session.formula = "8"
      session.commitFormula()
      let before = session.revision
      container.grid.beginEditing(replace: true)
      let text = try XCTUnwrap(window.firstResponder as? NSTextView)
      text.insertText("=(", replacementRange: text.selectedRange())
      try self.point(container.grid, at: "A1")
      XCTAssertEqual(session.formula, "=(A1")
      guard window.firstResponder === text else { return XCTFail("Reference click lost focus") }
      try self.point(container.grid, at: "B1")
      XCTAssertEqual(text.string, "=(B1")
      text.insertText("+SUM(", replacementRange: text.selectedRange())
      try self.point(container.grid, at: "C3", to: "A2")
      XCTAssertEqual(text.string, "=(B1+SUM(A2:C3")
      text.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
      XCTAssertEqual(session.selectionLabel, "D1")
      XCTAssertEqual(session.formula, "8")
      XCTAssertEqual(session.revision, before)
      XCTAssertTrue(window.firstResponder === container.grid)
    }
  }

  func testClickAfterPlainTextCommitsAndSelectsDestination() async throws {
    try await withGrid { container, session, window in
      container.grid.beginEditing(replace: true)
      let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
      editor.insertText("메모 = 값", replacementRange: editor.selectedRange())
      try self.point(container.grid, at: "C3")
      XCTAssertEqual(session.selectionLabel, "C3")
      XCTAssertEqual(session.sheet.cells[CellAddress("A1")!], "메모 = 값")
      XCTAssertTrue(window.firstResponder === container.grid)
    }
  }

  func testKeyboardMovementAndRangeSelection() async throws {
    try await withGrid { grid, session, _ in
      grid.grid.keyDown(with: self.key(124))
      XCTAssertEqual(session.selection, CellAddress("B1"))
      grid.grid.keyDown(with: self.key(125, modifiers: .shift))
      XCTAssertEqual(session.selection, CellAddress("B2"))
      XCTAssertEqual(session.anchor, CellAddress("B1"))
      grid.grid.keyDown(with: self.key(48, characters: "\t"))
      XCTAssertEqual(session.selection, CellAddress("C2"))
      XCTAssertEqual(session.anchor, session.selection)
    }
  }

  func testInlineKoreanInputCommitsAndEscapeRestoresCell() async throws {
    try await withGrid { grid, session, window in
      grid.grid.beginEditing(replace: false)
      let text = try XCTUnwrap(window.firstResponder as? NSTextView)
      text.insertText(" 메모", replacementRange: text.selectedRange())
      let field = try XCTUnwrap(grid.grid.subviews.compactMap { $0 as? NSTextField }.first)
      XCTAssertTrue(
        grid.grid.control(
          field, textView: text, doCommandBy: #selector(NSResponder.insertNewline(_:))))
      XCTAssertEqual(session.sheet.cells[CellAddress("A1")!], "기존 메모")
      XCTAssertEqual(session.selection, CellAddress("A2"))
      grid.grid.beginEditing(replace: false)
      let second = try XCTUnwrap(window.firstResponder as? NSTextView)
      second.insertText("버릴 내용", replacementRange: second.selectedRange())
      let nextField = try XCTUnwrap(grid.grid.subviews.compactMap { $0 as? NSTextField }.first)
      XCTAssertTrue(
        grid.grid.control(
          nextField, textView: second, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
      XCTAssertNil(session.sheet.cells[CellAddress("A2")!])
      XCTAssertEqual(session.formula, "")
      XCTAssertTrue(window.firstResponder === grid.grid)
    }
  }

  func testEditingCommitsBeforeFocusLeavesTheGrid() async throws {
    try await withGrid { grid, session, window in
      grid.grid.beginEditing(replace: false)
      let text = try XCTUnwrap(window.firstResponder as? NSTextView)
      text.insertText(" 저장", replacementRange: text.selectedRange())
      window.makeFirstResponder(grid.grid)
      XCTAssertEqual(session.sheet.cells[CellAddress("A1")!], "기존 저장")
      XCTAssertFalse(session.pendingInput)
    }
  }

  func testCellTypingDoesNotEnterWorkbookHistory() async throws {
    try await withGrid { grid, session, window in
      grid.grid.beginEditing(replace: false)
      let field = try XCTUnwrap(grid.grid.subviews.compactMap { $0 as? NSTextField }.first)
      XCTAssertFalse(field.undoManager === session.undo)
      let text = try XCTUnwrap(window.firstResponder as? NSTextView)
      text.insertText("!", replacementRange: text.selectedRange())
      XCTAssertFalse(session.undo.canUndo)
      window.makeFirstResponder(grid.grid)
      session.undo.undo()
      XCTAssertEqual(session.sheet.cells[CellAddress("A1")!], "기존")
    }
  }

  func testAddressEntrySelectsCellsAndRejectsInvalidInput() async throws {
    try await withGrid { _, session, _ in
      XCTAssertTrue(session.go(to: " c5 "))
      XCTAssertEqual(session.selectionLabel, "C5")
      XCTAssertTrue(session.go(to: "D4:B2"))
      XCTAssertEqual(session.selectionLabel, "B2:D4")
      for invalid in ["", "A0", "5", "A1:B2:C3", "XFE1", ":"] {
        XCTAssertFalse(session.go(to: invalid), invalid)
      }
      XCTAssertEqual(session.selectionLabel, "B2:D4")
    }
  }

  func testFormatToggleMakesAMixedRangeUniform() async throws {
    try await withGrid { _, session, _ in
      session.toggleBold()
      XCTAssertTrue(session.go(to: "A1:B1"))
      session.toggleBold()
      XCTAssertEqual(
        ["A1", "B1"].map { session.format(at: CellAddress($0)!).bold }, [true, true])
      session.toggleBold()
      XCTAssertEqual(
        ["A1", "B1"].map { session.format(at: CellAddress($0)!).bold }, [false, false])
    }
  }

  func testScrollingMovesTheCanvasInsteadOfGrowingIt() async throws {
    try await withGrid { grid, _, _ in
      let viewport = grid.scroll.contentView.bounds.size
      grid.scroll.contentView.scroll(to: NSPoint(x: 300, y: 1040))
      grid.scroll.reflectScrolledClipView(grid.scroll.contentView)
      XCTAssertEqual(
        grid.grid.canvas.frame, NSRect(origin: NSPoint(x: 300, y: 1040), size: viewport))
      XCTAssertEqual(grid.grid.canvas.bounds.origin, NSPoint(x: 300, y: 1040))
    }
  }
}
