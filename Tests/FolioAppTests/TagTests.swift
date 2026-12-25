import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class TagTests: XCTestCase {
  private func note(_ path: String, _ tags: [String]) -> NoteSummary {
    NoteSummary(path: path, title: path, preview: "", modified: .distantPast, tags: tags)
  }

  func testTagFilterCombinesTagsAndCoversNestedOnes() {
    let notes = [
      note("a.md", ["UI", "회의"]), note("b.md", ["ui/macos"]), note("c.md", ["회의"]),
      note("d.md", []),
    ]
    func shown(_ filter: FolderScope) -> [String] {
      BrowserRows(snapshot: LibrarySnapshot(notes: notes), filter: filter, pins: [])
        .sections.flatMap { $0.notes.map(\.path) }
    }
    XCTAssertEqual(shown(.tags(["ui"])), ["a.md", "b.md"])
    XCTAssertEqual(shown(.tags(["UI", "회의"])), ["a.md"])
    XCTAssertEqual(shown(.tags([])), ["a.md", "b.md", "c.md"])
    let counts = NoteSummary.tagCounts(notes)
    XCTAssertEqual(
      Dictionary(uniqueKeysWithValues: counts.map { ($0.name, $0.count) }),
      ["UI": 1, "ui/macos": 1, "회의": 2])
  }

  func testFolderFinderTellsEqualNamesApart() {
    let folders = ["일", "일/회의", "개인", "개인/회의", "개인/회의/2026", "개인/회의록"]
    XCTAssertEqual(FolderMatch.find("", in: folders).map(\.depth).max(), 2)
    XCTAssertEqual(FolderMatch.find("", in: folders).count, 6)
    let found = FolderMatch.find("회의", in: folders)
    XCTAssertEqual(found.map(\.path), ["개인/회의", "일/회의", "개인/회의록", "개인/회의/2026"])
    XCTAssertEqual(found[1].parents, ["일"])
    XCTAssertEqual(FolderMatch.find("일/회의", in: folders).first?.path, "일/회의")
    XCTAssertEqual(FolderMatch.find("개인 2026", in: folders).map(\.path), ["개인/회의/2026"])
    XCTAssertTrue(FolderMatch.find("없음", in: folders).isEmpty)
  }

  func testChoosingTagsAndFoldersInTheWindow() async throws {
    let domain = "FolioTests." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    model.preferences.showFolders = true
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    let notes = base.appending(path: "메모")
    for (path, text) in [
      ("일/회의/백엔드.md", "# 백엔드 회의\n\n배포 순서를 확인한다.\n\n#SwiftUI #디자인 #출시"),
      ("개인/회의/반상회.md", "# 반상회\n\n#회의 #동네"), ("개인/세금.md", "# 세금\n\n#국세청 #환급"),
      ("개인/클라우드.md", "---\ntags: [클라우드, 백로그]\n---\n# 클라우드\n\n`#코드`는 태그가 아니다."),
    ] {
      let file = notes.appending(path: path)
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(text.utf8).write(to: file)
    }
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.orderBackOnBuiltInDisplay()
    await model.connect(notes)
    try await wait { model.rows.tags.count == 9 }
    XCTAssertFalse(model.rows.tags.contains { $0.name == "코드" })
    try Data("<!doctype html><title>매출</title><meta name=\"claude:search\" content=\"a\">".utf8)
      .write(to: notes.appending(path: "매출 대시보드.html"))
    try Data("<!doctype html><title>저장한 글</title>".utf8)
      .write(to: notes.appending(path: "저장한 글.html"))
    model.refresh()
    try await wait { model.snapshot.otherFiles.filter(\.isClaudeArtifact).count == 1 }
    try capture(window, "Artifact")

    model.follow(NoteOutline.tagScheme + "swiftui")
    try await wait { model.current == "일/회의/백엔드.md" }
    XCTAssertEqual(model.rows.sections.flatMap { $0.notes.map(\.path) }, ["일/회의/백엔드.md"])
    try capture(window, "Tags")
    model.selectTag("디자인", extending: true)
    try await wait { model.filter == .tags(["SwiftUI", "디자인"]) }

    model.perform(.quick)
    try await wait { window.firstResponder is NSTextView }
    let quick = try XCTUnwrap(window.firstResponder as? NSTextView)
    quick.insertText("#", replacementRange: quick.selectedRange())
    try await Task.sleep(for: .milliseconds(250))
    try capture(window, "TagSearch-All")
    quick.insertText("회", replacementRange: quick.selectedRange())
    try await Task.sleep(for: .milliseconds(250))
    try capture(window, "TagSearch")
    quick.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    try await wait { model.filter == .tags(["회의"]) }
    XCTAssertNil(model.search)
    XCTAssertEqual(model.rows.sections.flatMap { $0.notes.map(\.path) }, ["개인/회의/반상회.md"])

    model.perform(.folderSearch)
    try await wait { window.firstResponder is NSTextView }
    try capture(window, "Folders-Tree")
    let field = try XCTUnwrap(window.firstResponder as? NSTextView)
    field.insertText("회의", replacementRange: field.selectedRange())
    try await Task.sleep(for: .milliseconds(200))
    try capture(window, "Folders-Found")
    field.doCommand(by: #selector(NSResponder.moveDown(_:)))
    try await Task.sleep(for: .milliseconds(60))
    field.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    try await wait { model.filter == .folder("일/회의") }
    XCTAssertNil(model.search)
  }

  func testTagSearchPutsTheClosestTagFirst() {
    let tags = ["대회의", "업무/회의", "회의", "회의록", "환급", "API"].map { (name: $0, count: 1) }
    func names(_ query: String) -> [String] { TagMatch.find(query, in: tags).map(\.name) }
    XCTAssertEqual(names("회의"), ["회의", "회의록", "업무/회의", "대회의"])
    XCTAssertEqual(names("회의".decomposedStringWithCanonicalMapping).first, "회의")
    XCTAssertEqual(names("api"), ["API"])
    XCTAssertEqual(names(""), tags.map(\.name))
    XCTAssertEqual(names("없음"), [])
  }

  private func wait(_ condition: () -> Bool, line: UInt = #line) async throws {
    for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(25)) }
    XCTAssertTrue(condition(), line: line)
    try await Task.sleep(for: .milliseconds(150))
  }

  private func capture(_ window: NSWindow, _ name: String) throws {
    guard let folder = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    let view = try XCTUnwrap(window.contentView)
    view.layoutSubtreeIfNeeded()
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
      to: URL(fileURLWithPath: folder).appending(path: name + ".png"))
  }
}
