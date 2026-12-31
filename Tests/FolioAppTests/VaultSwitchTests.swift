import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class VaultSwitchTests: XCTestCase {
  private func wait(_ ready: () -> Bool, line: UInt = #line) async throws {
    for _ in 0..<200 where !ready() { try await Task.sleep(for: .milliseconds(25)) }
    XCTAssertTrue(ready(), line: line)
  }

  private func scenario(_ body: (Workspace, Vault, Vault) async throws -> Void) async throws {
    let domain = "FolioSwitch." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    func create(_ name: String) throws -> Vault {
      let root = base.appending(path: name)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      let vault = try Vault(root: root)
      try vault.createFolder("기록")
      try vault.createFolder("기록/일지")
      _ = try vault.create("기록/일지/오늘.md", text: "# \(name)\n\n#\(name)")
      _ = try vault.create("목록.md", text: "# \(name) 목록")
      return vault
    }
    let work = try create("회사")
    let home = try create("개인")
    await model.connect(work.root, preferred: "기록/일지/오늘.md")
    try await wait { !model.switching && !model.indexing && model.current == "기록/일지/오늘.md" }
    try await body(model, work, home)
  }

  func testSwitchSavesInOriginalVaultAndRestoresItsSelectionAndPins() async throws {
    try await scenario { model, work, home in
      let path = try XCTUnwrap(model.current)
      await model.selectScope(.folder("기록/일지"))
      model.togglePin(path)
      model.session?.edit("# 회사 변경\n\n#회사")
      await model.connect(home.root, preferred: path)
      try await wait { !model.switching && !model.indexing && model.current == path }
      XCTAssertEqual(try work.read(path).text, "# 회사 변경\n\n#회사")
      XCTAssertEqual(model.session?.text, "# 개인\n\n#개인")
      XCTAssertTrue(model.state.pins.isEmpty)
      XCTAssertEqual(model.filter, .all)
      await model.connect(work.root)
      try await wait { !model.switching && !model.indexing && model.current == path }
      XCTAssertEqual(model.session?.text, "# 회사 변경\n\n#회사")
      XCTAssertEqual(model.filter, .folder("기록/일지"))
      XCTAssertEqual(model.state.pins, [path])
    }
  }

  func testConflictingDraftPreventsSwitchOrClose() async throws {
    try await scenario { model, work, home in
      let path = try XCTUnwrap(model.current)
      let session = try XCTUnwrap(model.session)
      session.edit("# 내 변경")
      try Data("# 외부 변경".utf8).write(to: work.root.appending(path: path), options: .atomic)
      await model.connect(home.root)
      XCTAssertTrue(model.session === session)
      XCTAssertTrue(model.showComparison)
      await model.disconnect()
      XCTAssertTrue(model.session === session)
      XCTAssertEqual(session.text, "# 내 변경")
      XCTAssertEqual(try work.read(path).text, "# 외부 변경")
    }
  }

  func testIndependentTreesFiltersAndClosingTheActiveVault() async throws {
    try await scenario { model, work, home in
      XCTAssertEqual(model.folderTreeRows.map(\.path), ["기록"])
      let first = try XCTUnwrap(model.activeVault)
      XCTAssertFalse(model.state.tagsExpanded)
      model.toggleTags()
      model.toggleFolderExpansion("기록")
      await model.connect(home.root)
      try await wait { !model.switching && !model.indexing && model.current != nil }
      let second = try XCTUnwrap(model.activeVault)
      XCTAssertEqual(model.openVaults.map(\.id), [work.identifier, home.identifier])
      XCTAssertEqual(model.folderTreeRows.map(\.path), ["", "기록", "기록/일지", "", "기록"])
      XCTAssertEqual(model.folderTreeRows.map(\.depth), [0, 1, 2, 0, 1])
      XCTAssertEqual(Set(model.folderTreeRows.map(\.id)).count, 5)
      XCTAssertFalse(model.state.tagsExpanded)
      XCTAssertEqual(model.rows.tags.map(\.name), ["개인"])
      first.isExpanded = false
      XCTAssertEqual(model.folderTreeRows.map(\.path), ["", "", "기록"])
      XCTAssertTrue(model.activeVault === second)
      first.isExpanded = true
      await model.selectVault(first, folder: "기록/일지")
      try await wait { !model.switching && !model.indexing && model.current == "기록/일지/오늘.md" }
      XCTAssertEqual(model.filter, .folder("기록/일지"))
      XCTAssertTrue(model.state.tagsExpanded)
      XCTAssertEqual(model.rows.tags.map(\.name), ["회사"])
      let matches = try await model.browser?.search("개인", limit: 10, duringRefresh: false)
      XCTAssertEqual(matches, [])
      await model.connect(work.root)
      XCTAssertEqual(model.openVaults.count, 2)
      await model.disconnect(forget: true)
      try await wait { !model.switching && !model.indexing && model.current != nil }
      XCTAssertTrue(model.activeVault === second)
      XCTAssertEqual(model.folderTreeRows.map(\.path), ["기록"])
      XCTAssertFalse(model.state.tagsExpanded)
      XCTAssertNil(model.preferences.defaults.data(forKey: first.settingsKey))
      XCTAssertEqual(try work.read("목록.md").text, "# 회사 목록")
      await model.disconnect()
      XCTAssertTrue(model.openVaults.isEmpty)
      XCTAssertNil(model.session)
    }
  }

  func testInactiveFolderChangesAndClosingWithoutInterruptingTheEditor() async throws {
    try await scenario { model, work, home in
      let first = try XCTUnwrap(model.activeVault)
      await model.connect(home.root)
      try await wait { !model.switching && !model.indexing && model.current != nil }
      let session = try XCTUnwrap(model.session)
      try work.createFolder("프로젝트")
      _ = try work.create("프로젝트/계획.md", text: "# 계획")
      try await wait { first.folderCounts["프로젝트"] == 1 }
      XCTAssertFalse(model.snapshot.folders.contains("프로젝트"))
      session.edit("# 편집 중")
      await model.closeVault(first)
      XCTAssertTrue(model.session === session)
      XCTAssertEqual(model.openVaults.map(\.id), [home.identifier])
      XCTAssertEqual(model.session?.text, "# 편집 중")
      let saved = await model.flush()
      XCTAssertTrue(saved)
    }
  }

  func testRelaunchRestoresOnlyOpenVaultsAndTagDisclosure() async throws {
    try await scenario { model, work, home in
      let indexFolders = [work, home].map { NoteIndex.directory(for: $0) }
      guard indexFolders.allSatisfy({ !FileManager.default.fileExists(atPath: $0.path) })
      else { return XCTFail("Unexpected test index") }
      let initial = Workspace(preferences: model.preferences, support: model.support)
      let next = Workspace(preferences: model.preferences, support: model.support)
      let last = Workspace(preferences: model.preferences, support: model.support)
      defer {
        for item in [initial, next, last] { item.tearDown() }
        for directory in indexFolders { try? FileManager.default.removeItem(at: directory) }
      }
      model.tearDown()
      await initial.connect(work.root)
      try await wait { initial.current != nil && !initial.switching && !initial.indexing }
      initial.toggleTags()
      await initial.connect(home.root)
      try await wait { initial.current != nil && !initial.switching && !initial.indexing }
      await initial.connect(work.root)
      try await wait { initial.current != nil && !initial.switching && !initial.indexing }
      initial.tearDown()
      await next.restore()
      try await wait { next.current != nil && !next.switching && !next.indexing }
      XCTAssertEqual(next.openVaults.map(\.id), [work.identifier, home.identifier])
      XCTAssertTrue(next.state.tagsExpanded)
      XCTAssertEqual(next.vault?.identifier, work.identifier)
      try await wait { next.openVaults.last?.folders.contains("기록") == true }
      await next.disconnect()
      try await wait { next.current != nil && !next.switching && !next.indexing }
      next.tearDown()
      await last.restore()
      XCTAssertEqual(last.openVaults.map(\.id), [home.identifier])
      XCTAssertFalse(last.state.tagsExpanded)
    }
  }

  func testFolderButtonSwitchesVaultInWindowAndToastDoesNotTakeFocus() async throws {
    try await scenario { model, work, home in
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1240, height: 760),
        styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
      window.titlebarAppearsTransparent = true
      window.titleVisibility = .hidden
      window.contentMinSize = NSSize(width: 840, height: 540)
      let host = LibraryView.hostingView(for: model)
      window.contentView = host
      model.mainWindow = window
      window.orderBackOnBuiltInDisplay()
      defer {
        window.orderOut(nil)
        window.contentView = nil
      }
      @MainActor func capture(_ name: String) async throws {
        guard let root = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
        try await Task.sleep(for: .milliseconds(300))
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
          .write(to: URL(filePath: root).appending(path: name + ".png"))
      }
      @MainActor func buttons(in view: NSView) -> [FolderButton.Row] {
        if let row = view as? FolderButton.Row { return [row] }
        return view.subviews.flatMap { buttons(in: $0) }
      }
      model.toggleFolderExpansion("기록")
      _ = try work.create("기록/업무 메모.md", text: "# 업무 메모\n\n[문서](자료.pdf) ![[첨부.png]]\n\n#출시 #회의")
      try work.createWebPage("기록/보고서.html", html: "<h1>보고서</h1>")
      model.refresh()
      try await wait { model.snapshot.notes.count == 4 && !model.indexing }
      await model.connect(home.root)
      try await wait {
        !model.indexing && !model.switching && model.current != nil && buttons(in: host).count == 3
      }
      let firstFolder = try XCTUnwrap(
        buttons(in: host).filter { $0.title == "기록" }.max {
          $0.convert($0.bounds, to: nil).midY < $1.convert($1.bounds, to: nil).midY
        })
      firstFolder.performClick(nil)
      try await wait {
        model.vault?.identifier == work.identifier && model.filter == .folder("기록")
          && !model.indexing && !model.switching && model.current != nil
      }
      let responder = window.firstResponder
      model.perform(.pin)
      XCTAssertNotNil(model.successToast.message)
      try await capture("Vaults-Pinned")
      XCTAssertTrue(responder === window.firstResponder)
      model.toggleTags()
      window.appearance = NSAppearance(named: .darkAqua)
      model.perform(.pin)
      try await capture("Vaults-Unpinned")
      model.preferences.showSuccessMessages = false
      try await wait { model.successToast.message == nil }
      window.setContentSize(NSSize(width: 840, height: 540))
      model.preferences.listWidth = 230
      try await capture("Vaults-Narrow")
      XCTAssertEqual(host.bounds.size, NSSize(width: 840, height: 540))
    }
  }

  func testMoveAndToastUndoFollowEditedNoteHistoryAndFolderSettings() async throws {
    try await scenario { model, work, _ in
      let item = try XCTUnwrap(model.activeVault)
      let path = try XCTUnwrap(model.current)
      let moved = "보관/기록/일지/오늘.md"
      try work.createFolder("보관")
      await model.selectScope(.folder("기록/일지"))
      model.togglePin(path)
      let icon = FolderAppearance(symbol: "book", colorID: "파랑")
      model.setAppearance(icon, for: "기록/일지", in: item)
      var options = LibraryOptions()
      options.sort = .title
      model.setLibraryOptions(options)
      model.session?.edit("# 회사 수정")
      await model.moveItem(in: item, path: "기록", toFolder: "보관")
      XCTAssertNil(model.notice)
      XCTAssertEqual(model.current, moved)
      XCTAssertEqual(model.session?.text, "# 회사 수정")
      XCTAssertEqual(model.state.lastNote, moved)
      XCTAssertEqual(model.state.recent.first, moved)
      XCTAssertEqual(model.state.pins, [moved])
      XCTAssertEqual(model.filter, .folder("보관/기록/일지"))
      XCTAssertEqual(model.state.options(for: model.filter), options)
      XCTAssertEqual(model.state.appearances, ["보관/기록/일지": icon])
      XCTAssertTrue(model.state.expandedFolders.isSuperset(of: ["보관", "보관/기록"]))
      XCTAssertEqual(try work.read(moved).text, "# 회사 수정")
      XCTAssertEqual(try model.history.entries(vault: work, path: moved).count, 1)
      let undo = try XCTUnwrap(model.successToast.undo)
      undo()
      try await wait { model.current == path && !model.indexing && !model.switching }
      XCTAssertNil(model.successToast.undo)
      XCTAssertNil(item.lastMove)
      XCTAssertEqual(model.state.appearances, ["기록/일지": icon])
      XCTAssertEqual(model.state.pins, [path])
      XCTAssertEqual(model.filter, .folder("기록/일지"))
      XCTAssertEqual(model.state.options(for: model.filter), options)
      XCTAssertEqual(try work.read(path).text, "# 회사 수정")
      XCTAssertEqual(try model.history.entries(vault: work, path: path).count, 1)
      XCTAssertEqual(model.rows.all[path]?.title, "회사 수정")
      XCTAssertNil(model.rows.all[moved])
    }
  }

  func testRenameFileAndTitleAreSeparateAndStaleTitleDoesNotOverwriteDisk() async throws {
    try await scenario { model, work, _ in
      let item = try XCTUnwrap(model.activeVault)
      let note = try XCTUnwrap(model.rows.all["기록/일지/오늘.md"])
      await model.changeTitle(of: note, to: "회의 결과", in: item)
      XCTAssertEqual(model.session?.text, "# 회의 결과\n\n#회사")
      XCTAssertEqual(model.current, note.path)
      XCTAssertEqual(try work.read(note.path).text, "# 회의 결과\n\n#회사")
      await model.changeTitle(of: note, to: "이전 제목으로 편집", in: item)
      XCTAssertNotNil(model.notice)
      XCTAssertEqual(try work.read(note.path).text, "# 회의 결과\n\n#회사")
      model.notice = nil
      await model.renameItem(in: item, path: note.path, name: "회의 파일")
      let renamed = "기록/일지/회의 파일.md"
      XCTAssertEqual(model.current, renamed)
      XCTAssertEqual(try work.read(renamed).text, "# 회의 결과\n\n#회사")
      XCTAssertNil(model.notice)
      XCTAssertEqual(try model.history.entries(vault: work, path: renamed).count, 1)
      await model.renameItem(in: item, path: "기록", name: "프로젝트")
      XCTAssertEqual(model.current, "프로젝트/일지/회의 파일.md")
      XCTAssertEqual(model.session?.text, "# 회의 결과\n\n#회사")
      await model.renameItem(in: item, path: "", name: "업무")
      XCTAssertEqual(model.name, "업무")
      XCTAssertEqual(model.vault?.root, work.root)
      await model.disconnect()
      await model.connect(work.root)
      XCTAssertEqual(model.name, "업무")
    }
  }

  func testUndoDoesNotReplaceNewFolderAndWorksWithoutToasts() async throws {
    try await scenario { model, work, _ in
      let item = try XCTUnwrap(model.activeVault)
      model.preferences.showSuccessMessages = false
      try work.createFolder("상위")
      await model.moveItem(in: item, path: "기록", toFolder: "상위")
      XCTAssertNil(model.successToast.message)
      XCTAssertNotNil(item.lastMove)
      try work.createFolder("기록")
      _ = try work.create("기록/추가.md", text: "# 새 파일")
      await model.undoMove(in: item)
      XCTAssertNotNil(model.notice)
      XCTAssertEqual(try work.read("기록/추가.md").text, "# 새 파일")
      XCTAssertEqual(try work.read("상위/기록/일지/오늘.md").text, "# 회사\n\n#회사")
      XCTAssertEqual(model.current, "상위/기록/일지/오늘.md")
      XCTAssertNotNil(item.lastMove)
      model.notice = nil
      _ = try work.move("기록", to: "새 폴더")
      await model.undoMove(in: item)
      XCTAssertNil(model.notice)
      XCTAssertEqual(model.current, "기록/일지/오늘.md")
      XCTAssertNil(model.successToast.message)
    }
  }

  func testMoveInInactiveVaultAndSamePathsDoNotCrossVaultBoundaries() async throws {
    try await scenario { model, work, home in
      let first = try XCTUnwrap(model.activeVault)
      await model.connect(home.root, preferred: "기록/일지/오늘.md")
      try await wait { model.current != nil && !model.switching && !model.indexing }
      let session = try XCTUnwrap(model.session)
      await model.renameItem(in: first, path: "기록", name: "업무 기록")
      XCTAssertTrue(first.folders.contains("업무 기록/일지"))
      XCTAssertFalse(first.folders.contains("기록/일지"))
      XCTAssertEqual(first.folderCounts["업무 기록/일지"], 1)
      XCTAssertTrue(model.session === session)
      XCTAssertEqual(model.current, "기록/일지/오늘.md")
      XCTAssertEqual(try work.read("업무 기록/일지/오늘.md").text, "# 회사\n\n#회사")
      XCTAssertEqual(try home.read("기록/일지/오늘.md").text, "# 개인\n\n#개인")
      await model.undoMove(in: first)
      XCTAssertEqual(try work.read("기록/일지/오늘.md").text, "# 회사\n\n#회사")
    }
  }

  func testSidebarReordersSiblingsWithoutMovingFiles() async throws {
    try await scenario { model, work, _ in
      let item = try XCTUnwrap(model.activeVault)
      model.preferences.showFolders = true
      try work.createFolder("자료")
      try work.createFolder("기록/회의")
      model.refresh()
      try await wait { !model.indexing && model.snapshot.folders.contains("기록/회의") }
      if !item.settings.expandedFolders.contains("기록") {
        model.toggleFolderExpansion("기록", in: item)
      }
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1200, height: 720),
        styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
      window.appearance = NSAppearance(named: .aqua)
      let host = NSHostingView(rootView: LibraryView(model: model))
      window.contentView = host
      window.orderBackOnBuiltInDisplay()
      defer {
        window.orderOut(nil)
        window.contentView = nil
      }
      @MainActor func button(_ path: String, in view: NSView) -> FolderButton.Row? {
        if let row = view as? FolderButton.Row, row.path == path { return row }
        for child in view.subviews {
          if let row = button(path, in: child) { return row }
        }
        return nil
      }
      let drag = LocalDrag()
      defer { drag.draggingPasteboard.releaseGlobally() }
      drag.draggingDestinationWindow = window
      @MainActor func drop(_ source: String, on target: String, above: Bool) async throws {
        try await wait { button(target, in: host) != nil }
        let row = try XCTUnwrap(button(target, in: host))
        drag.draggingSource = FolderDragSource(model: model, item: item, path: source)
        let y = above == row.isFlipped ? row.bounds.minY + 3 : row.bounds.maxY - 3
        drag.draggingLocation = row.convert(NSPoint(x: row.bounds.midX, y: y), to: nil)
        XCTAssertEqual(row.draggingEntered(drag), .move)
        if let root = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
          let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
          host.cacheDisplay(in: host.bounds, to: bitmap)
          try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            .write(to: URL(filePath: root).appending(path: "FolderOrder-\(above).png"))
        }
        XCTAssertTrue(row.performDragOperation(drag))
      }
      try await drop("기록", on: "자료", above: false)
      let expected = ["자료", "기록", "기록/일지", "기록/회의"]
      XCTAssertEqual(model.folderTreeRows.map(\.path), expected)

      window.appearance = NSAppearance(named: .darkAqua)
      try await Task.sleep(for: .milliseconds(200))
      try await drop("기록/회의", on: "기록/일지", above: true)
      XCTAssertEqual(model.folderTreeRows.map(\.path), ["자료", "기록", "기록/회의", "기록/일지"])
      let reopened = try OpenVault(
        url: work.root, history: model.history, defaults: model.preferences.defaults, isolated: true
      )
      XCTAssertEqual(reopened.settings.folderOrder[""], ["자료", "기록"])
      XCTAssertEqual(reopened.settings.folderOrder["기록"], ["기록/회의", "기록/일지"])
      XCTAssertEqual(model.current, "기록/일지/오늘.md")
      XCTAssertEqual(try work.read("기록/일지/오늘.md").text, "# 회사\n\n#회사")
      await model.renameItem(in: item, path: "기록", name: "내 기록")
      XCTAssertEqual(model.folderTreeRows.map(\.path), ["자료", "내 기록", "내 기록/회의", "내 기록/일지"])
    }
  }

  func testDraggingNestedFolderToRootRowEdgesAndUndo() async throws {
    try await scenario { model, work, _ in
      let item = try XCTUnwrap(model.activeVault)
      model.preferences.showFolders = true
      try work.createFolder("자료")
      try work.createFolder("기록/회의")
      _ = try work.create("기록/회의/내용.md", text: "# 원본")
      model.refresh()
      try await wait { !model.indexing && model.snapshot.folders.contains("기록/회의") }
      item.settings.expandedFolders.insert("기록")
      item.settings.folderOrder[""] = ["자료", "기록"]
      item.settings.folderOrder["기록"] = ["기록/회의", "기록/일지"]
      item.persist(in: model.preferences.defaults)
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1200, height: 720),
        styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
      let host = NSHostingView(rootView: LibraryView(model: model))
      window.contentView = host
      window.orderBackOnBuiltInDisplay()
      defer {
        window.orderOut(nil)
        window.contentView = nil
      }
      @MainActor func find(_ path: String, in view: NSView) -> FolderButton.Row? {
        if let row = view as? FolderButton.Row, row.path == path { return row }
        for child in view.subviews {
          if let result = find(path, in: child) { return result }
        }
        return nil
      }
      let drag = LocalDrag()
      defer { drag.draggingPasteboard.releaseGlobally() }
      drag.draggingDestinationWindow = window
      @MainActor func drop(_ source: String, on target: String, above: Bool) async throws {
        try await wait { find(target, in: host) != nil }
        let row = try XCTUnwrap(find(target, in: host))
        drag.draggingSource = FolderDragSource(model: model, item: item, path: source)
        let y = above == row.isFlipped ? row.bounds.minY + 3 : row.bounds.maxY - 3
        drag.draggingLocation = row.convert(NSPoint(x: row.bounds.midX, y: y), to: nil)
        XCTAssertEqual(row.draggingEntered(drag), .move)
        XCTAssertTrue(row.performDragOperation(drag))
      }
      try await drop("기록/회의", on: "자료", above: true)
      try await wait { item.folders.contains("회의") && !model.switching }
      XCTAssertEqual(Array(model.folderTreeRows.map(\.path).prefix(3)), ["회의", "자료", "기록"])
      XCTAssertEqual(item.settings.folderOrder[""], ["회의", "자료", "기록"])
      XCTAssertEqual(try work.read("회의/내용.md").text, "# 원본")
      await model.undoMove(in: item)
      try await wait { item.folders.contains("기록/회의") && !model.switching }
      XCTAssertEqual(item.settings.folderOrder[""], ["자료", "기록"])
      XCTAssertEqual(item.settings.folderOrder["기록"], ["기록/회의", "기록/일지"])
      XCTAssertEqual(try work.read("기록/회의/내용.md").text, "# 원본")

      try await drop("기록/회의", on: "기록", above: false)
      try await wait { item.folders.contains("회의") && !model.switching }
      XCTAssertEqual(
        Array(model.folderTreeRows.map(\.path).filter { !$0.contains("/") }), ["자료", "기록", "회의"])
      item.settings.folderOrder[""] = ["기록", "회의", "자료"]
      item.persist(in: model.preferences.defaults)
      await model.undoMove(in: item)
      try await wait { item.folders.contains("기록/회의") && !model.switching }
      XCTAssertEqual(item.settings.folderOrder[""], ["기록", "자료"])
      XCTAssertEqual(try work.read("기록/회의/내용.md").text, "# 원본")

      try work.createFolder("회의")
      _ = try work.create("회의/다른.md", text: "# 기존")
      model.refresh()
      try await wait { !model.indexing && item.folders.contains("회의") }
      let previous = item.settings.folderOrder
      try await drop("기록/회의", on: "자료", above: true)
      try await wait { model.notice != nil && !model.switching }
      XCTAssertEqual(item.settings.folderOrder, previous)
      XCTAssertEqual(try work.read("기록/회의/내용.md").text, "# 원본")
      XCTAssertEqual(try work.read("회의/다른.md").text, "# 기존")
    }
  }

  func testNativeFolderDropAndRootUndoFromTheSidebar() async throws {
    try await scenario { model, work, home in
      let item = try XCTUnwrap(model.activeVault)
      try work.createFolder("자료")
      model.refresh()
      try await wait { !model.indexing && model.snapshot.folders.contains("자료") }
      await model.connect(home.root)
      try await wait { !model.indexing && !model.switching && model.current != nil }
      let other = try XCTUnwrap(model.activeVault)
      await model.selectVault(item)
      try await wait { !model.indexing && !model.switching && model.current != nil }
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1200, height: 720),
        styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
      window.titlebarAppearsTransparent = true
      window.titleVisibility = .hidden
      let host = NSHostingView(rootView: LibraryView(model: model))
      window.contentView = host
      window.orderBackOnBuiltInDisplay()
      defer {
        window.orderOut(nil)
        window.contentView = nil
      }
      @MainActor func targets(in view: NSView) -> [NSView] {
        let here =
          view.registeredDraggedTypes.contains(FolderDragSource.pasteboardType) ? [view] : []
        return here + view.subviews.flatMap { targets(in: $0) }
      }
      try await wait { targets(in: host).compactMap { $0 as? FolderButton.Row }.count == 3 }
      let receivers = targets(in: host)
      let buttons = receivers.compactMap { $0 as? FolderButton.Row }
      let destination = try XCTUnwrap(buttons.first { $0.path == "자료" })
      let drag = LocalDrag()
      defer { drag.draggingPasteboard.releaseGlobally() }
      drag.draggingDestinationWindow = window
      drag.draggingLocation = destination.convert(
        NSPoint(x: destination.bounds.midX, y: destination.bounds.midY), to: nil)
      XCTAssertEqual(destination.draggingEntered(drag), [])
      drag.draggingSource = FolderDragSource(model: model, item: other, path: "기록")
      XCTAssertEqual(destination.draggingEntered(drag), [])
      XCTAssertFalse(destination.performDragOperation(drag))
      drag.draggingSource = FolderDragSource(model: model, item: item, path: "기록")
      XCTAssertEqual(destination.draggingEntered(drag), .move)
      XCTAssertTrue(destination.performDragOperation(drag))
      try await wait { model.current == "자료/기록/일지/오늘.md" && !model.switching && !model.indexing }
      XCTAssertNotNil(model.successToast.undo)
      if let root = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
        try await Task.sleep(for: .milliseconds(300))
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
          .write(to: URL(filePath: root).appending(path: "Vaults-Move.png"))
      }
      drag.draggingSource = FolderDragSource(model: model, item: item, path: "자료/기록")
      let roots = targets(in: host).filter {
        !($0 is FolderButton.Row) && $0.draggingEntered(drag) == .move
      }
      XCTAssertEqual(roots.count, 2)
      let root = try XCTUnwrap(roots.first)
      XCTAssertTrue(root.performDragOperation(drag))
      try await wait { model.current == "기록/일지/오늘.md" && !model.switching && !model.indexing }
      XCTAssertEqual(try work.read("기록/일지/오늘.md").text, "# 회사\n\n#회사")
      XCTAssertEqual(try home.read("기록/일지/오늘.md").text, "# 개인\n\n#개인")
    }
  }
}

@MainActor final class LocalDrag: NSObject, NSDraggingInfo {
  var draggingSource: Any?
  var draggingDestinationWindow: NSWindow?
  var draggingSourceOperationMask: NSDragOperation = .move
  var draggingLocation: NSPoint = .zero
  var draggedImageLocation: NSPoint = .zero
  nonisolated var draggedImage: NSImage? { nil }
  var draggingPasteboard = NSPasteboard.withUniqueName()
  var draggingSequenceNumber = 1
  var draggingFormation: NSDraggingFormation = .none
  var animatesToDestination = false
  var numberOfValidItemsForDrop = 1
  var springLoadingHighlight: NSSpringLoadingHighlight = .none
  func resetSpringLoading() {}
  func slideDraggedImage(to screenPoint: NSPoint) {}
  func enumerateDraggingItems(
    options enumOpts: NSDraggingItemEnumerationOptions = [], for view: NSView?,
    classes classArray: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
    using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
  ) {}
}
