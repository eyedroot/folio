import AppKit
import FolioCore
import FolioSheets
import FolioStrings
import XCTest

@testable import FolioApp

@MainActor final class WorksheetTabsTests: XCTestCase {
  private func withSheet(_ run: (SpreadsheetSession, Vault) async throws -> Void) async throws {
    let base = FileManager.default.temporaryDirectory.appending(
      path: "FolioTabs-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let root = base.appending(path: "vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let session = try await SpreadsheetSession.create(vault: vault, path: "Workbook.xlsx")
    try await run(session, vault)
  }

  func testRenameAndMovePreserveActiveSheetAndUndoCellChanges() async throws {
    try await withSheet { session, vault in
      session.formula = "first"
      session.commitFormula()
      session.addSheet()
      session.formula = "second"
      session.commitFormula()
      session.addSheet()
      session.formula = "third"
      session.commitFormula()
      XCTAssertFalse(session.canRenameSheet(2, to: "sheet1"))
      XCTAssertFalse(session.canRenameSheet(2, to: "History"))
      XCTAssertTrue(session.renameSheet(2, to: "셋째"))
      XCTAssertTrue(session.moveSheet(from: 2, to: 0))
      XCTAssertEqual(session.sheetNames, ["셋째", "Sheet1", "Sheet2"])
      XCTAssertEqual(session.activeSheet, 0)
      XCTAssertEqual(session.formula, "third")
      session.undo.undo()
      XCTAssertEqual(session.sheetNames, ["Sheet1", "Sheet2", "셋째"])
      XCTAssertEqual(session.activeSheet, 2)
      session.undo.undo()
      XCTAssertEqual(session.sheetNames[2], "Sheet3")
      session.undo.undo()
      XCTAssertEqual(session.formula, "")
      session.undo.redo()
      session.undo.redo()
      session.undo.redo()
      XCTAssertEqual(session.sheetNames, ["셋째", "Sheet1", "Sheet2"])
      XCTAssertEqual(session.formula, "third")
      let saved = await session.flush()
      XCTAssertTrue(saved)
      let reopened = try await SpreadsheetSession.open(vault: vault, path: session.path)
      XCTAssertEqual(reopened.sheetNames, ["셋째", "Sheet1", "Sheet2"])
      XCTAssertEqual(reopened.formula, "third")
      reopened.useSheet(1)
      XCTAssertEqual(reopened.formula, "first")
      reopened.useSheet(2)
      XCTAssertEqual(reopened.formula, "second")
    }
  }

  func testMoveAnotherSheetKeepsSelectionAndContent() async throws {
    try await withSheet { session, _ in
      session.addSheet()
      session.addSheet()
      session.useSheet(1)
      session.select(CellAddress("C4")!)
      session.formula = "selected"
      session.commitFormula()
      XCTAssertTrue(session.moveSheet(from: 0, to: 2))
      XCTAssertEqual(session.activeSheet, 0)
      XCTAssertEqual(session.sheetNames[session.activeSheet], "Sheet2")
      XCTAssertEqual(session.selection, CellAddress("C4"))
      XCTAssertEqual(session.formula, "selected")
      session.undo.undo()
      XCTAssertEqual(session.activeSheet, 1)
      XCTAssertEqual(session.selection, CellAddress("C4"))
      XCTAssertEqual(session.formula, "selected")
    }
  }

  func testContextMenuActionsTargetTheRightClickedSheet() async throws {
    _ = NSApplication.shared
    try await withSheet { session, _ in
      session.addSheet()
      session.addSheet()
      session.useSheet(0)
      let control = SheetTabControl(frame: NSRect(x: 0, y: 0, width: 80, height: 24))
      control.session = session
      control.sheetName = "Sheet2"
      var renameRequested = false
      control.rename = { renameRequested = true }
      let event = try XCTUnwrap(
        NSEvent.mouseEvent(
          with: .rightMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
          windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
      let menu = try XCTUnwrap(control.menu(for: event))
      let delete = try XCTUnwrap(menu.item(withTitle: L("Delete")))
      var requested = false
      control.requestDelete = { requested = true }
      NSApp.sendAction(try XCTUnwrap(delete.action), to: delete.target, from: delete)
      XCTAssertTrue(requested)
      XCTAssertEqual(session.sheetNames.count, 3)
      XCTAssertTrue(try XCTUnwrap(menu.item(withTitle: L("Duplicate"))).isEnabled)
      NSApp.sendAction(
        try XCTUnwrap(menu.items[0].action), to: menu.items[0].target, from: menu.items[0])
      XCTAssertTrue(renameRequested)
      NSApp.sendAction(
        try XCTUnwrap(menu.items[2].action), to: menu.items[2].target, from: menu.items[2])
      XCTAssertEqual(session.sheetNames, ["Sheet1", "Sheet3", "Sheet2"])
      XCTAssertEqual(session.sheetNames[session.activeSheet], "Sheet1")
    }
  }

  func testDuplicateAndRemoveRetainFormattingObjectsAndUndoAcrossSaves() async throws {
    try await withSheet { session, vault in
      session.deleteSheet(0)
      XCTAssertEqual(session.sheetNames, ["Sheet1"])
      session.paste("가계부\t1\n식비\t20")
      session.setFormat { $0.fill = 0xDDEEFF }
      session.resizeColumn(0, width: 19)
      session.resizeRow(0, height: 41)
      session.insertShape(.roundRect)
      let original = try XCTUnwrap(session.selectedDrawing)
      let longName = String(repeating: "가", count: 31)
      XCTAssertTrue(session.renameSheet(0, to: longName))
      session.duplicateSheet(0)
      XCTAssertEqual(session.sheetNames, [longName, String(longName.prefix(27)) + " (2)"])
      XCTAssertEqual(session.activeSheet, 1)
      XCTAssertEqual(session.sheet.drawings.first?.frame, original.frame)
      XCTAssertNotEqual(session.sheet.drawings.first?.id, original.id)
      XCTAssertEqual(session.format(at: CellAddress("A1")!).fill, 0xDDEEFF)
      XCTAssertEqual(session.sheet.rowHeights[0], 41)
      XCTAssertEqual(session.sheet.columnWidths[0], 19)
      session.undo.undo()
      XCTAssertEqual(session.sheetNames, [longName])
      session.undo.redo()
      XCTAssertEqual(session.sheetNames.count, 2)
      let saved = await session.flush()
      XCTAssertTrue(saved)
      let reopened = try await SpreadsheetSession.open(vault: vault, path: session.path)
      reopened.useSheet(1)
      reopened.select(CellAddress("B2")!)
      reopened.deleteSheet(0)
      XCTAssertEqual(reopened.activeSheet, 0)
      XCTAssertEqual(reopened.selectionLabel, "B2")
      XCTAssertEqual(reopened.formula, "20")
      let deleted = await reopened.flush()
      XCTAssertTrue(deleted)
      let one = try await SpreadsheetSession.open(vault: vault, path: session.path)
      XCTAssertEqual(one.sheetNames, [String(longName.prefix(27)) + " (2)"])
      XCTAssertEqual(one.sheet.drawings.count, 1)
      reopened.undo.undo()
      XCTAssertEqual(reopened.sheetNames.count, 2)
      XCTAssertEqual(reopened.selectionLabel, "B2")
      reopened.useSheet(0)
      XCTAssertEqual(reopened.sheet.drawings.first, original)
      reopened.undo.redo()
      XCTAssertEqual(reopened.sheetNames.count, 1)
      XCTAssertEqual(reopened.activeSheet, 0)
      let done = await reopened.flush()
      XCTAssertTrue(done)
    }
  }

  func testDropGapsIncludeTheFirstAndLastPositions() {
    XCTAssertEqual(SheetTabControl.destination(source: 2, target: 0, before: true, count: 3), 0)
    XCTAssertEqual(SheetTabControl.destination(source: 0, target: 2, before: false, count: 3), 2)
    XCTAssertEqual(SheetTabControl.destination(source: 0, target: 1, before: true, count: 3), 0)
    XCTAssertEqual(SheetTabControl.destination(source: 2, target: 1, before: false, count: 3), 2)
    XCTAssertNil(SheetTabControl.destination(source: 3, target: 0, before: true, count: 3))
  }
}
