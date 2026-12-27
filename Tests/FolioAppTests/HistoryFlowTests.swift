import AppKit
import FolioCore
import FolioStrings
import XCTest

@testable import FolioApp

@MainActor final class HistoryFlowTests: XCTestCase {
  private func withWorkspace(_ exercise: (Workspace, NoteSession, Vault) async throws -> Void)
    async throws
  {
    let domain = "FolioHistory." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "노트")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    _ = try vault.create("다른 문서.md", text: "# 다른 문서")
    _ = try vault.create("기록.md", text: "# 처음\r\n\r\n![[사진.png]]\r\n")
    await model.connect(root, preferred: "기록.md")
    for _ in 0..<100 {
      if model.current == "기록.md" && !model.switching && !model.indexing { break }
      try await Task.sleep(for: .milliseconds(30))
    }
    let session = try XCTUnwrap(model.session)
    XCTAssertEqual(session.path, "기록.md")
    try await exercise(model, session, vault)
  }

  func testOpeningHistorySavesEditsAndRestorationIsReversible() async throws {
    try await withWorkspace { model, session, vault in
      let path = try XCTUnwrap(session.path)
      let original = try vault.read(path)
      let second = "# 변경\r\n\r\n> [!note] 기록\r\n"
      session.edit(second)
      await model.showHistory()
      let capturedID = try XCTUnwrap(model.historyRequest?.id)
      let versions = try model.history.entries(vault: vault, path: path)
      XCTAssertEqual(versions.count, 1)
      XCTAssertEqual(try model.history.text(for: XCTUnwrap(versions.first)), original.text)
      XCTAssertEqual(try vault.read(path).text, second)
      try await model.restoreRevision(try XCTUnwrap(versions.first), documentID: capturedID)
      XCTAssertEqual(try vault.read(path).version, original.version)
      XCTAssertEqual(model.successToast.message, L("Revision restored"))
      XCTAssertEqual(session.text, original.text)
      XCTAssertEqual(model.mode, .reading)
      XCTAssertFalse(session.dirty)
      let newest = try XCTUnwrap(model.history.entries(vault: vault, path: path).first)
      XCTAssertEqual(try model.history.text(for: newest), second)
      XCTAssertEqual(
        try FileManager.default.contentsOfDirectory(atPath: vault.root.path).sorted(),
        ["기록.md", "다른 문서.md"])
      await model.showHistory()
      try await model.restoreRevision(newest, documentID: session.documentID)
      XCTAssertEqual(try vault.read(path).text, second)
      XCTAssertEqual(try model.history.entries(vault: vault, path: path).count, 3)
    }
  }

  func testStaleHistoryCannotReplaceANewerExternalEditOrAnotherNote() async throws {
    try await withWorkspace { model, session, vault in
      let path = try XCTUnwrap(session.path)
      session.edit("# 변경")
      await model.showHistory()
      let selected = try XCTUnwrap(model.history.entries(vault: vault, path: path).first)
      let id = session.documentID
      let changed = try vault.read(path)
      _ = try vault.save(path, text: "# 외부 편집", expectedVersion: changed.version)
      do {
        try await model.restoreRevision(selected, documentID: id)
        XCTFail("An external edit must be preserved")
      } catch VaultError.conflict {}
      XCTAssertEqual(try vault.read(path).text, "# 외부 편집")
      model.historyRequest = nil
      await model.select("다른 문서.md")
      await model.showHistory()
      do {
        try await model.restoreRevision(selected, documentID: id)
        XCTFail("Another note is now active")
      } catch VaultError.conflict {}
      do {
        try await model.restoreRevision(selected, documentID: session.documentID)
        XCTFail("A revision must belong to the active path")
      } catch VaultError.notFound {}
      XCTAssertEqual(try vault.read("다른 문서.md").text, "# 다른 문서")
    }
  }
}
