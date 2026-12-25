import FolioCore
import FolioSheets
import XCTest

@testable import FolioApp

@MainActor final class WorkbookCompatibilityTests: XCTestCase {
  // Each sample must hold the budget from SheetPreviewTests, saved again by another app.
  func testWorkbooksSavedByOtherAppsCanBeEdited() async throws {
    guard let samples = ProcessInfo.processInfo.environment["FOLIO_XLSX_SAMPLES"] else {
      throw XCTSkip("Set FOLIO_XLSX_SAMPLES to a folder of workbooks from other apps")
    }
    let folder = URL(fileURLWithPath: samples, isDirectory: true)
    let output = folder.appending(path: "folio", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let files = try FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: nil
    ).filter { $0.lastPathComponent.isWorkbookPath }
    XCTAssertFalse(files.isEmpty)
    for file in files {
      let name = file.lastPathComponent
      let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: root) }
      try FileManager.default.copyItem(at: file, to: root.appending(path: name))
      let session = try await SpreadsheetSession.open(vault: Vault(root: root), path: name)
      let total = try XCTUnwrap(
        session.sheet.cells.first { $0.value.uppercased().hasPrefix("=SUM(") }?.key, name)
      let transport = CellAddress(row: total.row - 2, column: total.column)
      session.select(transport)
      session.formula = "2000"
      session.commitFormula()
      XCTAssertEqual(session.values[total], .number(60000), name)
      let saved = await session.flush()
      XCTAssertTrue(saved, session.issue ?? name)
      print("COMPATIBILITY", name, "formatting:", session.supportsFormatting, session.sheetNames)
      try Data(contentsOf: root.appending(path: name)).write(to: output.appending(path: name))
    }
  }
}
