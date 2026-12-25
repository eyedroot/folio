import AppKit
import FolioCore
import FolioSheets
import XCTest

@testable import FolioApp

@MainActor final class SpreadsheetSessionTests: XCTestCase {
  private func withSheet(_ run: (SpreadsheetSession, Vault, NoteHistory) async throws -> Void)
    async throws
  {
    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let root = base.appending(path: "vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let history = NoteHistory(directory: base.appending(path: "history"))
    let vault = try Vault(root: root, history: history)
    let sheet = try await SpreadsheetSession.create(vault: vault, path: "예산.xlsx")
    try await run(sheet, vault, history)
  }

  func testPasteFormattingFormulaBarUndoAndReopen() async throws {
    try await withSheet { session, vault, history in
      session.paste(
        "항목\t예산\t사용액\t잔액\r\n식비\t10000\t8000\t=B2-C2\r\n교통\t20000\t3000\t=B3-C3\r\n합계\t=SUM(B2:B3)\t=SUM(C2:C3)\t=B4-C4\r\n"
      )
      let total = try XCTUnwrap(CellAddress("D4"))
      XCTAssertEqual(session.values[total], .number(19000))
      XCTAssertEqual(session.sheet.cells.count, 16)
      session.select(total)
      XCTAssertEqual(session.formula, "=B4-C4")
      session.setFormat {
        $0.number = .currency
        $0.bold = true
      }
      XCTAssertTrue(session.format(at: total).bold)
      session.select(try XCTUnwrap(CellAddress("C2")))
      session.formula = "7000"
      session.commitFormula()
      XCTAssertEqual(session.values[total], .number(20000))
      session.undo.undo()
      XCTAssertEqual(session.values[total], .number(19000))
      session.undo.redo()
      XCTAssertEqual(session.values[total], .number(20000))
      session.resizeColumn(0, width: 23)
      let saved = await session.flush()
      XCTAssertTrue(saved, session.issue ?? "")
      let restored = try await SpreadsheetSession.open(vault: vault, path: session.path)
      XCTAssertEqual(restored.values[total], .number(20000))
      XCTAssertEqual(restored.sheet.cells[total], "=B4-C4")
      XCTAssertEqual(restored.sheet.columnWidths[0], 23)
      XCTAssertTrue(restored.format(at: total).bold)
      XCTAssertEqual(restored.format(at: total).number, .currency)
      XCTAssertEqual(try history.entries(vault: vault, path: session.path).count, 1)
      restored.select(try XCTUnwrap(CellAddress("A2")))
      restored.select(try XCTUnwrap(CellAddress("B3")), extending: true)
      XCTAssertEqual(restored.copySelection(), "식비\t10000\n교통\t20000")
      restored.clearSelection()
      XCTAssertNil(restored.sheet.cells[CellAddress("A2")!])
      restored.undo.undo()
      XCTAssertEqual(restored.sheet.cells[CellAddress("A2")!], "식비")
      let done = await restored.flush()
      XCTAssertTrue(done)
    }
  }

  func testExternalChangeNeverOverwritesAndCanBeSavedToAnotherFile() async throws {
    try await withSheet { session, vault, _ in
      let competing = try await SpreadsheetSession.open(vault: vault, path: session.path)
      competing.formula = "외부 변경"
      let success = await competing.flush()
      XCTAssertTrue(success)
      session.formula = "내 버전"
      let conflict = await session.flush()
      XCTAssertFalse(conflict)
      XCTAssertTrue(session.dirty)
      XCTAssertNotNil(session.issue)
      let copy = try await session.saveAsCopy()
      XCTAssertNotEqual(copy.path, session.path)
      XCTAssertEqual(copy.formula, "내 버전")
      let original = try await SpreadsheetSession.open(vault: vault, path: session.path)
      XCTAssertEqual(original.formula, "외부 변경")
    }
  }

  func testTabAdditionAndSelectionAreIndependentOfMarkdown() async throws {
    try await withSheet { session, vault, _ in
      session.formula = "첫 시트"
      session.addSheet()
      session.formula = "두 번째 시트"
      session.useSheet(0)
      XCTAssertEqual(session.formula, "첫 시트")
      let ok = await session.flush()
      XCTAssertTrue(ok, session.issue ?? "")
      let opened = try await SpreadsheetSession.open(vault: vault, path: session.path)
      XCTAssertEqual(opened.sheetNames.count, 2)
      opened.useSheet(1)
      XCTAssertEqual(opened.formula, "두 번째 시트")
    }
  }
}
