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

  func testIncompleteFormulasNeverReplaceAnExistingCellOrProduceAnUnreadableWorkbook() async throws
  {
    try await withSheet { session, vault, _ in
      session.formula = "100"
      let saved = await session.flush()
      XCTAssertTrue(saved)
      let original = try vault.readWorkbook(session.path)
      for draft in ["=", "=( ", "=SUM(A1:", "=1+", "=\"미완성"] {
        session.formula = draft
        session.select(CellAddress("B2")!)
        XCTAssertEqual(session.selectionLabel, "A1")
        XCTAssertEqual(session.formula, draft)
        XCTAssertNotNil(session.notice)
        let flushed = await session.flush()
        XCTAssertFalse(flushed)
        XCTAssertEqual(try vault.readWorkbook(session.path).bytes, original.bytes)
        session.cancelFormula()
        session.notice = nil
      }
      XCTAssertFalse(session.paste("new\t="))
      XCTAssertEqual(session.formula, "100")
      XCTAssertEqual(session.sheet.cells.count, 1)
      session.formula = "=\"(A1+\""
      let finished = await session.flush()
      XCTAssertTrue(finished)
      let reopened = try await SpreadsheetSession.open(vault: vault, path: session.path)
      XCTAssertEqual(reopened.values[CellAddress("A1")!], .text("(A1+"))
    }
  }

  func testSheetAdditionCanBeUndoneWithoutUndoingThePreviousEdit() async throws {
    try await withSheet { session, vault, _ in
      session.formula = "기존 값"
      session.addSheet()
      session.undo.undo()
      XCTAssertEqual(session.sheetNames, ["Sheet1"])
      XCTAssertEqual(session.formula, "기존 값")
      session.undo.redo()
      XCTAssertEqual(session.sheetNames, ["Sheet1", "Sheet2"])
      session.formula = "두 번째 값"
      let ok = await session.flush()
      XCTAssertTrue(ok)
      let reopened = try await SpreadsheetSession.open(vault: vault, path: session.path)
      XCTAssertEqual(reopened.formula, "기존 값")
      reopened.useSheet(1)
      XCTAssertEqual(reopened.formula, "두 번째 값")
    }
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

  func testEditingOnlyTheSpellingOfAHangulSyllableSavesAndUndoes() async throws {
    try await withSheet { session, vault, _ in
      session.formula = "한글"
      let first = await session.flush()
      XCTAssertTrue(first)
      let reopened = try await SpreadsheetSession.open(vault: vault, path: session.path)
      let decomposed = "한글".decomposedStringWithCanonicalMapping
      reopened.formula = decomposed
      XCTAssertTrue(reopened.pendingInput)
      let second = await reopened.flush()
      XCTAssertTrue(second)
      let saved = try await SpreadsheetSession.open(vault: vault, path: session.path)
      XCTAssertTrue(saved.formula.utf8.elementsEqual(decomposed.utf8))
      reopened.undo.undo()
      XCTAssertTrue(reopened.formula.utf8.elementsEqual("한글".utf8))
    }
  }

  func testNumericFillExtendsEachArithmeticSeriesWithoutChangingFormulaOrLabelPatterns()
    async throws
  {
    try await withSheet { session, _, _ in
      XCTAssertTrue(session.paste("1\t=A1*2\t사과\t1.5\n3\t=A2*2\t배\t1"))
      XCTAssertTrue(session.go(to: "A1:D2"))
      session.fill(to: CellAddress("A5")!)
      XCTAssertEqual(session.values[CellAddress("A5")!], .number(9))
      XCTAssertEqual(session.sheet.cells[CellAddress("B5")!], "=A5*2")
      XCTAssertEqual(session.values[CellAddress("B5")!], .number(18))
      XCTAssertEqual(session.sheet.cells[CellAddress("C5")!], "사과")
      XCTAssertEqual(session.values[CellAddress("D5")!], .number(-0.5))
      session.undo.undo()
      XCTAssertNil(session.sheet.cells[CellAddress("D5")!])
      XCTAssertTrue(session.go(to: "D6"))
      XCTAssertTrue(session.paste("5\t8\t11"))
      XCTAssertTrue(session.go(to: "F6:D6"))
      session.fill(to: CellAddress("B6")!)
      XCTAssertEqual(session.values[CellAddress("B6")!], .number(-1))
      XCTAssertEqual(session.values[CellAddress("C6")!], .number(2))
    }
  }
}
