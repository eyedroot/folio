import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class QuickFolderNavigationTests: XCTestCase {
  func testQuickSearchOpensDeepFolderAndRootWhileOrdinarySelectionKeepsItsBehavior() async throws {
    _ = NSApplication.shared
    let domain = "FolioQuickFolder." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "vault")
    try FileManager.default.createDirectory(
      at: root.appending(path: "일/프로젝트/메모"), withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    _ = try vault.create("처음.md", text: "# 처음")
    _ = try vault.create("일/프로젝트/메모/고유검색어.md", text: "# 고유검색어")
    _ = try vault.addAttachment(
      "일/프로젝트/메모/자료.pdf", data: PDFReaderTests.samplePDF())
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    window.contentView = LibraryView.hostingView(for: model)
    model.mainWindow = window
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.connect(root, preferred: "처음.md")
    try await wait {
      !model.indexing && !model.switching && model.current == "처음.md"
        && model.rows.all["일/프로젝트/메모/자료.pdf"] != nil
    }

    func quickOpen(
      _ query: String, expected: String, scope: FolderScope
    ) async throws {
      model.perform(.quick)
      try await wait {
        model.search == .quick && (window.firstResponder as? NSTextView)?.isFieldEditor == true
      }
      let field = try XCTUnwrap(window.firstResponder as? NSTextView)
      field.insertText(query, replacementRange: field.selectedRange())
      try await Task.sleep(for: .milliseconds(500))
      field.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      try await wait {
        model.search == nil && !model.switching && model.current == expected
          && model.filter == scope
          && (scope == .all || model.state.expandedFolders.contains("일/프로젝트"))
      }
    }

    let deep = "일/프로젝트/메모/고유검색어.md"
    try await quickOpen("고유검색어", expected: deep, scope: .folder("일/프로젝트/메모"))
    XCTAssertEqual(model.filter, .folder("일/프로젝트/메모"))
    XCTAssertEqual(model.listCursor, deep)
    XCTAssertTrue(model.state.expandedFolders.contains("일"))
    XCTAssertTrue(model.state.expandedFolders.contains("일/프로젝트"))
    XCTAssertEqual(model.state.currentFolder, "일/프로젝트/메모")

    await model.selectScope(.folder("일"))
    XCTAssertEqual(model.current, deep)
    try await quickOpen("고유검색어", expected: deep, scope: .folder("일/프로젝트/메모"))
    XCTAssertEqual(model.filter, .folder("일/프로젝트/메모"))

    model.toggleFolderExpansion("일/프로젝트")
    XCTAssertFalse(model.state.expandedFolders.contains("일/프로젝트"))
    try await quickOpen("고유검색어", expected: deep, scope: .folder("일/프로젝트/메모"))
    XCTAssertTrue(model.state.expandedFolders.contains("일/프로젝트"))

    try await quickOpen("처음", expected: "처음.md", scope: .all)
    XCTAssertEqual(model.filter, .all)
    XCTAssertNil(model.state.currentFolder)

    await model.selectScope(.folder("일"))
    await model.select("처음.md")
    XCTAssertEqual(model.filter, .all)

    model.preferences.showFolders = false
    model.focusMode = true
    let pdf = "일/프로젝트/메모/자료.pdf"
    await model.select(pdf, revealFolder: true)
    XCTAssertEqual(model.current, pdf)
    XCTAssertEqual(model.filter, .folder("일/프로젝트/메모"))
    XCTAssertFalse(model.preferences.showFolders)
    XCTAssertTrue(model.focusMode)
    await model.selectScope(.folder("일"))
    await model.select(pdf, revealFolder: true)
    XCTAssertEqual(model.filter, .folder("일/프로젝트/메모"))

    await model.select("처음.md", revealFolder: true)
    await model.select("일/프로젝트/메모/없는 메모.md", revealFolder: true)
    XCTAssertEqual(model.current, "처음.md")
    XCTAssertEqual(model.filter, .all)

    model.preferences.setOpensExternally(true, forExtension: "pdf")
    model.launchFile = { _ in true }
    await model.select(pdf, revealFolder: true)
    XCTAssertEqual(model.current, "처음.md")
    XCTAssertEqual(model.filter, .all)

    model.session?.edit("# 내 편집")
    try Data("# 외부 변경".utf8).write(to: root.appending(path: "처음.md"), options: .atomic)
    await model.select(deep, revealFolder: true)
    XCTAssertTrue(model.showComparison)
    XCTAssertEqual(model.current, "처음.md")
    XCTAssertEqual(model.filter, .all)
  }

  private func wait(_ condition: () -> Bool, line: UInt = #line) async throws {
    for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(25)) }
    XCTAssertTrue(condition(), line: line)
  }
}
