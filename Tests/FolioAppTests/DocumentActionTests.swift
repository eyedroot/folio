import AppKit
import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class DocumentActionTests: XCTestCase {
  private var model: Workspace!
  private var window: NSWindow!
  private var directory: URL!
  private var trash: URL!
  private var vault: Vault!
  private var domain = ""
  private let first = "개인/첫째.md"
  private let second = "업무/둘째.md"
  private let third = "셋째.md"
  private let folder = "보관"
  private let text = "---\r\ntopic: test\r\n---\r\n# 첫째\r\n\r\n원문\r\n"
  override func setUp() async throws {
    _ = NSApplication.shared
    domain = "FolioNoteActions-" + UUID().uuidString
    directory = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = directory.appending(path: "보관함")
    let bin = directory.appending(path: "Bin")
    trash = bin
    for folder in [root, bin] {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    model = Workspace(
      preferences: Preferences(defaults: defaults), support: directory, isolated: true)
    vault = try Vault(root: root, history: model.history)
    for name in ["개인", "업무", folder] { try vault.createFolder(name) }
    _ = try vault.create(first, text: text)
    _ = try vault.create(second, text: "# 둘째\n\n#업무")
    _ = try vault.create(third, text: "# 셋째\n\n#개인")
    _ = try vault.addAttachment("업무/기록.csv", data: Data("name,value\n책,2".utf8))
    model.trashFile = { vault, file in
      try vault.trash(file) { url in
        let destination = bin.appending(path: UUID().uuidString + "-" + url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
      }
    }
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.appearance = NSAppearance(named: .aqua)
    model.mainWindow = window
    model.preferences.showFolders = true
    window.contentView = LibraryView.hostingView(for: model)
    window.orderBackOnBuiltInDisplay()
    await model.connect(root, preferred: first)
    try await wait {
      self.model.current == self.first && !self.model.indexing && !self.model.switching
    }
    model.setLibraryOptions(
      LibraryOptions(layout: .list, sort: .title, ascending: true, grouping: .off))
    try await Task.sleep(for: .milliseconds(150))
  }

  override func tearDown() async throws {
    window?.orderOut(nil)
    window?.contentView = nil
    model?.tearDown()
    UserDefaults(suiteName: domain)?.removePersistentDomain(forName: domain)
    if let directory { try? FileManager.default.removeItem(at: directory) }
  }

  private func wait(_ test: () -> Bool, line: UInt = #line) async throws {
    for _ in 0..<200 where !test() { try await Task.sleep(for: .milliseconds(20)) }
    XCTAssertTrue(test(), model.notice ?? "", line: line)
  }

  private func capture(_ name: String) async throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    try await Task.sleep(for: .milliseconds(350))
    let view = try XCTUnwrap(window.contentView)
    view.layoutSubtreeIfNeeded()
    let image = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: image)
    try XCTUnwrap(image.representation(using: .png, properties: [:])).write(
      to: URL(filePath: output).appending(path: name + ".png"))
  }

  private func views<T: NSView>(_ type: T.Type) -> [T] {
    func find(_ v: NSView) -> [T] {
      if let item = v as? T { return [item] }
      return v.subviews.flatMap(find)
    }
    return window.contentView.map(find) ?? []
  }

  private func selectRow(_ path: String, modifiers: NSEvent.ModifierFlags = []) async throws {
    window.contentView?.layoutSubtreeIfNeeded()
    let row = try XCTUnwrap(views(NoteRowInput.Row.self).first { $0.path == path }, path)
    let center = row.convert(NSPoint(x: row.bounds.midX, y: row.bounds.midY), to: nil)
    XCTAssertIdentical(window.contentView?.hitTest(center), row)
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      let e = try XCTUnwrap(
        NSEvent.mouseEvent(
          with: type, location: center, modifierFlags: modifiers,
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
      window.sendEvent(e)
      try await Task.sleep(for: .milliseconds(40))
    }
  }

  func testOptionCommandAndShiftClickAcrossNotesThenMoveAndUndoAsOneGroup() async throws {
    let item = try XCTUnwrap(model.activeVault)
    model.togglePin(first, announces: false)
    let draft = text + "\r\n편집한 내용"
    model.session?.edit(draft)
    try await Task.sleep(for: .milliseconds(250))
    try await selectRow(second, modifiers: [.option, .command])
    XCTAssertEqual(model.listSelection.paths, [first, second])
    XCTAssertEqual(model.selectedDocuments(clicked: third).map(\.path), [third])
    XCTAssertEqual(Set(model.selectedDocuments(clicked: second).map(\.path)), [first, second])
    try await capture("Selection-List")
    let files = model.selectedDocuments(clicked: first)
    let target = try XCTUnwrap(views(FolderButton.Row.self).first { $0.path == folder })
    let drag = LocalDrag()
    defer { drag.draggingPasteboard.releaseGlobally() }
    drag.draggingDestinationWindow = window
    drag.draggingSource = FolderDragSource(model: model, item: item, path: first, files: files)
    XCTAssertEqual(target.draggingEntered(drag), .move)
    XCTAssertTrue(target.performDragOperation(drag))
    try await wait { item.latestUndo != nil && !self.model.switching }
    XCTAssertNil(model.notice)
    XCTAssertEqual(model.current, "보관/첫째.md")
    XCTAssertEqual(try vault.read("보관/첫째.md").text, draft)
    XCTAssertEqual(try vault.read("보관/둘째.md").text, "# 둘째\n\n#업무")
    XCTAssertEqual(model.state.pins, ["보관/첫째.md"])
    XCTAssertNotNil(model.successToast.undo)
    try await capture("Selection-Move")
    let undo = try XCTUnwrap(model.successToast.undo)
    undo()
    try await wait { self.model.current == self.first && !self.model.switching }
    XCTAssertEqual(try vault.read(first).text, draft)
    XCTAssertEqual(try vault.read(second).text, "# 둘째\n\n#업무")
    XCTAssertEqual(model.state.pins, [first])
    XCTAssertEqual(try model.history.entries(vault: vault, path: first).count, 1)
    XCTAssertNil(item.latestUndo)
    try await Task.sleep(for: .milliseconds(150))
    let last = try XCTUnwrap(model.listOrder.last)
    try await selectRow(first)
    try await selectRow(last, modifiers: .shift)
    XCTAssertEqual(Set(model.selectedDocuments().map(\.path)), Set(model.listOrder))
    window.appearance = NSAppearance(named: .darkAqua)
    window.setContentSize(NSSize(width: 840, height: 540))
    try await capture("Selection-Narrow")
  }

  func testDeleteAndRestoreWithShortcutLeavesUnselectedFilesAndOriginalHistoryUntouched()
    async throws
  {
    let item = try XCTUnwrap(model.activeVault)
    let original = try vault.read(first)
    model.togglePin(first, announces: false)
    model.session?.edit(text + "변경")
    model.clickInList(second, modifiers: [.option, .command])
    XCTAssertEqual(FolioAction.trash.standard.display, "⌘⌫")
    let event = try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: "\u{7f}",
        charactersIgnoringModifiers: "\u{7f}", isARepeat: false, keyCode: 51))
    XCTAssertEqual(model.preferences.action(for: try XCTUnwrap(Shortcut(event: event))), .trash)
    XCTAssertTrue(model.canTrashSelection)
    model.perform(.trash)
    try await wait { item.latestUndo != nil && !self.model.switching }
    XCTAssertEqual(model.listOrder.count, 2)
    XCTAssertFalse(model.state.pins.contains(first))
    XCTAssertFalse(model.state.recent.contains(first))
    XCTAssertFalse([first, second].contains(model.current ?? ""))
    XCTAssertThrowsError(try vault.read(first))
    XCTAssertThrowsError(try vault.read(second))
    XCTAssertEqual(try vault.read(third).text, "# 셋째\n\n#개인")
    XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: trash.path).count, 2)
    try await capture("Selection-Trash")
    let undo = try XCTUnwrap(model.successToast.undo)
    undo()
    try await wait {
      self.model.current == self.first && item.latestUndo == nil && !self.model.switching
    }
    XCTAssertEqual(try vault.read(first).text, text + "변경")
    XCTAssertEqual(model.state.pins, [first])
    XCTAssertEqual(Set(model.selectedDocuments().map(\.path)), [first, second])
    let history = try model.history.entries(vault: vault, path: first)
    XCTAssertEqual(try model.history.text(for: XCTUnwrap(history.first)), original.text)
    XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: trash.path).isEmpty)
    undo()
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertEqual(try vault.read(first).text, text + "변경")
  }

  func testUndoFollowsTheOrderOfDocumentAndFolderChanges() async throws {
    let item = try XCTUnwrap(model.activeVault)
    await model.changeDocuments(model.selectedDocuments(clicked: second), in: item, movingTo: nil)
    let undoTrash = try XCTUnwrap(model.successToast.undo)
    await model.moveItem(in: item, path: "업무", toFolder: folder)
    try await wait { !self.model.indexing && self.model.snapshot.folders.contains("보관/업무") }
    undoTrash()
    try await Task.sleep(for: .milliseconds(120))
    XCTAssertNil(model.notice, "A previous message must not undo a different action.")
    let key = try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: "z",
        charactersIgnoringModifiers: "z", isARepeat: false, keyCode: 6))
    XCTAssertTrue(model.handleListCommand(key))
    try await wait {
      !self.model.switching && !self.model.indexing && self.model.snapshot.folders.contains("업무")
    }
    XCTAssertThrowsError(try vault.read(second))
    XCTAssertTrue(model.handleListCommand(key))
    try await wait { !self.model.switching && self.model.rows.all[self.second] != nil }
    XCTAssertEqual(try vault.read(second).text, "# 둘째\n\n#업무")
    XCTAssertFalse(model.handleListCommand(key))
  }

  func testInactiveRowAndDisabledToastKeepCurrentDocumentAndUndoAvailable() async throws {
    let item = try XCTUnwrap(model.activeVault)
    model.preferences.showSuccessMessages = false
    model.clickInList(third, modifiers: [.option, .command])
    let paths = model.selectedDocuments(clicked: second)
    await model.changeDocuments(paths, in: item, movingTo: nil)
    XCTAssertNil(model.successToast.undo)
    XCTAssertNil(model.successToast.message)
    XCTAssertEqual(model.current, first)
    XCTAssertNotNil(item.latestUndo)
    XCTAssertEqual(try vault.read(first).text, text)
    XCTAssertThrowsError(try vault.read(second))
    _ = try vault.create(second, text: "replacement")
    await model.undoMove(in: item)
    XCTAssertNotNil(model.notice)
    XCTAssertEqual(try vault.read(second).text, "replacement")
    XCTAssertNotNil(item.latestUndo)
    _ = try vault.move(second, to: "보관/replacement.md")
    model.notice = nil
    await model.undoMove(in: item)
    XCTAssertNil(model.notice)
    XCTAssertNil(item.latestUndo)
    XCTAssertEqual(try vault.read(second).text, "# 둘째\n\n#업무")
  }

  func testCollisionAndConflictLeaveEverySourceInPlace() async throws {
    let item = try XCTUnwrap(model.activeVault)
    model.clickInList(second, modifiers: [.option, .command])
    _ = try vault.create("보관/둘째.md", text: "기존 문서")
    await model.changeDocuments(model.selectedDocuments(), in: item, movingTo: folder)
    XCTAssertNotNil(model.notice)
    XCTAssertNil(item.latestUndo)
    XCTAssertEqual(try vault.read(first).text, text)
    XCTAssertEqual(try vault.read(second).text, "# 둘째\n\n#업무")
    XCTAssertEqual(try vault.read("보관/둘째.md").text, "기존 문서")
    model.notice = nil
    _ = try vault.save(second, text: "다른 앱", expectedVersion: vault.read(second).version)
    await model.changeDocuments(model.selectedDocuments(), in: item, movingTo: nil)
    XCTAssertNotNil(model.notice)
    XCTAssertNil(item.latestUndo)
    XCTAssertEqual(try vault.read(first).text, text)
    XCTAssertEqual(try vault.read(second).text, "다른 앱")
    XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: trash.path).isEmpty)
  }

  func testOpeningAnotherNoteCannotDeleteThePreviousNoteAndDroppingOnRootRestores() async throws {
    let item = try XCTUnwrap(model.activeVault)
    model.selectFromList(second)
    XCTAssertFalse(model.canTrashSelection)
    model.perform(.trash)
    try await wait { self.model.current == self.second && !self.model.switching }
    XCTAssertEqual(try vault.read(first).text, text)
    XCTAssertNil(item.latestUndo)
    let selected = model.selectedDocuments()
    XCTAssertEqual(selected.map(\.path), [second])
    let drag = LocalDrag()
    defer { drag.draggingPasteboard.releaseGlobally() }
    drag.draggingSource = FolderDragSource(model: model, item: item, path: second, files: selected)
    XCTAssertNil(FolderDrop.source(drag, model: model, item: item, destination: "업무"))
    XCTAssertTrue(FolderDrop.perform(drag, model: model, item: item, destination: ""))
    try await wait { self.model.current == "둘째.md" && !self.model.switching }
    XCTAssertEqual(try vault.read("둘째.md").text, "# 둘째\n\n#업무")
    await model.undoMove(in: item)
    XCTAssertEqual(try vault.read(second).text, "# 둘째\n\n#업무")
    XCTAssertEqual(model.current, second)
  }

  func testGroupTrashFailureRollsBackEarlierFilesAndKeepsTheirHistory() async throws {
    let item = try XCTUnwrap(model.activeVault)
    let files = try [first, second].map { try XCTUnwrap(model.rows.all[$0]) }
    let bin = try XCTUnwrap(trash)
    let failAt = second
    model.session?.edit(text + "수정")
    model.trashFile = { vault, file in
      if file.path == failAt { throw VaultError.permissionDenied }
      return try vault.trash(file) { url in
        let destination = bin.appending(path: url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
      }
    }
    await model.changeDocuments(files, in: item, movingTo: nil)
    XCTAssertNotNil(model.notice)
    XCTAssertNil(item.latestUndo)
    XCTAssertEqual(try vault.read(first).text, text + "수정")
    XCTAssertEqual(try vault.read(second).text, "# 둘째\n\n#업무")
    let history = try model.history.entries(vault: vault, path: first)
    XCTAssertEqual(try model.history.text(for: XCTUnwrap(history.first)), text)
    XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: bin.path).isEmpty)
  }

  func testUndoMovePreservesTheCurrentEditAndFollowsSubsequentSaves() async throws {
    let item = try XCTUnwrap(model.activeVault)
    await model.changeDocuments(model.selectedDocuments(), in: item, movingTo: folder)
    XCTAssertEqual(model.current, "보관/첫째.md")
    await model.renameItem(in: item, path: "보관/첫째.md", name: "새 이름")
    try await wait { self.model.current == "보관/새 이름.md" && !self.model.indexing }
    model.session?.edit(text + "첫 수정")
    let saved = await model.flush()
    XCTAssertTrue(saved)
    model.session?.edit(text + "두 번째 수정")
    await model.undoMove(in: item)
    XCTAssertNil(model.notice)
    XCTAssertEqual(try vault.read("보관/첫째.md").text, text + "두 번째 수정")
    try await wait { !self.model.indexing }
    await model.undoMove(in: item)
    XCTAssertNil(model.notice)
    XCTAssertEqual(try vault.read(first).text, text + "두 번째 수정")
    XCTAssertFalse(try model.history.entries(vault: vault, path: first).isEmpty)
    XCTAssertNil(item.latestUndo)
  }

  func testUndoMoveRejectsAReplacementEvenWithTheSameNameAndContent() async throws {
    let item = try XCTUnwrap(model.activeVault)
    let path = "보관/둘째.md"
    await model.changeDocuments(
      model.selectedDocuments(clicked: second), in: item, movingTo: folder)
    let moved = try vault.read(path)
    _ = try vault.move(path, to: "새 파일.md")
    _ = try vault.create(path, text: moved.text)
    await model.undoMove(in: item)
    XCTAssertNotNil(model.notice)
    XCTAssertThrowsError(try vault.read(second))
    XCTAssertEqual(try vault.read(path).text, moved.text)
    XCTAssertNotNil(item.latestUndo)
  }

  func testMixedFilesAllRemovedThenRestoredWithoutToasts() async throws {
    let item = try XCTUnwrap(model.activeVault)
    model.preferences.showSuccessMessages = false
    model.selectAllInList()
    XCTAssertEqual(model.selectedDocuments().count, 4)
    await model.changeDocuments(model.selectedDocuments(), in: item, movingTo: nil)
    XCTAssertNil(model.current)
    XCTAssertFalse(model.session?.isOpen == true)
    XCTAssertTrue(model.rows.sections.isEmpty)
    await model.undoMove(in: item)
    XCTAssertEqual(model.current, first)
    XCTAssertEqual(model.listOrder.count, 4)
    XCTAssertEqual(try vault.readTextDocument("업무/기록.csv"), "name,value\n책,2")
  }

  func testLockedSecondDocumentRollsBackAndFocusModeEscDoesNotEatMarkedText() async throws {
    let item = try XCTUnwrap(model.activeVault)
    let files = try [first, second].map { try XCTUnwrap(model.rows.all[$0]) }
    let lock = try vault.acquireEditLock(second)
    await model.changeDocuments(files, in: item, movingTo: folder)
    withExtendedLifetime(lock) {}
    XCTAssertNotNil(model.notice)
    XCTAssertEqual(try vault.read(first).text, text)
    XCTAssertThrowsError(try vault.read("보관/첫째.md"))
    XCTAssertFalse(model.state.pins.contains("보관/첫째.md"))
    XCTAssertNil(item.latestUndo)
    model.notice = nil
    model.setMode(.visual)
    model.focusMode = true
    try await Task.sleep(for: .milliseconds(300))
    let input = try XCTUnwrap(views(RichNativeView.self).first { $0.string == "원문" })
    XCTAssertTrue(window.makeFirstResponder(input))
    input.setMarkedText(
      "가", selectedRange: NSRange(location: 1, length: 0), replacementRange: input.selectedRange())
    XCTAssertFalse(model.exitFocusModeIfPossible())
    XCTAssertTrue(input.hasMarkedText())
    input.unmarkText()
    XCTAssertTrue(model.exitFocusModeIfPossible())
    XCTAssertFalse(model.focusMode)
    XCTAssertFalse(model.canTrashSelection)
    XCTAssertFalse(model.listAcceptsCommands)
  }

  func testShortcutTipsStayWithinTheWindowAboveFootersAndBelowToolbarButtons() {
    for size in [CGSize(width: 840, height: 540), CGSize(width: 1260, height: 820)] {
      let label = CGSize(width: 219, height: 26)
      let viewport = CGRect(origin: .zero, size: size)
      for x in [8.0, size.width / 2, size.width - 42] {
        for y in [8.0, size.height - 40] {
          let control = CGRect(x: x, y: y, width: 34, height: 32)
          let origin = ShortcutTipLayout.origin(for: control, label: label, window: size)
          let frame = CGRect(origin: origin, size: label)
          XCTAssertTrue(viewport.contains(frame))
          XCTAssertFalse(frame.intersects(control))
          if y < size.height / 2 {
            XCTAssertGreaterThan(frame.minY, control.maxY)
          } else {
            XCTAssertLessThan(frame.maxY, control.minY)
          }
        }
      }
    }
  }
}
