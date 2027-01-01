import FolioCore
import Foundation
import Testing

@testable import FolioApp

@Suite struct LibraryTests {
  @Test func htmlReferencesUseTheSameResolutionOrderAsAttachments() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = try Vault(root: root)
    try vault.createFolder("A")
    try vault.createFolder("B")
    try vault.createFolder("C")
    _ = try vault.addAttachment("A/example.html", data: Data("A".utf8))
    _ = try vault.addAttachment("B/example.html", data: Data("B".utf8))
    _ = try vault.addAttachment("B/unique.html", data: Data("C".utf8))
    _ = try vault.create("A/first.md", text: "# First\n![[example.html]]\n![[example.html]]")
    _ = try vault.create("C/second.md", text: "# Second\n[example](../B/example.html)")
    _ = try vault.create("C/third.md", text: "# Third\n![[unique.html]]")
    _ = try vault.create("C/ambiguous.md", text: "# Ambiguous\n![[example.html]]")
    let browser = VaultBrowser(vault: vault, cache: root.appending(path: "cache"))
    let snapshot = try await browser.refresh { _, _, _ in }
    #expect(snapshot.relatedNotes["A/example.html"]?.map(\.path) == ["A/first.md"])
    #expect(snapshot.relatedNotes["B/example.html"]?.map(\.path) == ["C/second.md"])
    #expect(snapshot.relatedNotes["B/unique.html"]?.map(\.path) == ["C/third.md"])
  }

  @Test func oldSettingsDecodeAndFoldersStayIndependent() throws {
    var settings = try JSONDecoder().decode(
      VaultSettings.self, from: Data(#"{"pins":["a.md"],"recent":[]}"#.utf8))
    #expect(settings.pins == ["a.md"])
    #expect(settings.options(for: .all) == LibraryOptions())
    var options = LibraryOptions()
    options.sort = .title
    settings.setOptions(options, for: .folder("a"))
    #expect(settings.options(for: .folder("a")) == options)
    #expect(settings.options(for: .all) == LibraryOptions())
    let restored = try JSONDecoder().decode(
      VaultSettings.self, from: JSONEncoder().encode(settings))
    #expect(restored.options(for: .folder("a")) == options)
  }

  @Test func folderTreeRespectsExpansion() {
    let folders = ["a", "a/b", "a/b/c", "z"]
    #expect(visibleFolderRows(folders, expanded: []).map(\.path) == ["a", "z"])
    let rows = visibleFolderRows(folders, expanded: ["a", "a/b"])
    #expect(rows.map(\.path) == folders)
    #expect(rows.map(\.depth) == [0, 1, 2, 0])
    #expect(rows.map(\.hasChildren) == [true, true, false, false])
    #expect(
      visibleFolderRows(["a/b/c"], expanded: ["a", "a/b"]).map(\.path) == ["a", "a/b", "a/b/c"])
  }

  @Test func sortingGroupingAndPins() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = Date(timeIntervalSince1970: 1_735_732_800)
    func note(_ path: String, _ days: Int) -> NoteSummary {
      NoteSummary(
        path: path, title: path, preview: "",
        modified: calendar.date(byAdding: .day, value: -days, to: now)!)
    }
    let snapshot = LibrarySnapshot(notes: [
      note("c", 8), note("b", 1), note("a", 0), note("pin", 50),
    ])
    let rows = BrowserRows(
      snapshot: snapshot, filter: .all, pins: ["pin"], now: now, calendar: calendar)
    #expect(rows.sections.map(\.id) == ["고정", "오늘", "어제", "이전 30일"])
    var options = LibraryOptions()
    options.sort = .title
    options.ascending = true
    let alphabetical = BrowserRows(
      snapshot: snapshot, filter: .all, pins: ["pin"], options: options, now: now,
      calendar: calendar)
    #expect(alphabetical.sections.map(\.id) == ["고정", ""])
    #expect(alphabetical.sections.last?.notes.map(\.path) == ["a", "b", "c"])
  }
  @Test func lookupIncludesNotesOutsideTheSelectedFolder() {
    let notes = [
      NoteSummary(path: "a/one.md", title: "One", preview: "", modified: .distantPast),
      NoteSummary(path: "b/two.md", title: "Two", preview: "", modified: .distantPast),
    ]
    let rows = BrowserRows(
      snapshot: LibrarySnapshot(notes: notes), filter: .folder("a"), pins: ["b/two.md"])
    #expect(rows.sections.flatMap(\.notes).map(\.path) == ["a/one.md"])
    #expect(rows.all["b/two.md"]?.title == "Two")
    #expect(rows.all["missing.md"] == nil)
    #expect(rows.folderCounts == ["a": 1, "b": 1])
    #expect(rows.pinnedCount == 1)
  }

  @Test func createdSortAndExplicitGrouping() {
    let now = Date(timeIntervalSince1970: 1_735_732_800)
    let old = now.addingTimeInterval(-86400 * 3)
    let notes = [
      NoteSummary(path: "z", title: "z", preview: "", modified: old, created: now),
      NoteSummary(path: "a", title: "a", preview: "", modified: now, created: old),
    ]
    var options = LibraryOptions()
    options.sort = .created
    options.grouping = .off
    let rows = BrowserRows(
      snapshot: LibrarySnapshot(notes: notes), filter: .all, pins: [], options: options, now: now)
    #expect(rows.sections.flatMap(\.notes).map(\.path) == ["z", "a"])
    options.sort = .title
    options.grouping = .on
    let grouped = BrowserRows(
      snapshot: LibrarySnapshot(notes: notes), filter: .all, pins: [], options: options, now: now)
    #expect(Set(grouped.sections.map(\.id)).count == grouped.sections.count)
    #expect(grouped.sections.flatMap(\.notes).count == 2)
  }

}

@Suite struct FolderStickyTests {
  private let row = FolderTreeLayout.rowHeight
  @Test func folderRowsCoverTheViewportAfterScrollingOrFolding() {
    let rows = (0..<1000).map { FolderTreeRow(path: String($0), depth: 0, hasChildren: false) }
    let layout = FolderTreeLayout(rows: rows)
    for offset in [-40.0, 0, 16, 410.5, 994.4 * row, 1002 * row] {
      let visible = layout.rowsNearViewport(offset: offset, viewportHeight: 321)
      let top = min(max(0, offset), 1000 * row - 321)
      #expect(visible.contains(Int(top / row)))
      #expect(visible.contains(Int((top + 320.99) / row)))
      #expect(visible.count <= 21)
      #expect(visible.lowerBound >= 0 && visible.upperBound <= rows.count)
    }
    let folded = FolderTreeLayout(rows: Array(rows.prefix(2)))
    #expect(folded.rowsNearViewport(offset: 1200, viewportHeight: 320) == 0..<2)
    #expect(layout.rowsNearViewport(offset: 300, viewportHeight: 0).isEmpty)
    #expect(FolderTreeLayout(rows: []).rowsNearViewport(offset: 0, viewportHeight: 500).isEmpty)
  }

  @Test func stickyAncestorsPushAndReplaceAtSiblingBoundaries() {
    let rows = visibleFolderRows(
      ["a", "a/b", "a/b/c", "a/b/d", "a/e", "z", "z/q"], expanded: ["a", "a/b", "z"])
    let layout = FolderTreeLayout(rows: rows)
    func sticky(_ offset: Double) -> [StickyFolderRow] {
      layout.stickyRows(offset: offset, viewportHeight: 400)
    }
    #expect(sticky(0).isEmpty)
    #expect(sticky(row / 2).map(\.row.path) == ["a", "a/b"])
    #expect(sticky(1 * row).map(\.row.path) == ["a", "a/b"])
    #expect(sticky(2 * row).map(\.row.path) == ["a", "a/b"])
    #expect(sticky(2.5 * row).map(\.y) == [0, row / 2])
    #expect(sticky(3.5 * row).map(\.row.path) == ["a"])
    #expect(sticky(4 * row).map(\.row.path) == ["a"])
    #expect(sticky(4.5 * row).map(\.y) == [-row / 2])
    #expect(sticky(5 * row).isEmpty)
    #expect(sticky(5 * row + 1).map(\.row.path) == ["z"])
  }

  @Test func collapsedFoldersAndShortViewportDoNotLeaveStaleHeaders() {
    let expanded = FolderTreeLayout(
      rows: visibleFolderRows((0..<20).map { "a/b/item-\($0)" } + ["z"], expanded: ["a", "a/b"]))
    #expect(
      expanded.stickyRows(offset: row / 2, viewportHeight: 300).map(\.row.path) == ["a", "a/b"])
    #expect(
      expanded.stickyRows(offset: 2 * row, viewportHeight: 300).map(\.row.path) == ["a", "a/b"])
    let folded = FolderTreeLayout(rows: visibleFolderRows(["a/b/c", "z"], expanded: []))
    #expect(folded.stickyRows(offset: 2 * row, viewportHeight: 300).isEmpty)
    #expect(expanded.stickyRows(offset: 2 * row, viewportHeight: row).isEmpty)
  }

  @Test func dividerAboveTheSelectedNoteStaysWithinItsSection() {
    func note(_ path: String) -> NoteSummary {
      NoteSummary(path: path, title: path, preview: "", modified: .distantPast)
    }
    let sections = [
      NoteSection(id: "오늘", notes: [note("a.md"), note("b.xlsx")]),
      NoteSection(id: "어제", notes: [note("c.md")]),
    ]
    #expect(pathAbove("b.xlsx", in: sections) == "a.md")
    #expect(pathAbove("a.md", in: sections) == nil)
    #expect(pathAbove("c.md", in: sections) == nil)
    #expect(pathAbove(nil, in: sections) == nil)
  }

  @Test func listBuildsOnlyRowsNearTheViewport() {
    func notes(_ prefix: String, _ count: Int) -> [NoteSummary] {
      (0..<count).map {
        NoteSummary(path: "\(prefix)\($0).md", title: "", preview: "", modified: .distantPast)
      }
    }
    let sections = [
      NoteSection(id: "오늘", notes: notes("a", 2)), NoteSection(id: "작년", notes: notes("b", 10_000)),
    ]
    #expect(NoteListLayout(sections, previewLines: 1).rowHeight == 78)
    #expect(NoteListLayout(sections, previewLines: 3).rowHeight == 114)
    #expect(NoteListLayout(sections, previewLines: 1, scale: 1.5).rowHeight == 102)
    let layout = NoteListLayout(sections)
    #expect(layout.height == 50 + 2 * 96 + 68 + 10_000 * 96)
    #expect(
      layout.slots(from: 0, to: 350).map(\.id) == [
        "section:오늘", "a0.md", "a1.md", "section:작년", "b0.md",
      ])
    #expect(layout.slots(from: 0, to: 350).map(\.y) == [0, 50, 146, 242, 310])
    let last = layout.frame(of: "b9999.md")?.y
    #expect(last == layout.height - 96)
    let end = layout.slots(from: layout.height - 600, to: layout.height)
    #expect(end.count == 7)
    #expect(end.last?.id == "b9999.md")
    #expect(layout.offset(revealing: "a1.md", current: 80, viewport: 300) == nil)
    #expect(layout.offset(revealing: "a0.md", current: 80, viewport: 300) == 50)
    #expect(layout.offset(revealing: "b1.md", current: 80, viewport: 300) == 202)
  }

  @Test func folderPathsKeepTheirDeepestComponentsAndRespectTheCurrentScope() {
    let deep = "엔지니어/개발도구 설정/프로젝트/2026/회의"
    #expect(NoteFolderPath.label(folder: deep, scope: .all, vaultName: "내 보관함") == deep)
    #expect(
      NoteFolderPath.label(folder: deep, scope: .folder("엔지니어"), vaultName: "내 보관함")
        == "개발도구 설정/프로젝트/2026/회의")
    #expect(
      NoteFolderPath.label(
        folder: deep, scope: .folder("엔지니어/개발도구 설정/프로젝트/2026"), vaultName: "내 보관함"
      ) == "회의")
    #expect(NoteFolderPath.label(folder: deep, scope: .folder(deep), vaultName: "내 보관함") == "회의")
    #expect(NoteFolderPath.label(folder: "", scope: .all, vaultName: "내 보관함") == "내 보관함")
    #expect(NoteFolderPath.label(folder: deep, scope: .pinned, vaultName: "내 보관함") == deep)
    #expect(NoteFolderPath.label(folder: deep, scope: .tags(["태그"]), vaultName: "내 보관함") == deep)
    let nfd = "가/나".decomposedStringWithCanonicalMapping
    #expect(NoteFolderPath.label(folder: nfd, scope: .folder("가"), vaultName: "Vault") == "나")
    #expect(
      NoteFolderPath.candidates(deep) == [
        "엔지니어 › 개발도구 설정 › 프로젝트 › 2026 › 회의", "… › 2026 › 회의", "… › 회의", "회의",
      ])
    #expect(NoteFolderPath.candidates("프로젝트/회의") == ["프로젝트 › 회의", "… › 회의", "회의"])
    #expect(NoteFolderPath.candidates("회의") == ["회의"])
  }

  @Test func directAndNestedNotesAlwaysShowTheirLocationWhenEnabled() {
    let notes = ["생활/여행/A.md", "생활/B.md", "생활/자동차/C.md", "생활/D.md"].map {
      NoteSummary(
        path: $0, title: ($0 as NSString).lastPathComponent, preview: "", modified: .distantPast)
    }
    let rows = BrowserRows(
      snapshot: LibrarySnapshot(notes: notes), filter: .folder("생활"), pins: [],
      options: LibraryOptions(sort: .title, ascending: true))
    let layout = NoteListLayout(rows.sections, showsFolderPaths: true)
    let labels = rows.sections.flatMap { section in
      section.notes.map {
        NoteFolderPath.label(folder: $0.folder, scope: .folder("생활"), vaultName: "보관함")
      }
    }
    #expect(labels == ["여행", "생활", "자동차", "생활"])
    #expect(layout.slots(from: 0, to: layout.height).map(\.y) == [0, 120, 240, 360])
    #expect(layout.height == 480)
    #expect(layout.offset(revealing: "생활/B.md", current: 0, viewport: 240) == nil)
    #expect(layout.offset(revealing: "생활/D.md", current: 0, viewport: 240) == 240)
    #expect(NoteListLayout(rows.sections).height == 384)
  }

  @Test func folderPathRowsKeepVirtualizedScrollPositions() {
    let notes = (0..<10_000).map {
      NoteSummary(path: "폴더/\($0).md", title: "", preview: "", modified: .distantPast)
    }
    let sections = [NoteSection(id: "오늘", notes: notes)]
    let expanded = NoteListLayout(sections, previewLines: 2, showsFolderPaths: true)
    let compact = NoteListLayout(sections, previewLines: 2, showsFolderPaths: false)
    #expect(expanded.rowHeight == 120)
    #expect(compact.rowHeight == 96)
    #expect(expanded.frame(of: "폴더/9999.md")?.y == expanded.height - expanded.rowHeight)
    #expect(expanded.slots(from: expanded.height - 600, to: expanded.height).count == 5)
    #expect(
      expanded.slots(from: expanded.height - 600, to: expanded.height).last?.id
        == "폴더/9999.md")
  }
}
