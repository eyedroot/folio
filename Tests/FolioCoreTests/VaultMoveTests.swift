import Foundation
import XCTest

@testable import FolioCore

final class VaultMoveTests: XCTestCase {
  private func workspace() throws -> (URL, NoteHistory, Vault) {
    let parent = FileManager.default.temporaryDirectory.appending(
      path: "FolioMove-" + UUID().uuidString)
    let root = parent.appending(path: "Vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let history = NoteHistory(directory: parent.appending(path: "History"))
    return (parent, history, try Vault(root: root, history: history))
  }

  func testFolderMoveAndUndoPreserveNestedHistory() throws {
    let (parent, history, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    try vault.createFolder("한글")
    try vault.createFolder("한글/중첩")
    let original = try vault.create("한글/중첩/노트.md", text: "before")
    _ = try vault.save("한글/중첩/노트.md", text: "after", expectedVersion: original.version)
    let moved = try vault.move("한글", to: "다른 이름")
    XCTAssertEqual(try vault.read("다른 이름/중첩/노트.md").text, "after")
    let revisions = try history.entries(vault: vault, path: "다른 이름/중첩/노트.md")
    XCTAssertEqual(try history.text(for: XCTUnwrap(revisions.first)), "before")
    _ = try vault.move(moved.destination, to: moved.source, expecting: moved)
    XCTAssertEqual(try vault.read("한글/중첩/노트.md").text, "after")
    XCTAssertEqual(try history.entries(vault: vault, path: "한글/중첩/노트.md").count, 1)
  }

  func testCollisionLockAndReplacementAreRejected() throws {
    let (parent, _, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    _ = try vault.create("one.md", text: "one")
    _ = try vault.create("two.md", text: "two")
    XCTAssertThrowsError(try vault.move("one.md", to: "two.md"))
    XCTAssertThrowsError(try vault.move("one.md", to: "one.txt"))
    do {
      let lock = try vault.acquireEditLock("one.md")
      XCTAssertThrowsError(try vault.move("one.md", to: "new.md"))
      withExtendedLifetime(lock) {}
    }
    let moved = try vault.move("one.md", to: "new.md")
    try FileManager.default.removeItem(at: vault.root.appending(path: "new.md"))
    _ = try vault.create("new.md", text: "replacement")
    XCTAssertThrowsError(try vault.move(moved.destination, to: moved.source, expecting: moved))
    XCTAssertEqual(try vault.read("new.md").text, "replacement")
  }

  func testHistoryAtDestinationIsNotMixed() throws {
    let (parent, history, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let old = try vault.create("old.md", text: "old")
    _ = try vault.save("old.md", text: "new", expectedVersion: old.version)
    try FileManager.default.removeItem(at: vault.root.appending(path: "old.md"))
    _ = try vault.create("other.md", text: "other")
    XCTAssertThrowsError(try vault.move("other.md", to: "old.md"))
    XCTAssertEqual(try vault.read("other.md").text, "other")
    XCTAssertEqual(try history.entries(vault: vault, path: "old.md").count, 1)
  }
  func testDescendantAndSymlinkAreRejected() throws {
    let (parent, _, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    try vault.createFolder("folder")
    try vault.createFolder("folder/child")
    XCTAssertThrowsError(try vault.move("folder", to: "folder/child/nested"))
    try FileManager.default.createSymbolicLink(
      at: vault.root.appending(path: "folder/link"), withDestinationURL: parent)
    XCTAssertThrowsError(try vault.move("folder", to: "moved"))
    XCTAssertTrue(FileManager.default.fileExists(atPath: vault.root.appending(path: "folder").path))
  }

  func testWorkbookHistoryFollowsRename() throws {
    let (parent, history, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let original = try vault.createWorkbook("book.xlsx", bytes: Data("first".utf8))
    _ = try vault.saveWorkbook(
      "book.xlsx", bytes: Data("second".utf8), expectedVersion: original.version)
    _ = try vault.move("book.xlsx", to: "renamed.xlsx")
    let entries = try history.entries(vault: vault, path: "renamed.xlsx")
    XCTAssertEqual(try history.bytes(for: XCTUnwrap(entries.first)), Data("first".utf8))
  }

  func testWorkbookMoveFollowsOnlyThisVaultsAtomicSaves() throws {
    let (parent, _, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let original = try vault.createWorkbook("book.xlsx", bytes: Data("first".utf8))
    let move = try vault.move("book.xlsx", to: "moved.xlsx")
    let saved = try vault.saveWorkbook(
      "moved.xlsx", bytes: Data("edited".utf8), expectedVersion: original.version)
    _ = try vault.move("moved.xlsx", to: "book.xlsx", expecting: move)
    XCTAssertEqual(try vault.readWorkbook("book.xlsx").bytes, saved.bytes)

    let again = try vault.move("book.xlsx", to: "moved.xlsx")
    let other = try Vault(root: vault.root)
    let external = try other.saveWorkbook(
      "moved.xlsx", bytes: Data("another editor".utf8), expectedVersion: saved.version)
    XCTAssertThrowsError(try vault.move("moved.xlsx", to: "book.xlsx", expecting: again))
    XCTAssertEqual(try vault.readWorkbook("moved.xlsx").bytes, external.bytes)
    XCTAssertThrowsError(try vault.readWorkbook("book.xlsx"))
  }

  func testCaseOnlyRenameAndUndo() throws {
    let (parent, _, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    _ = try vault.create("Note.md", text: "text")
    let moved = try vault.move("Note.md", to: "note.md")
    XCTAssertEqual(try vault.read("note.md").text, "text")
    XCTAssertTrue(
      try FileManager.default.contentsOfDirectory(atPath: vault.root.path).contains("note.md"))
    _ = try vault.move(moved.destination, to: moved.source, expecting: moved)
    XCTAssertTrue(
      try FileManager.default.contentsOfDirectory(atPath: vault.root.path).contains("Note.md"))
  }

  func testMovingParentRespectsNestedEditorLocksAndAllowsIndependentEdits() throws {
    let (parent, _, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    try vault.createFolder("팀")
    try vault.createFolder("팀/회의")
    let child = try Vault(root: vault.root.appending(path: "팀/회의"))
    _ = try child.create("a.md", text: "a")
    _ = try child.create("b.md", text: "b")
    let first = try child.acquireEditLock("a.md")
    let second = try vault.acquireEditLock("팀/회의/b.md")
    try withExtendedLifetime((first, second)) {
      XCTAssertThrowsError(try vault.move("팀", to: "외부")) {
        XCTAssertEqual(($0 as? VaultError)?.code, "locked")
      }
      XCTAssertEqual(try child.read("a.md").text, "a")
    }
  }

  func testMovingHundredsOfNotesKeepsEveryPath() throws {
    let (parent, _, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    try vault.createFolder("원본")
    for number in 0..<160 {
      _ = try vault.create("원본/기록 \(number).md", text: "# \(number)")
    }
    _ = try vault.move("원본", to: "저장")
    let paths = try vault.scan().files.map(\.path)
    XCTAssertEqual(paths.count, 160)
    XCTAssertTrue(paths.allSatisfy { $0.hasPrefix("저장/") })
  }
}
