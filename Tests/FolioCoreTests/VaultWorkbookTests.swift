import XCTest

@testable import FolioCore

final class VaultWorkbookTests: XCTestCase {
  private func withVault(_ test: (Vault, NoteHistory, URL) throws -> Void) throws {
    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let root = base.appending(path: "내 보관함")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let history = NoteHistory(directory: base.appending(path: "History"))
    let vault = try Vault(root: root, history: history)
    try test(vault, history, base)
  }

  func testWorkbookRevisionsAreBinaryAndNeverVisibleToTheMarkdownIndex() throws {
    try withVault { vault, history, base in
      let first = Data([0x50, 0x4b, 0x03, 0x04, 0, 0xff, 6])
      let second = first + Data([7])
      let third = second + Data([8])
      let path = "예산.XLSX"
      let original = try vault.createWorkbook(path, bytes: first)
      XCTAssertEqual(try vault.readWorkbook(path).bytes, first)
      XCTAssertThrowsError(try vault.createWorkbook(path, bytes: second))
      XCTAssertThrowsError(try vault.read(path))
      XCTAssertThrowsError(try vault.createWorkbook("예산.md", bytes: first))
      XCTAssertThrowsError(try vault.createWorkbook("../예산.xlsx", bytes: first))
      XCTAssertThrowsError(try vault.createWorkbook("~$예산.xlsx", bytes: first))
      XCTAssertFalse(FileManager.default.fileExists(atPath: base.appending(path: "예산.xlsx").path))
      let saved = try vault.saveWorkbook(path, bytes: second, expectedVersion: original.version)
      XCTAssertThrowsError(
        try vault.saveWorkbook(path, bytes: third, expectedVersion: original.version))
      let same = try vault.saveWorkbook(path, bytes: second, expectedVersion: saved.version)
      XCTAssertEqual(saved.version, same.version)
      let records = try history.entries(vault: vault, path: path)
      XCTAssertEqual(records.count, 1)
      XCTAssertEqual(try history.bytes(for: XCTUnwrap(records.first)), first)
      try history.setLimit(1)
      _ = try vault.saveWorkbook(path, bytes: third, expectedVersion: saved.version)
      let last = try history.entries(vault: vault, path: path)
      XCTAssertEqual(last.count, 1)
      XCTAssertEqual(try history.bytes(for: XCTUnwrap(last.first)), second)
      XCTAssertTrue(try vault.scan().files.isEmpty)
      XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: vault.root.path), [path])
      let index = try NoteIndex(vault: vault, directory: base.appending(path: "Index"))
      try index.refresh(collectAttachments: true)
      XCTAssertTrue(try index.notes().isEmpty)
      XCTAssertEqual(index.otherFiles.map(\.path), [path])
      XCTAssertEqual(index.otherFiles.first?.fileSize, third.count)
    }
  }

  func testUniqueObsidianAttachmentNamesAndIgnoredOfficeLockFiles() throws {
    try withVault { vault, _, base in
      try vault.createFolder("그림")
      try vault.createFolder("복사본")
      _ = try vault.create("budget.md", text: "# 메모")
      for file in ["그림/고양이.png", "그림/A.png", "복사본/a.png", "budget.xlsx", "~$budget.xlsx"] {
        _ = try vault.addAttachment(file, data: Data([0x42]))
      }
      let index = try NoteIndex(vault: vault, directory: base.appending(path: "Index"))
      try index.refresh(collectAttachments: true)
      XCTAssertEqual(index.attachments.uniquePath(named: "고양이.PNG"), "그림/고양이.png")
      XCTAssertNil(index.attachments.uniquePath(named: "a.png"))
      XCTAssertNil(index.attachments.uniquePath(named: "../고양이.png"))
      XCTAssertNil(index.attachments.uniquePath(named: "~$budget.xlsx"))
      XCTAssertEqual(index.otherFiles.map(\.path), ["budget.xlsx"])
      XCTAssertEqual(try index.notes().map(\.path), ["budget.md"])
      let mixed = try index.notes() + index.otherFiles
      XCTAssertEqual(NoteResolver(mixed).resolve("budget", from: "test.md"), ["budget.md"])
    }
  }
}
