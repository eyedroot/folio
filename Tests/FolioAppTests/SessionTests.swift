import AppKit
import FolioCore
import XCTest

@testable import FolioApp

@MainActor final class SessionTests: XCTestCase {
  private func scenario(_ body: (Vault, NoteSession, URL) async throws -> Void) async throws {
    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let directory = base.appending(path: "Notes")
    let recovery = base.appending(path: "Recovery")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let vault = try Vault(root: directory)
    let session = NoteSession(vault: vault, recoveryDirectory: recovery)
    defer { session.waitForRecovery() }
    try await body(vault, session, recovery)
  }

  func testVisualDiagramInsertionUndoAndSaveKeepSurroundingNote() async throws {
    try await scenario { vault, session, _ in
      let original = "# 도표\r\n\r\n다음 문장\r\n"
      let file = try vault.create("도표.md", text: original)
      session.open(file)
      let editor = VisualEditing(session: session)
      editor.focusBlock(0)
      editor.insertDiagram()
      let code = try XCTUnwrap(editor.document.blocks.first { $0.language == "mermaid" })
      XCTAssertTrue(code.content.hasPrefix("flowchart LR"))
      XCTAssertTrue(session.text.hasPrefix("# 도표\r\n\r\n```mermaid\r\n"))
      XCTAssertTrue(session.text.hasSuffix("\r\n```\r\n\r\n다음 문장\r\n"))
      editor.undo.undo()
      XCTAssertEqual(session.text, original)
      editor.undo.redo()
      _ = await session.flush()
      let reopened = try vault.read("도표.md")
      XCTAssertEqual(reopened.text, editor.document.markdown)
      XCTAssertEqual(ReadingDocument(reopened.text).records[1].language, "mermaid")
    }
  }

  func testDebounceAndLockDuringUnsavedEdit() async throws {
    try await scenario { vault, session, _ in
      session.open(try vault.create("메모.md", text: "한 줄"))
      session.edit("한 줄\r\n두 줄")
      XCTAssertThrowsError(try vault.acquireEditLock("메모.md"))
      try await Task.sleep(for: .milliseconds(200))
      XCTAssertEqual(try vault.read("메모.md").text, "한 줄")
      try await Task.sleep(for: .milliseconds(550))
      XCTAssertEqual(try vault.read("메모.md").text, "한 줄\r\n두 줄")
      XCTAssertFalse(session.dirty)
      XCTAssertNoThrow(try vault.acquireEditLock("메모.md"))
    }
  }

  func testDraftNamesAndStablePaths() async throws {
    try await scenario { vault, session, _ in
      try vault.createFolder("개인")
      _ = try vault.create("개인/여행.md", text: "original")
      session.new(in: "개인")
      _ = await session.flush()
      XCTAssertEqual(try vault.scan().files.count, 1)
      session.edit("# 여행\n\nhello")
      _ = await session.flush()
      XCTAssertEqual(session.path, "개인/여행 2.md")
      session.edit("# 바뀐 제목")
      _ = await session.flush()
      XCTAssertEqual(try vault.read("개인/여행 2.md").text, "# 바뀐 제목")
      XCTAssertEqual(try vault.read("개인/여행.md").text, "original")
      XCTAssertEqual(try vault.scan().files.count, 2)
    }
  }

  func testExternalConflictSurvivesRelaunchAndCopy() async throws {
    try await scenario { vault, session, recovery in
      let doc = try vault.create("메모.md", text: "# 원본")
      session.open(doc)
      session.edit("# 편집 중")
      _ = try vault.save("메모.md", text: "# 외부 수정", expectedVersion: doc.version)
      let ok = await session.flush()
      XCTAssertFalse(ok)
      XCTAssertEqual(session.diskText, "# 외부 수정")
      session.waitForRecovery()
      let recovered = NoteSession(vault: vault, recoveryDirectory: recovery)
      let hasDraft = try await recovered.recoverIfNeeded()
      XCTAssertTrue(hasDraft)
      XCTAssertEqual(recovered.text, "# 편집 중")
      let copied = await recovered.saveCopy()
      XCTAssertTrue(copied)
      recovered.waitForRecovery()
      XCTAssertEqual(try vault.read("메모.md").text, "# 외부 수정")
      XCTAssertEqual(try vault.read("편집 중 복구본.md").text, "# 편집 중")
      let after = try await NoteSession(vault: vault, recoveryDirectory: recovery).recoverIfNeeded()
      XCTAssertFalse(after)
    }
  }

  func testExternalReplacementAndDeletion() async throws {
    try await scenario { vault, session, _ in
      let doc = try vault.create("메모.md", text: "# 원본")
      session.open(doc)
      _ = try vault.save("메모.md", text: "changed", expectedVersion: doc.version)
      await session.checkForExternalChange()
      XCTAssertEqual(session.text, "changed")
      session.edit("pending")
      try FileManager.default.removeItem(at: vault.root.appending(path: doc.path))
      _ = await session.flush()
      XCTAssertNotNil(session.issue)
      XCTAssertEqual(try vault.scan().files.count, 0)
      XCTAssertEqual(session.text, "pending")
    }
  }

  func testSettingsPersistRejectCollisionAndReset() {
    let domain = "FolioTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: domain)!
    defer { defaults.removePersistentDomain(forName: domain) }
    let prefs = Preferences(defaults: defaults)
    prefs.assign(Shortcut("e"), to: .quick)
    XCTAssertNotNil(prefs.shortcutError)
    XCTAssertEqual(prefs.shortcut(.quick).display, "⌘P")
    prefs.assign(Shortcut("x"), to: .quick)
    XCTAssertEqual(prefs.shortcut(.quick).display, "⌘P")
    prefs.assign(Shortcut("j", [.command, .shift]), to: .quick)
    prefs.accentID = "보라"
    let restored = Preferences(defaults: defaults)
    XCTAssertEqual(restored.shortcut(.quick).display, "⇧⌘J")
    XCTAssertEqual(restored.accentID, "보라")
    restored.resetAll()
    XCTAssertEqual(restored.shortcut(.quick).display, "⌘P")
  }

  func testKeyboardShortcutUsesPhysicalKeyWhenInputSourceSuppliesHangul() throws {
    let event = try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero,
        modifierFlags: [.command, .shift], timestamp: 1, windowNumber: 0,
        context: nil, characters: "ㅓ", charactersIgnoringModifiers: "ㅓ", isARepeat: false,
        keyCode: 38))
    XCTAssertEqual(Shortcut(event: event)?.display, "⇧⌘J")
  }

  func testMissingOriginalFolderCanRecoverElsewhereWithoutOverwrite() async throws {
    try await scenario { vault, session, recovery in
      try vault.createFolder("여행")
      session.open(try vault.create("여행/메모.md", text: "before"))
      session.edit("after")
      try FileManager.default.removeItem(at: vault.root.appending(path: "여행"))
      _ = await session.flush()
      XCTAssertNotNil(session.issue)
      let output = recovery.deletingLastPathComponent().appending(path: "기존.md")
      try Data("keep".utf8).write(to: output)
      do {
        try await session.exportCopy(to: output)
        XCTFail("Overwrote existing file")
      } catch {}
      XCTAssertTrue(session.dirty)
      XCTAssertEqual(try String(contentsOf: output, encoding: .utf8), "keep")
      let copy = output.deletingLastPathComponent().appending(path: "복구.md")
      try await session.exportCopy(to: copy)
      XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "after")
      XCTAssertFalse(session.dirty)
    }
  }

  func testRapidEditsLeaveOnlyLastRecoveryRevisionThenClearOnSave() async throws {
    try await scenario { vault, session, directory in
      let doc = try vault.create("memo.md", text: "before")
      session.open(doc)
      for n in 1...200 { session.edit("새 문장 " + String(n)) }
      session.waitForRecovery()
      let journal = DraftJournal(location: directory.appending(path: vault.identifier + ".json"))
      XCTAssertEqual(try journal.read()?.text, "새 문장 200")
      _ = await session.flush()
      session.waitForRecovery()
      XCTAssertNil(try journal.read())
      XCTAssertEqual(try vault.read(doc.path).text, "새 문장 200")
    }
  }

  func testPresetAccentsUseLighterVariantsOnDarkBackgrounds() throws {
    for preset in Preferences.accents.dropFirst() {
      func brightness(_ name: NSAppearance.Name) throws -> CGFloat {
        let appearance = try XCTUnwrap(NSAppearance(named: name))
        var brightness: CGFloat?
        appearance.performAsCurrentDrawingAppearance {
          brightness = preset.color.usingColorSpace(.sRGB)?.brightnessComponent
        }
        return try XCTUnwrap(brightness)
      }
      XCTAssertGreaterThan(try brightness(.darkAqua), try brightness(.aqua), preset.id)
    }
  }
}
