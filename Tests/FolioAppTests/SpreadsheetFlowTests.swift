import AppKit
import FolioCore
import FolioSheets
import XCTest

@testable import FolioApp

@MainActor final class SpreadsheetFlowTests: XCTestCase {
  private func wait(_ check: () -> Bool) async throws {
    for _ in 0..<200 {
      if check() { return }
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertTrue(check())
  }

  func testNewSpreadsheetInSelectedFolderDoesNotConvertMarkdownAndRestoresHistory() async throws {
    let domain = "FolioSheet." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "보관함")
    let prefs = Preferences(defaults: defaults)
    let model = Workspace(preferences: prefs, support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    try FileManager.default.createDirectory(
      at: root.appending(path: "회계"), withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let markdown = "# 12월\n\n[예산](budget.xlsx)"
    let note = try vault.create("회계/12월.md", text: markdown)
    await model.connect(root)
    try await wait { !model.indexing && !model.switching && model.current == note.path }
    await model.selectScope(.folder("회계"))
    await model.createWorkbook(named: "budget.xlsx")
    let xlsx = "회계/budget.xlsx"
    XCTAssertEqual(model.current, xlsx)
    XCTAssertFalse(model.session?.isOpen ?? true)
    let session = try XCTUnwrap(model.spreadsheet)
    session.paste("이름\t금액\n커피\t4300\n교통\t1500\n합계\t=SUM(B2:B3)")
    await model.select(note.path)
    XCTAssertNil(model.spreadsheet)
    XCTAssertTrue(model.reading)
    XCTAssertEqual(try vault.read(note.path).text, markdown)
    try await wait { model.rows.all[xlsx] != nil && !model.indexing }
    model.follow("budget.xlsx")
    try await wait { model.current == xlsx && !model.switching }
    let reopened = try XCTUnwrap(model.spreadsheet)
    let b4 = try XCTUnwrap(CellAddress("B4"))
    XCTAssertEqual(reopened.values[b4], .number(5800))
    reopened.select(try XCTUnwrap(CellAddress("B2")))
    reopened.formula = "5300"
    await model.showHistory()
    let request = try XCTUnwrap(model.historyRequest)
    let last = try XCTUnwrap(model.history.entries(vault: vault, path: xlsx).first)
    XCTAssertEqual(reopened.values[b4], .number(6800))
    try await model.restoreRevision(last, documentID: request.id)
    XCTAssertEqual(reopened.values[b4], .number(5800))
    model.historyRequest = nil
    let revisions = try model.history.entries(vault: vault, path: xlsx)
    XCTAssertEqual(revisions.count, 3)
    await model.disconnect()
    await model.connect(root)
    try await wait { model.current == xlsx && !model.indexing && !model.switching }
    XCTAssertEqual(model.spreadsheet?.values[b4], .number(5800))
    await model.createWorkbook(named: "budget")
    XCTAssertNotNil(model.notice)
    model.notice = nil
    XCTAssertEqual(model.current, xlsx)
    await model.createWorkbook(named: "../outside")
    XCTAssertNotNil(model.notice)
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: root.appending(path: "outside.xlsx").path))
    await model.newNote()
    XCTAssertNil(model.spreadsheet)
    XCTAssertEqual(model.mode, .visual)
    XCTAssertEqual(model.session?.folder, "회계")
    XCTAssertEqual(
      try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "회계").path).sorted(),
      ["회계/12월.md", "회계/budget.xlsx"].map { ($0 as NSString).lastPathComponent }.sorted())
  }

  func testFolderCreationActionTargetsTheChosenVaultAndFolder() async throws {
    let domain = "FolioSheetCreate." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let firstRoot = base.appending(path: "첫째")
    let secondRoot = base.appending(path: "둘째")
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    try FileManager.default.createDirectory(
      at: firstRoot.appending(path: "회계"), withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: secondRoot, withIntermediateDirectories: true)
    await model.connect(firstRoot)
    let first = try XCTUnwrap(model.activeVault)
    await model.connect(secondRoot)
    try await wait { !model.indexing && !model.switching }

    await model.createHere(.workbook, in: first, path: "회계")
    XCTAssertTrue(model.activeVault === first)
    XCTAssertEqual(model.filter, .folder("회계"))
    XCTAssertTrue(model.showWorkbookName)
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: firstRoot.appending(path: "회계/예산.xlsx").path))
    await model.createWorkbook(named: "예산")
    XCTAssertEqual(model.current, "회계/예산.xlsx")
    XCTAssertTrue(
      FileManager.default.fileExists(atPath: firstRoot.appending(path: "회계/예산.xlsx").path))
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: secondRoot.appending(path: "예산.xlsx").path))
  }
}
