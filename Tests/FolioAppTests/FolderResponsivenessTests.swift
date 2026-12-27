import FolioCore
import XCTest

@testable import FolioApp

@MainActor final class FolderResponsivenessTests: XCTestCase {
  func testCreatedAndMovedFoldersAppearBeforeRefreshCompletes() async throws {
    let domain = "FolioFolders." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    try vault.createFolder("Source")
    try vault.createFolder("Target")
    try vault.createFolder("Source/자료")
    _ = try vault.create("Source/Note.md", text: "# Note")
    _ = try vault.addAttachment("Source/자료/map.png", data: Data("sample".utf8))
    try vault.createWebPage("Source/자료/표.htm", html: "<p>table</p>")
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.connect(root, preferred: "Source/Note.md")
    for _ in 0..<200 where model.indexing || model.current != "Source/Note.md" {
      try await Task.sleep(for: .milliseconds(20))
    }
    await model.selectScope(.folder("Target"))
    await model.addFolder("New")
    XCTAssertTrue(model.snapshot.folders.contains("Target/New"))
    XCTAssertEqual(model.filter, .folder("Target/New"))
    XCTAssertTrue(model.state.expandedFolders.contains("Target"))
    let item = try XCTUnwrap(model.activeVault)
    await model.moveItem(in: item, path: "Source", toFolder: "Target")
    XCTAssertTrue(model.snapshot.folders.contains("Target/Source"))
    XCTAssertFalse(model.snapshot.folders.contains("Source"))
    XCTAssertNotNil(model.rows.all["Target/Source/Note.md"])
    XCTAssertNil(model.rows.all["Source/Note.md"])
    XCTAssertTrue(model.snapshot.folders.contains("Target/Source/자료"))
    XCTAssertEqual(model.rows.folderCounts["Target"], 2)
    XCTAssertEqual(model.snapshot.otherFiles.first?.path, "Target/Source/자료/표.htm")
    XCTAssertEqual(
      model.snapshot.attachments.uniquePath(named: "map.png"), "Target/Source/자료/map.png")
    XCTAssertTrue(model.folderTreeRows.contains { $0.path == "Target/Source" })
    await model.undoMove(in: item)
    XCTAssertTrue(model.snapshot.folders.contains("Source/자료"))
    XCTAssertEqual(model.rows.folderCounts["Source"], 2)
    XCTAssertEqual(model.snapshot.attachments.uniquePath(named: "map.png"), "Source/자료/map.png")
    XCTAssertNil(model.rows.all["Target/Source/Note.md"])
    await model.selectScope(.folder("Target"))
    await model.addFolder("New")
    XCTAssertNotNil(model.notice)
    XCTAssertEqual(model.snapshot.folders.filter { $0 == "Target/New" }.count, 1)
  }
  private func whileCoordinating(_ url: URL, run: () async throws -> Void) async throws {
    let proceed = DispatchSemaphore(value: 0)
    let (stream, ready) = AsyncStream.makeStream(of: Bool.self)
    let holder = Task.detached {
      var error: NSError?
      NSFileCoordinator().coordinate(writingItemAt: url, options: .forMoving, error: &error) { _ in
        ready.yield(true)
        _ = proceed.wait(timeout: .now() + 5)
      }
      ready.finish()
      if let error { throw error }
    }
    for await _ in stream { break }
    do {
      try await run()
    } catch {
      proceed.signal()
      try await holder.value
      throw error
    }
    proceed.signal()
    try await holder.value
  }

  func testSidebarReflectsTheRequestDuringCoordinationAndRollsBackOnFailure() async throws {
    let domain = "FolioFolderPreview." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    try vault.createFolder("자료")
    try vault.createFolder("대상")
    try vault.createFolder("자료/하위")
    _ = try vault.create("자료/메모.md", text: "# 원본")
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.connect(root, preferred: "자료/메모.md")
    for _ in 0..<200 where model.indexing || model.current != "자료/메모.md" {
      try await Task.sleep(for: .milliseconds(20))
    }
    let item = try XCTUnwrap(model.activeVault)
    await model.selectScope(.folder("대상"))
    var action: Task<Void, Never>?
    try await whileCoordinating(root.appending(path: "대상/연간")) {
      action = Task { await model.addFolder("연간") }
      try await Task.sleep(for: .milliseconds(100))
      XCTAssertTrue(model.folderTreeRows.contains { $0.path == "대상/연간" })
      XCTAssertFalse(model.snapshot.folders.contains("대상/연간"))
      XCTAssertFalse(FileManager.default.fileExists(atPath: root.appending(path: "대상/연간").path))
    }
    await action?.value
    XCTAssertEqual(model.filter, .folder("대상/연간"))
    await model.selectScope(.folder("자료/하위"))
    try await whileCoordinating(root.appending(path: "자료")) {
      action = Task { await model.moveItem(in: item, path: "자료", toFolder: "대상") }
      try await Task.sleep(for: .milliseconds(100))
      XCTAssertTrue(model.folderTreeRows.contains { $0.path == "대상/자료/하위" })
      XCTAssertFalse(model.folderTreeRows.contains { $0.path == "자료" })
      XCTAssertTrue(model.snapshot.folders.contains("자료"))
      XCTAssertNotNil(model.rows.all["자료/메모.md"])
    }
    await action?.value
    XCTAssertEqual(model.filter, .folder("대상/자료/하위"))
    XCTAssertTrue(model.snapshot.folders.contains("대상/자료"))
    await model.selectScope(.folder("대상"))
    await model.addFolder("자료")
    XCTAssertNotNil(model.notice)
    XCTAssertEqual(model.folderTreeRows.filter { $0.path == "대상/자료" }.count, 1)
    XCTAssertEqual(model.filter, .folder("대상"))
    model.notice = nil
    try vault.createFolder("대상/충돌")
    await model.relocate(in: item, source: "대상/자료", destination: "대상/충돌")
    XCTAssertNil(model.pendingFolder)
    XCTAssertNotNil(model.notice)
    XCTAssertTrue(model.folderTreeRows.contains { $0.path == "대상/자료" })
    XCTAssertNotNil(model.rows.all["대상/자료/메모.md"])
    XCTAssertEqual(try vault.read("대상/자료/메모.md").text, "# 원본")
  }
}
