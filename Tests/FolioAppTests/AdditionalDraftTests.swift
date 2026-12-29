import FolioCore
import Foundation
import XCTest

@testable import FolioApp

@MainActor final class AdditionalDraftTests: XCTestCase {
  func testIndependentDraftRecoveryAndCleanup() async throws {
    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let root = base.appending(path: "Vault")
    let otherRoot = base.appending(path: "Other")
    let recovery = base.appending(path: "Recovery")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: otherRoot, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let otherVault = try Vault(root: otherRoot)
    XCTAssertEqual(
      try NoteSession.additionalDraftIDs(vault: vault, recoveryDirectory: recovery), [])

    let firstID = UUID()
    let secondID = UUID()
    let main = NoteSession(vault: vault, recoveryDirectory: recovery)
    let first = NoteSession(vault: vault, recoveryDirectory: recovery, additionalDraftID: firstID)
    let second = NoteSession(vault: vault, recoveryDirectory: recovery, additionalDraftID: secondID)
    let other = NoteSession(
      vault: otherVault, recoveryDirectory: recovery, additionalDraftID: UUID())
    let sessions = [main, first, second, other]
    defer { for session in sessions { session.waitForRecovery() } }
    let documents = try [
      vault.create("main.md", text: "main"), vault.create("first.md", text: "first"),
      vault.create("second.md", text: "second"), otherVault.create("other.md", text: "other"),
    ]
    for (session, document) in zip(sessions, documents) { session.open(document) }
    let locks = try [
      vault.acquireEditLock("main.md"), vault.acquireEditLock("first.md"),
      vault.acquireEditLock("second.md"), otherVault.acquireEditLock("other.md"),
    ]
    for (session, text) in zip(sessions, ["# Main", "# First", "# Second", "# Other"]) {
      session.edit(text)
      session.waitForRecovery()
    }
    withExtendedLifetime(locks) {}
    try Data().write(to: recovery.appending(path: vault.identifier + ".invalid.json"))
    try FileManager.default.createDirectory(
      at: recovery.appending(path: vault.identifier + "." + UUID().uuidString + ".json"),
      withIntermediateDirectories: false)
    XCTAssertEqual(
      Set(try NoteSession.additionalDraftIDs(vault: vault, recoveryDirectory: recovery)),
      Set([firstID, secondID]))

    let recoveredMain = NoteSession(vault: vault, recoveryDirectory: recovery)
    let recoveredFirst = NoteSession(
      vault: vault, recoveryDirectory: recovery, additionalDraftID: firstID)
    let recoveredSecond = NoteSession(
      vault: vault, recoveryDirectory: recovery, additionalDraftID: secondID)
    let hasMain = try await recoveredMain.recoverIfNeeded()
    let hasFirst = try await recoveredFirst.recoverIfNeeded()
    let hasSecond = try await recoveredSecond.recoverIfNeeded()
    XCTAssertTrue(hasMain)
    XCTAssertTrue(hasFirst)
    XCTAssertTrue(hasSecond)
    XCTAssertEqual(recoveredMain.text, "# Main")
    XCTAssertEqual(recoveredFirst.text, "# First")
    XCTAssertEqual(recoveredSecond.text, "# Second")

    recoveredFirst.discardAfterConfirmation()
    recoveredFirst.waitForRecovery()
    XCTAssertEqual(
      try NoteSession.additionalDraftIDs(vault: vault, recoveryDirectory: recovery), [secondID])
    let saved = await recoveredSecond.saveCopy()
    XCTAssertTrue(saved)
    recoveredSecond.waitForRecovery()
    XCTAssertEqual(
      try NoteSession.additionalDraftIDs(vault: vault, recoveryDirectory: recovery), [])
    XCTAssertNotNil(
      try DraftJournal(location: recovery.appending(path: vault.identifier + ".json"))
        .read())
    XCTAssertEqual(try vault.scan().files.count, 4)
  }

  func testEnumerationReportsDirectoryReadErrors() throws {
    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    let vault = try Vault(root: base)
    let file = base.appending(path: "not-a-directory")
    try Data().write(to: file)
    XCTAssertThrowsError(try NoteSession.additionalDraftIDs(vault: vault, recoveryDirectory: file))
  }
}
