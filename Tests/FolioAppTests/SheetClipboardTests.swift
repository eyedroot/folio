import AppKit
import FolioCore
import FolioSheets
import XCTest

@testable import FolioApp

@MainActor final class SheetClipboardTests: XCTestCase {
  private func withSheet(_ run: (SpreadsheetSession, NSPasteboard, Vault) async throws -> Void)
    async throws
  {
    let base = FileManager.default.temporaryDirectory.appending(
      path: "FolioClipboard-" + UUID().uuidString)
    let root = base.appending(path: "vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let pasteboard = NSPasteboard(name: NSPasteboard.Name("FolioClipboard-" + UUID().uuidString))
    defer {
      pasteboard.releaseGlobally()
      try? FileManager.default.removeItem(at: base)
    }
    let vault = try Vault(root: root)
    let session = try await SpreadsheetSession.create(vault: vault, path: "test.xlsx")
    try await run(session, pasteboard, vault)
  }

  func testCopyMovesRelativeReferencesAndFormatWithUndoAndSave() async throws {
    try await withSheet { session, pasteboard, vault in
      XCTAssertTrue(session.go(to: "B2"))
      session.formula = "=A1+$A1+A$1+$A$1"
      session.commitFormula()
      session.toggleBold()
      XCTAssertTrue(session.copy(to: pasteboard))
      XCTAssertTrue(session.go(to: "C3"))
      XCTAssertTrue(session.paste(from: pasteboard))
      XCTAssertEqual(session.formula, "=B2+$A2+B$1+$A$1")
      XCTAssertTrue(session.format(at: CellAddress("C3")!).bold)
      session.undo.undo()
      XCTAssertNil(session.sheet.cells[CellAddress("C3")!])
      XCTAssertFalse(session.format(at: CellAddress("C3")!).bold)
      session.undo.redo()
      XCTAssertEqual(session.sheet.cells[CellAddress("C3")!], "=B2+$A2+B$1+$A$1")
      let saved = await session.flush()
      XCTAssertTrue(saved)
      let reopened = try await SpreadsheetSession.open(vault: vault, path: session.path)
      XCTAssertEqual(reopened.sheet.cells[CellAddress("C3")!], "=B2+$A2+B$1+$A$1")
      XCTAssertTrue(reopened.format(at: CellAddress("C3")!).bold)
    }
  }

  func testCutAndPasteShapeKeepsTheUnderlyingCellsAndDoesNotReuseIDs() async throws {
    try await withSheet { session, board, vault in
      session.paste("기존 값")
      session.insertShape(.ellipse)
      let original = try XCTUnwrap(session.selectedDrawing)
      XCTAssertTrue(session.copy(to: board, cut: true))
      XCTAssertTrue(session.sheet.drawings.isEmpty)
      XCTAssertEqual(session.sheet.cells[CellAddress("A1")!], "기존 값")
      XCTAssertTrue(session.paste(from: board))
      let pasted = try XCTUnwrap(session.selectedDrawing)
      XCTAssertNotEqual(original.id, pasted.id)
      XCTAssertEqual(original.content, pasted.content)
      XCTAssertEqual(original.fill, pasted.fill)
      let saved = await session.flush()
      XCTAssertTrue(saved)
      let reopened = try await SpreadsheetSession.open(vault: vault, path: session.path)
      XCTAssertEqual(reopened.formula, "기존 값")
      XCTAssertEqual(reopened.sheet.drawings, [pasted])
    }
  }

  func testCutKeepsReferencesAndExternalTextIsLiteral() async throws {
    try await withSheet { session, pasteboard, _ in
      XCTAssertTrue(session.go(to: "B2"))
      session.formula = "=A1"
      session.commitFormula()
      XCTAssertTrue(session.copy(to: pasteboard, cut: true))
      XCTAssertNil(session.sheet.cells[CellAddress("B2")!])
      XCTAssertTrue(session.go(to: "C3"))
      XCTAssertTrue(session.paste(from: pasteboard))
      XCTAssertEqual(session.formula, "=A1")
      pasteboard.clearContents()
      XCTAssertTrue(pasteboard.setString("=A1\t값\n2\t3", forType: .string))
      XCTAssertTrue(session.go(to: "D4"))
      XCTAssertTrue(session.paste(from: pasteboard))
      XCTAssertEqual(session.sheet.cells[CellAddress("D4")!], "=A1")
      XCTAssertEqual(session.sheet.cells[CellAddress("E4")!], "값")
      XCTAssertEqual(session.sheet.cells[CellAddress("E5")!], "3")
    }
  }

  func testCopyRangeAtSheetEdgeFailsAtomically() async throws {
    try await withSheet { session, pasteboard, _ in
      XCTAssertTrue(session.go(to: "A1:B1"))
      XCTAssertTrue(session.paste("first\tsecond"))
      XCTAssertTrue(session.go(to: "A1:B1"))
      XCTAssertTrue(session.copy(to: pasteboard))
      XCTAssertTrue(session.go(to: "XFD1"))
      XCTAssertFalse(session.paste(from: pasteboard))
      XCTAssertNil(session.sheet.cells[CellAddress("XFD1")!])
      XCTAssertEqual(session.sheet.cells[CellAddress("A1")!], "first")
      XCTAssertEqual(session.sheet.cells[CellAddress("B1")!], "second")
    }
  }

  func testBadPrivateClipboardFallsBackToPlainText() async throws {
    try await withSheet { session, pasteboard, _ in
      pasteboard.clearContents()
      XCTAssertTrue(pasteboard.setString("safe", forType: .string))
      XCTAssertTrue(pasteboard.setData(Data("{}".utf8), forType: SheetClipboard.type))
      XCTAssertTrue(session.paste(from: pasteboard))
      XCTAssertEqual(session.sheet.cells[CellAddress("A1")!], "safe")
    }
  }
}
