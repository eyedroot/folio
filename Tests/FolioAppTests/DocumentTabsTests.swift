import FolioCore
import Foundation
import XCTest

@testable import FolioApp

@MainActor final class DocumentTabsTests: XCTestCase {
  private func scenario(_ body: (Workspace, Vault) async throws -> Void) async throws {
    let domain = "FolioTabs." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "Vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    for name in ["A", "B", "C"] {
      _ = try vault.create(name + ".md", text: "Original " + name)
    }
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.connect(root, preferred: "A.md")
    for _ in 0..<200 where model.indexing || model.switching || model.current != "A.md" {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertEqual(model.current, "A.md")
    XCTAssertFalse(model.indexing)
    try await body(model, vault)
  }

  func testTabSelectionSavesEditsAndClosingSelectsNeighbor() async throws {
    try await scenario { model, vault in
      let first = model.currentTab.id
      model.setMode(.source)
      model.session?.edit("Edited A")
      await model.newTab(opening: "B.md")
      XCTAssertEqual(try vault.read("A.md").text, "Edited A")
      XCTAssertEqual(model.current, "B.md")
      XCTAssertEqual(model.tabs.count, 2)
      let second = model.currentTab.id
      await model.newTab(opening: "A.md")
      XCTAssertEqual(model.tabs.count, 2)
      XCTAssertEqual(model.currentTab.id, first)
      XCTAssertEqual(model.mode, .source)
      XCTAssertEqual(model.session?.text, "Edited A")
      await model.closeTab(first)
      XCTAssertEqual(model.tabs.count, 1)
      XCTAssertEqual(model.currentTab.id, second)
      XCTAssertEqual(model.current, "B.md")
      await model.closeTab(second)
      XCTAssertEqual(model.tabs.count, 1)
      XCTAssertEqual(model.current, "B.md")
    }
  }

  func testConflictedEditPreventsSwitchingAndClosing() async throws {
    try await scenario { model, vault in
      await model.newTab(opening: "B.md")
      let second = model.currentTab.id
      let first = try XCTUnwrap(model.tabs.first?.id)
      let original = try vault.read("B.md")
      model.session?.edit("Local B")
      _ = try vault.save("B.md", text: "External B", expectedVersion: original.version)
      await model.selectTab(first)
      XCTAssertEqual(model.currentTab.id, second)
      XCTAssertEqual(model.current, "B.md")
      XCTAssertEqual(model.session?.text, "Local B")
      XCTAssertTrue(model.session?.dirty == true)
      XCTAssertEqual(try vault.read("B.md").text, "External B")
      await model.closeTab(second)
      XCTAssertEqual(model.tabs.count, 2)
      XCTAssertEqual(model.currentTab.id, second)
      XCTAssertEqual(model.session?.text, "Local B")
    }
  }

  func testSplitKeepsIndependentSessionsAndFocusesExistingEditor() async throws {
    try await scenario { model, vault in
      await model.openOnRight("B.md")
      let right = try XCTUnwrap(model.rightPane)
      XCTAssertTrue(model.split)
      XCTAssertFalse(model.session === right.session)
      XCTAssertEqual(model.current, "A.md")
      XCTAssertEqual(right.current, "B.md")
      XCTAssertTrue(model.focusedPane === right)
      await right.newTab(opening: "A.md")
      XCTAssertTrue(model.focusedPane === model)
      XCTAssertEqual(right.current, "B.md")
      XCTAssertEqual(right.tabs.count, 1)
      await model.newTab(opening: "B.md")
      XCTAssertTrue(model.focusedPane === right)
      XCTAssertEqual(model.current, "A.md")
      XCTAssertEqual(model.tabs.count, 1)
      model.session?.edit("Edited A")
      right.session?.edit("Edited B")
      let left = await model.leaveAllDocuments()
      XCTAssertTrue(left)
      XCTAssertEqual(try vault.read("A.md").text, "Edited A")
      XCTAssertEqual(try vault.read("B.md").text, "Edited B")
      XCTAssertFalse(model.session?.dirty == true)
      XCTAssertFalse(right.session?.dirty == true)
      await model.closeRightPane()
      XCTAssertNil(model.rightPane)
      XCTAssertEqual(model.current, "A.md")
    }
  }

  func testLeaveAllDocumentsStopsForConflictInRightPane() async throws {
    try await scenario { model, vault in
      await model.openOnRight("B.md")
      let right = try XCTUnwrap(model.rightPane)
      let original = try vault.read("B.md")
      model.session?.edit("Edited A")
      right.session?.edit("Local B")
      _ = try vault.save("B.md", text: "External B", expectedVersion: original.version)
      let left = await model.leaveAllDocuments()
      XCTAssertFalse(left)
      XCTAssertTrue(model.focusedPane === right)
      XCTAssertEqual(right.session?.text, "Local B")
      XCTAssertTrue(right.session?.dirty == true)
      XCTAssertEqual(try vault.read("B.md").text, "External B")
      XCTAssertEqual(model.session?.text, "Edited A")
      await model.closeRightPane()
      XCTAssertTrue(model.rightPane === right)
      XCTAssertEqual(right.session?.text, "Local B")
    }
  }

  func testDraggingCurrentNoteAndClosingLastLeftTabKeepsRightTabs() async throws {
    try await scenario { model, vault in
      model.session?.edit("Edited A")
      await model.openOnRight("A.md")
      let right = try XCTUnwrap(model.rightPane)
      XCTAssertEqual(right.current, "A.md")
      XCTAssertNil(model.current)
      XCTAssertEqual(try vault.read("A.md").text, "Edited A")
      await model.openFromLibrary("B.md")
      XCTAssertEqual(model.current, "B.md")
      await right.newTab(opening: "C.md")
      right.setMode(.source)
      right.session?.edit("Edited C")
      await model.closeTab(model.currentTab.id)
      XCTAssertNil(model.rightPane)
      XCTAssertEqual(model.current, "C.md")
      XCTAssertEqual(model.mode, .source)
      XCTAssertEqual(model.tabs.count, 2)
      XCTAssertEqual(try vault.read("C.md").text, "Edited C")
      await model.selectTab(model.tabs[0].id)
      XCTAssertEqual(model.current, "A.md")
    }
  }

  func testMovingTheSecondTabToTheRightLeavesTheFirstNoteVisible() async throws {
    try await scenario { model, _ in
      await model.newTab(opening: "B.md")
      await model.openOnRight("B.md")
      XCTAssertEqual(model.current, "A.md")
      XCTAssertEqual(model.tabs.count, 1)
      XCTAssertEqual(model.rightPane?.current, "B.md")
      XCTAssertEqual(model.rightPane?.tabs.count, 1)
    }
  }

  func testMovingTabToRightAndBackKeepsEditsAndBothTabs() async throws {
    try await scenario { model, vault in
      let a = model.currentTab.id
      await model.newTab(opening: "B.md")
      let b = model.currentTab.id
      model.setMode(.source)
      model.session?.edit("Edited before moving")
      await model.moveTab(b, to: .right)
      let right = try XCTUnwrap(model.rightPane)
      XCTAssertEqual(model.current, "A.md")
      XCTAssertEqual(model.currentTab.id, a)
      XCTAssertEqual(right.current, "B.md")
      XCTAssertEqual(right.currentTab.id, b)
      XCTAssertEqual(right.mode, .source)
      XCTAssertEqual(try vault.read("B.md").text, "Edited before moving")
      right.session?.edit("Edited on the right")
      await right.moveTab(b, to: .left)
      XCTAssertNil(model.rightPane)
      XCTAssertEqual(model.tabs.map(\.id), [a, b])
      XCTAssertEqual(model.current, "B.md")
      XCTAssertEqual(try vault.read("B.md").text, "Edited on the right")
      XCTAssertEqual(try vault.scan().files.count, 3)
    }
  }

  func testMoveInactiveTabToLeftKeepsRemainingTabsOnRight() async throws {
    try await scenario { model, _ in
      let first = model.currentTab.id
      await model.newTab(opening: "B.md")
      await model.newTab(opening: "C.md")
      await model.moveTab(first, to: .left)
      let right = try XCTUnwrap(model.rightPane)
      XCTAssertEqual(model.current, "A.md")
      XCTAssertEqual(model.tabs.count, 1)
      XCTAssertEqual(right.current, "C.md")
      XCTAssertEqual(right.tabs.map { right.path(for: $0) }, ["B.md", "C.md"])
      await model.moveTab(first, to: .right)
      XCTAssertNil(model.rightPane)
      XCTAssertEqual(model.current, "A.md")
      XCTAssertEqual(model.tabs.count, 3)
    }
  }

  func testConflictCancelsTabDragBeforeMovingOrOpeningAWindow() async throws {
    try await scenario { model, vault in
      await model.newTab(opening: "B.md")
      let b = model.currentTab.id
      let disk = try vault.read("B.md")
      model.session?.edit("Unsaved text")
      _ = try vault.save("B.md", text: "Independent edit", expectedVersion: disk.version)
      await model.moveTab(b, to: .window)
      await model.moveTab(b, to: .right)
      XCTAssertTrue(model.noteWindows.isEmpty)
      XCTAssertNil(model.rightPane)
      XCTAssertEqual(model.tabs.count, 2)
      XCTAssertEqual(model.currentTab.id, b)
      XCTAssertEqual(model.session?.text, "Unsaved text")
      XCTAssertEqual(try vault.read("B.md").text, "Independent edit")
    }
  }

  func testRenamingInactiveTabUpdatesBothPanes() async throws {
    try await scenario { model, vault in
      let first = model.currentTab.id
      await model.newTab(opening: "B.md")
      let leftB = model.currentTab.id
      await model.selectTab(first)
      await model.openOnRight("B.md")
      let right = try XCTUnwrap(model.rightPane)
      let rightB = right.currentTab.id
      await right.newTab(opening: "C.md")
      let item = try XCTUnwrap(model.activeVault)
      await model.renameItem(in: item, path: "B.md", name: "Renamed")
      XCTAssertEqual(try vault.read("Renamed.md").text, "Original B")
      XCTAssertEqual(model.tabs.first { $0.id == leftB }?.path, "Renamed.md")
      XCTAssertEqual(right.tabs.first { $0.id == rightB }?.path, "Renamed.md")
      await right.selectTab(rightB)
      XCTAssertEqual(right.current, "Renamed.md")
      XCTAssertEqual(right.session?.text, "Original B")
      await model.selectTab(leftB)
      XCTAssertTrue(model.focusedPane === right)
      XCTAssertEqual(model.current, "A.md")
    }
  }
}
