import Foundation
import XCTest

@testable import FolioCore

final class VaultTrashTests: XCTestCase {
  private func workspace() throws -> (URL, NoteHistory, Vault) {
    let parent = FileManager.default.temporaryDirectory.appending(
      path: "FolioTrashTests-" + UUID().uuidString)
    let root = parent.appending(path: "Vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let history = NoteHistory(directory: parent.appending(path: "History"))
    return (parent, history, try Vault(root: root, history: history))
  }

  private func transfer(_ vault: Vault, _ path: String, to destination: URL) throws
    -> VaultTrashReceipt
  {
    try vault.trash(vault.prepareFileChange(path)) { source in
      try FileManager.default.moveItem(at: source, to: destination)
      return destination
    }
  }

  func testTrashAndRestorePreserveHistoryAndRejectCollision() throws {
    let (parent, history, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let original = try vault.create("note.md", text: "before")
    _ = try vault.save("note.md", text: "after", expectedVersion: original.version)
    let receipt = try transfer(vault, "note.md", to: parent.appending(path: "trashed.md"))
    XCTAssertEqual(try history.entries(vault: vault, path: "note.md").count, 0)
    let replacement = try vault.create("note.md", text: "new")
    _ = try vault.save("note.md", text: "newer", expectedVersion: replacement.version)
    XCTAssertThrowsError(try vault.restoreFromTrash(receipt))
    XCTAssertEqual(try vault.read("note.md").text, "newer")
    try FileManager.default.removeItem(at: vault.root.appending(path: "note.md"))
    XCTAssertThrowsError(try vault.restoreFromTrash(receipt))
    XCTAssertEqual(try history.entries(vault: vault, path: "note.md").count, 1)
  }

  func testRestoreAndReceiptCannotRestoreReplacement() throws {
    let (parent, history, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    let original = try vault.create("note.md", text: "before")
    _ = try vault.save("note.md", text: "after", expectedVersion: original.version)
    let trash = parent.appending(path: "trashed.md")
    let receipt = try transfer(vault, "note.md", to: trash)
    try vault.restoreFromTrash(receipt)
    XCTAssertEqual(try vault.read("note.md").text, "after")
    XCTAssertEqual(
      try history.text(for: XCTUnwrap(history.entries(vault: vault, path: "note.md").first)),
      "before")
    XCTAssertThrowsError(try vault.restoreFromTrash(receipt))
    let second = try transfer(vault, "note.md", to: trash)
    try FileManager.default.removeItem(at: trash)
    try Data("replacement".utf8).write(to: trash)
    XCTAssertThrowsError(try vault.restoreFromTrash(second))
    XCTAssertEqual(try String(contentsOf: trash, encoding: .utf8), "replacement")
  }

  func testPreflightRejectsUnsupportedAndChangedFilesAndLocks() throws {
    let (parent, _, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    _ = try vault.create("note.md", text: "original")
    try vault.createFolder("folder")
    try Data().write(to: vault.root.appending(path: "unsupported.txt"))
    try FileManager.default.createSymbolicLink(
      at: vault.root.appending(path: "link.md"),
      withDestinationURL: vault.root.appending(path: "note.md"))
    try FileManager.default.linkItem(
      at: vault.root.appending(path: "note.md"), to: vault.root.appending(path: "hard.md"))
    for path in ["folder", "unsupported.txt", ".hidden.md", "link.md", "hard.md", "note.md"] {
      XCTAssertThrowsError(try vault.prepareFileChange(path), path)
    }
    try FileManager.default.removeItem(at: vault.root.appending(path: "hard.md"))
    let item = try vault.prepareFileChange("note.md")
    XCTAssertEqual(item.size, 8)
    do {
      let lock = try vault.acquireEditLock("note.md")
      XCTAssertThrowsError(
        try vault.trash(
          item,
          using: { _ in
            XCTFail("moved locked file")
            return parent
          }))
      withExtendedLifetime(lock) {}
    }
    try Data("changed".utf8).write(to: vault.root.appending(path: "note.md"))
    XCTAssertThrowsError(
      try vault.trash(
        item,
        using: { _ in
          XCTFail("moved changed file")
          return parent
        }))
  }

  func testRestoreAllowsTrashMetadataChangesButRejectsContentEdits() throws {
    let (parent, _, vault) = try workspace()
    defer { try? FileManager.default.removeItem(at: parent) }
    _ = try vault.create("note.md", text: "original")
    let trash = parent.appending(path: "trashed.md")
    let receipt = try transfer(vault, "note.md", to: trash)
    try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: trash.path)
    try vault.restoreFromTrash(receipt)
    XCTAssertEqual(try vault.read("note.md").text, "original")

    let next = try transfer(vault, "note.md", to: trash)
    try Data("replaced".utf8).write(to: trash)
    XCTAssertThrowsError(try vault.restoreFromTrash(next))
    XCTAssertThrowsError(try vault.read("note.md"))
    XCTAssertEqual(try String(contentsOf: trash, encoding: .utf8), "replaced")
  }
}
