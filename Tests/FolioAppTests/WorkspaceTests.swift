import AppKit
import FolioCore
import XCTest

@testable import FolioApp

@MainActor final class WorkspaceTests: XCTestCase {
  private func eventually(timeout: Duration = .seconds(3), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition(), ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(35))
    }
    XCTAssertTrue(condition())
  }

  private func scenario(_ body: (Workspace, Vault) async throws -> Void) async throws {
    let domain = "FolioWorkspace." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = UserDefaults(suiteName: domain)!
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.openExample()
    try await eventually {
      model.current == ExampleVault.home && !model.indexing && !model.switching
    }
    try await body(model, XCTUnwrap(model.vault))
  }

  func testRelaunchRestoresLastVaultFolderAndSelectedNoteUntilExplicitClose() async throws {
    let name = "FolioRestore." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: name)
    let root = base.appending(path: "테스트 보관함")
    try FileManager.default.createDirectory(
      at: root.appending(path: "일상/기록"), withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let last = "일상/기록/내 메모.md"
    let selected = try vault.create(last, text: "# 다시 열 문서")
    _ = try vault.create("일상/기록/다른 메모.md", text: "# 다른 문서")
    _ = try vault.create("최신.md", text: "# 첫 화면")
    let preferences = try XCTUnwrap(UserDefaults(suiteName: name))
    let cache = NoteIndex.directory(for: vault)
    let manager = FileManager.default
    guard !manager.fileExists(atPath: cache.path) else { return XCTFail("Unexpected test index") }
    func launch() -> Workspace {
      Workspace(preferences: Preferences(defaults: preferences), support: base)
    }
    let initial = launch()
    let next = launch()
    let closed = launch()
    defer {
      for model in [initial, next, closed] { model.tearDown() }
      preferences.removePersistentDomain(forName: name)
      try? manager.removeItem(at: base)
      try? manager.removeItem(at: cache)
    }
    await initial.connect(root)
    try await eventually { !initial.indexing && !initial.switching && initial.current != nil }
    await initial.selectScope(.folder("일상/기록"))
    await initial.select(last)
    XCTAssertEqual(initial.current, last)
    initial.tearDown()
    await next.restore()
    try await eventually { !next.indexing && !next.switching && next.current == last }
    XCTAssertEqual(next.vault?.identifier, vault.identifier)
    XCTAssertEqual(next.filter, .folder("일상/기록"))
    XCTAssertTrue(next.state.expandedFolders.contains("일상"))
    XCTAssertEqual(next.mode, .reading)
    XCTAssertNil(next.notice)
    await next.disconnect()
    await closed.restore()
    XCTAssertNil(closed.vault)
    XCTAssertNil(closed.notice)
    XCTAssertEqual(try vault.read(last).version, selected.version)
  }

  func testExampleAndSearchAndScopedDraft() async throws {
    try await scenario { model, vault in
      XCTAssertEqual(model.snapshot.notes.count, 9)
      XCTAssertEqual(model.rows.pinnedCount, 2)
      let matches = try await model.browser?.search("교지", limit: 20, duringRefresh: model.indexing)
      XCTAssertEqual(matches?.map(\.title), ["교토 맛집 지도"])
      let destination = try XCTUnwrap(matches?.first?.path)
      await model.select(destination)
      XCTAssertEqual(model.recents.first?.path, ExampleVault.home)
      await model.selectScope(.folder("독서"))
      await model.newNote()
      model.session?.edit("# 봄에 읽을 책\n\n목록")
      await model.select(ExampleVault.home)
      XCTAssertEqual(try vault.read("독서/봄에 읽을 책.md").text, "# 봄에 읽을 책\n\n목록")
      XCTAssertEqual(model.filter, .all)
      XCTAssertEqual(model.current, ExampleVault.home)
      try await eventually { model.rows.folderCounts["독서"] == 3 }
    }
  }

  func testRawExternalReplacementWhileWindowStaysActive() async throws {
    try await scenario { model, vault in
      try Data("# 다른 앱에서 수정".utf8).write(
        to: vault.root.appending(path: ExampleVault.home), options: .atomic)
      try await eventually { model.session?.text == "# 다른 앱에서 수정" }
      try await eventually { model.rows.all[ExampleVault.home]?.title == "다른 앱에서 수정" }
    }
  }

  func testExternalEditCannotBeOverwrittenByNavigation() async throws {
    try await scenario { model, vault in
      model.session?.edit("# 내 편집본")
      try Data("# 다른 기기".utf8).write(
        to: vault.root.appending(path: ExampleVault.home), options: .atomic)
      await model.select(ExampleVault.notes[1].0)
      XCTAssertTrue(model.showComparison)
      XCTAssertEqual(model.current, ExampleVault.home)
      XCTAssertEqual(model.session?.text, "# 내 편집본")
      XCTAssertEqual(try vault.read(ExampleVault.home).text, "# 다른 기기")
    }
  }

  func testSearchCanReadTheFirstBatchBeforeIndexingCompletes() async throws {
    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let root = base.appending(path: "Notes")
    defer { try? FileManager.default.removeItem(at: base) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    for i in 1...30 {
      _ = try vault.create("\(i).md", text: "# 일정 \(i)")
    }
    let browser = VaultBrowser(vault: vault, cache: base.appending(path: "Index"))
    let proceed = DispatchSemaphore(value: 0)
    let (stream, continuation) = AsyncStream.makeStream(of: Int.self)
    let refresh = Task {
      try await browser.refresh { done, _, _ in
        if done == 16 {
          continuation.yield(done)
          _ = proceed.wait(timeout: .now() + 2)
        }
      }
    }
    for await _ in stream { break }
    let first = try await browser.search("일정", limit: 100, duringRefresh: true)
    proceed.signal()
    XCTAssertEqual(first.count, 16)
    let snapshot = try await refresh.value
    XCTAssertEqual(snapshot.notes.count, 30)
    let all = try await browser.search("일정", limit: 100, duringRefresh: false)
    XCTAssertEqual(all.count, 30)
  }

  func testForgetRemovesOnlyLocalIndexAndPreferences() async throws {
    try await scenario { model, vault in
      let index = model.support.appending(path: "Index/\(vault.identifier)")
      XCTAssertTrue(FileManager.default.fileExists(atPath: index.path))
      let before = try vault.read(ExampleVault.home)
      await model.disconnect(forget: true)
      XCTAssertFalse(FileManager.default.fileExists(atPath: index.path))
      XCTAssertNil(model.preferences.defaults.data(forKey: "vault." + vault.identifier))
      XCTAssertEqual(try vault.read(before.path).version, before.version)
    }
  }

  func testEveryExistingNoteOpensForReadingAndDraftStartsInVisualMode() async throws {
    try await scenario { model, vault in
      XCTAssertEqual(model.mode, .reading)
      let initial = try vault.read(ExampleVault.home)
      model.perform(.preview)
      XCTAssertEqual(model.mode, .visual)
      XCTAssertEqual(model.visual?.document.markdown, initial.text)
      model.perform(.source)
      XCTAssertEqual(model.mode, .source)
      await model.select(ExampleVault.notes[1].0)
      XCTAssertEqual(model.mode, .reading)
      await model.select(ExampleVault.home, fragment: "여행 일정")
      XCTAssertEqual(model.mode, .reading)
      XCTAssertEqual(model.fragment, "여행 일정")
      XCTAssertEqual(try vault.read(initial.path).version, initial.version)
      await model.newNote()
      XCTAssertEqual(model.mode, .visual)
      let editor = try XCTUnwrap(model.visual)
      let heading = try XCTUnwrap(editor.document.blocks.first)
      XCTAssertEqual(heading.content, "")
      editor.edit(heading.id) { $0.setContent("서울의 봄") }
      editor.split(heading.id, "서울의 봄", "")
      editor.edit(try XCTUnwrap(editor.document.blocks.last?.id)) { $0.setContent("첫 문장") }
      await model.select(initial.path)
      XCTAssertEqual(try vault.read("서울의 봄.md").text, "# 서울의 봄\n\n첫 문장")
      XCTAssertEqual(model.mode, .reading)
    }
  }

  func testWindowReturnsToItsDisplayOnlyWhileConnected() {
    let main = NSRect(x: 0, y: 0, width: 2560, height: 1409)
    let second = NSRect(x: 2560, y: 194, width: 1512, height: 948)
    let saved = "2686 258 1260 820 2560 194 1512 948 "
    XCTAssertEqual(
      savedFrame(saved, screens: [main, second]),
      NSRect(x: 2686, y: 258, width: 1260, height: 820))
    XCTAssertNil(savedFrame(saved, screens: [main]))
    XCTAssertNil(savedFrame("", screens: [main]))
  }
}
