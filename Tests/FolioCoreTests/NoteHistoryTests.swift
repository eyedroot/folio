import Darwin
import Foundation
import XCTest

@testable import FolioCore

final class NoteHistoryTests: XCTestCase {
  private func workspace() throws -> (URL, NoteHistory, Vault) {
    let parent = FileManager.default.temporaryDirectory.appending(
      path: "FolioHistory-" + UUID().uuidString)
    let root = parent.appending(path: "Vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let history = NoteHistory(directory: parent.appending(path: "History"))
    return (parent, history, try Vault(root: root, history: history))
  }

  func testRetentionIsPerNoteAndLoweringLimitPreservesUnrelatedFiles() throws {
    let (parent, history, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    XCTAssertEqual(try history.limit(), 20)
    XCTAssertFalse(FileManager.default.fileExists(atPath: history.directory.path))
    var doc = try vault.create("note.md", text: "Version 0")
    for index in 1...22 {
      doc = try vault.save("note.md", text: "Version \(index)", expectedVersion: doc.version)
    }
    var entries = try history.entries(vault: vault, path: "note.md")
    XCTAssertEqual(entries.count, 20)
    XCTAssertEqual(try history.text(for: XCTUnwrap(entries.first)), "Version 21")
    XCTAssertEqual(try history.text(for: XCTUnwrap(entries.last)), "Version 2")
    let unrelated = history.directory.appending(path: "do-not-delete.txt")
    try Data("keep".utf8).write(to: unrelated)
    try history.setLimit(3)
    XCTAssertEqual(try history.limit(), 3)
    entries = try history.entries(vault: vault, path: "note.md")
    XCTAssertEqual(
      try entries.map { try history.text(for: $0) }, ["Version 21", "Version 20", "Version 19"])
    XCTAssertEqual(try String(contentsOf: unrelated, encoding: .utf8), "keep")
    try history.setLimit(40)
    XCTAssertEqual(try history.limit(), 40)
    for index in 23...45 {
      doc = try vault.save("note.md", text: "Version \(index)", expectedVersion: doc.version)
    }
    XCTAssertEqual(try history.entries(vault: vault, path: "note.md").count, 26)
  }

  func testTypingSharesARevisionButDiscreteChangesAndLargeDeletionsDoNot() throws {
    let (parent, history, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let paragraph = String(repeating: "문장 하나. ", count: 40)
    var doc = try vault.create("note.md", text: paragraph)
    func save(_ text: String, continuing: Bool = true) throws -> [String] {
      doc = try vault.save(
        "note.md", text: text, expectedVersion: doc.version, continuing: continuing)
      return try history.entries(vault: vault, path: "note.md").map { try history.text(for: $0) }
    }
    XCTAssertEqual(try history.interval(), 5)
    XCTAssertEqual(try save(paragraph + "가"), [paragraph], "the text from before typing is kept")
    for text in ["가나", "가나다", "가나"] {
      XCTAssertEqual(try save(paragraph + text), [paragraph])
    }
    XCTAssertEqual(try save("비움"), [paragraph + "가나", paragraph])
    XCTAssertEqual(try save("비움!"), [paragraph + "가나", paragraph])
    XCTAssertEqual(try save("에이전트", continuing: false).first, "비움!")
    try history.setInterval(0)
    XCTAssertEqual(try save("에이전트 1").count, 4)
    XCTAssertEqual(try save("에이전트 12").count, 5)
    XCTAssertThrowsError(try history.setInterval(7))

    // A revision older than the interval no longer covers the text being replaced.
    try history.setInterval(1)
    XCTAssertEqual(try save("에이전트 123").count, 5)
    let folder = try XCTUnwrap(history.entries(vault: vault, path: "note.md").first).id
      .split(separator: "/").dropLast().joined(separator: "/")
    let notes = history.directory.appending(path: folder)
    for name in try FileManager.default.contentsOfDirectory(atPath: notes.path) {
      let micros = try XCTUnwrap(UInt64(name.prefix(20))) - 61_000_000
      try FileManager.default.moveItem(
        at: notes.appending(path: name),
        to: notes.appending(path: String(format: "%020llu", micros) + name.dropFirst(20)))
    }
    XCTAssertEqual(try save("에이전트 1234").count, 6)
  }

  func testOriginalBytesConflictAndUnchangedWrites() throws {
    let (parent, history, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let file = vault.root.appending(path: "note.md")
    let original = Data([0xef, 0xbb, 0xbf]) + Data("첫 줄\r\n두 줄\r\n".utf8)
    try original.write(to: file)
    let first = try vault.read("note.md")
    _ = try vault.save("note.md", text: first.text, expectedVersion: first.version)
    XCTAssertTrue(try history.entries(vault: vault, path: "note.md").isEmpty)
    let updated = try vault.save("note.md", text: "수정\r\n", expectedVersion: first.version)
    let firstEntry = try XCTUnwrap(history.entries(vault: vault, path: "note.md").first)
    XCTAssertEqual(try history.text(for: firstEntry), first.text)
    XCTAssertEqual(firstEntry.size, original.count)
    let backedUp = history.directory.appending(path: firstEntry.id)
    XCTAssertEqual(try Data(contentsOf: backedUp), original)
    XCTAssertThrowsError(try vault.save("note.md", text: "오래된 변경", expectedVersion: first.version))
    XCTAssertEqual(try history.entries(vault: vault, path: "note.md").count, 1)
    XCTAssertEqual(chmod(file.path, 0o444), 0)
    defer { _ = chmod(file.path, 0o600) }
    XCTAssertThrowsError(try vault.save("note.md", text: "저장 실패", expectedVersion: updated.version))
    XCTAssertEqual(try history.entries(vault: vault, path: "note.md").count, 1)
    XCTAssertEqual(try vault.read("note.md").text, "수정\r\n")
  }

  func testSameNamesInDifferentFoldersAndVaultsStaySeparate() throws {
    let (parent, history, first) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let secondRoot = parent.appending(path: "Other")
    try FileManager.default.createDirectory(at: secondRoot, withIntermediateDirectories: true)
    let second = try Vault(root: secondRoot, history: history)
    try first.createFolder("a")
    try first.createFolder("b")
    for (vault, path) in [(first, "a/note.md"), (first, "b/note.md"), (second, "note.md")] {
      let before = try vault.create(path, text: "old \(vault.root.lastPathComponent)/\(path)")
      _ = try vault.save(path, text: "new", expectedVersion: before.version)
      let entry = try XCTUnwrap(history.entries(vault: vault, path: path).first)
      XCTAssertEqual(try history.text(for: entry), before.text)
    }
    XCTAssertNotEqual(
      try history.entries(vault: first, path: "a/note.md").first?.id,
      try history.entries(vault: first, path: "b/note.md").first?.id)
    XCTAssertThrowsError(try history.entries(vault: first, path: "../note.md"))
  }

  func testSymlinkedVaultDirectoryIsNeverFollowed() throws {
    let (parent, history, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let external = parent.appending(path: "Unrelated")
    try FileManager.default.createDirectory(at: external, withIntermediateDirectories: true)
    let marker = external.appending(path: String(repeating: "a", count: 64))
    try FileManager.default.createDirectory(at: marker, withIntermediateDirectories: true)
    let protected = marker.appending(
      path: "00000000000000000001-00000000-0000-0000-0000-000000000000.mdhistory")
    try Data("untouched".utf8).write(to: protected)
    try FileManager.default.createDirectory(
      at: history.directory, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(
      at: history.directory.appending(path: vault.identifier), withDestinationURL: external)
    let original = try vault.create("note.md", text: "Original")
    XCTAssertThrowsError(
      try vault.save("note.md", text: "Changed", expectedVersion: original.version))
    XCTAssertTrue(try history.entries(vault: vault, path: "note.md").isEmpty)
    try history.setLimit(1)
    XCTAssertEqual(try Data(contentsOf: protected), Data("untouched".utf8))
    XCTAssertEqual(try vault.read("note.md").text, "Original")
  }

  func testSymlinkedRevisionAndUnrelatedNamedFileAreNeverPruned() throws {
    let (parent, history, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let original = try vault.create("note.md", text: "one")
    let updated = try vault.save("note.md", text: "two", expectedVersion: original.version)
    let entry = try XCTUnwrap(history.entries(vault: vault, path: "note.md").first)
    let directory = history.directory.appending(path: entry.id).deletingLastPathComponent()
    let protected = parent.appending(path: "outside.txt")
    try Data("untouched".utf8).write(to: protected)
    let symlink = directory.appending(
      path: "00000000000000000001-00000000-0000-0000-0000-000000000000.mdhistory")
    try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: protected)
    let unknown = directory.appending(path: "unrelated.md")
    try Data("keep".utf8).write(to: unknown)
    try history.setLimit(1)
    _ = try vault.save("note.md", text: "three", expectedVersion: updated.version)
    XCTAssertEqual(try history.entries(vault: vault, path: "note.md").count, 1)
    XCTAssertEqual(try Data(contentsOf: protected), Data("untouched".utf8))
    XCTAssertEqual(try Data(contentsOf: unknown), Data("keep".utf8))
    XCTAssertTrue(FileManager.default.fileExists(atPath: symlink.path))
  }

  func testHistoryPathThroughSymlinkIntoVaultCannotWriteOrCreateDirectories() throws {
    let (parent, _, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let alias = parent.appending(path: "VaultAlias")
    try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: vault.root)
    let store = NoteHistory(directory: alias.appending(path: "nested/History"))
    let guarded = try Vault(root: vault.root, history: store)
    let note = try guarded.create("note.md", text: "Original")
    XCTAssertThrowsError(
      try guarded.save("note.md", text: "Changed", expectedVersion: note.version))
    XCTAssertEqual(try guarded.read("note.md").text, "Original")
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: vault.root.appending(path: "nested").path))
  }

  func testInvalidHistoryLocationDoesNotChangeTheOriginal() throws {
    let (parent, _, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let badStore = NoteHistory(directory: vault.root.appending(path: "History"))
    let protected = try Vault(root: vault.root, history: badStore)
    let initial = try protected.create("note.md", text: "Original")
    XCTAssertThrowsError(
      try protected.save("note.md", text: "Changed", expectedVersion: initial.version))
    XCTAssertEqual(try protected.read("note.md").text, "Original")
    XCTAssertFalse(FileManager.default.fileExists(atPath: badStore.directory.path))
    XCTAssertThrowsError(try badStore.setLimit(0))
    XCTAssertThrowsError(try badStore.setLimit(1000))
  }
}
