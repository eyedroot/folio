import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class RootFolderDropTests: XCTestCase {
  func testEmptySidebarMovesNestedFolderToRootAndKeepsOpenNote() async throws {
    let domain = "FolioRootDrop." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "보관함")
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 720),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    let drag = LocalDrag()
    defer {
      drag.draggingPasteboard.releaseGlobally()
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    try vault.createFolder("개인노트")
    try vault.createFolder("개인노트/생활상식")
    try vault.createFolder("개인노트/생활상식/자동차")
    let path = "개인노트/생활상식/보험.md"
    _ = try vault.create(path, text: "# 보험\n\n#기록")
    _ = try vault.create("개인노트/생활상식/자동차/점검.md", text: "# 점검")
    model.preferences.showFolders = true
    let host = LibraryView.hostingView(for: model)
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    await model.connect(root, preferred: path)
    for _ in 0..<200 where model.indexing || model.current != path {
      try await Task.sleep(for: .milliseconds(25))
    }
    let item = try XCTUnwrap(model.activeVault)
    await model.selectScope(.folder("개인노트/생활상식"))
    try await Task.sleep(for: .milliseconds(350))
    host.layoutSubtreeIfNeeded()
    let point = NSPoint(x: 105, y: 96)
    var hit = host.hitTest(point)
    while let view = hit, !view.registeredDraggedTypes.contains(FolderDragSource.pasteboardType) {
      hit = view.superview
    }
    let target = try XCTUnwrap(hit)
    XCTAssertGreaterThan(target.bounds.height, 100)
    drag.draggingDestinationWindow = window
    drag.draggingLocation = host.convert(point, to: nil)
    drag.draggingSource = FolderDragSource(model: model, item: item, path: "개인노트")
    XCTAssertEqual(target.draggingEntered(drag), [])
    drag.draggingSource = FolderDragSource(model: model, item: item, path: "개인노트/생활상식")
    XCTAssertEqual(target.draggingEntered(drag), .move)
    try await Task.sleep(for: .milliseconds(200))
    if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
      let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
      host.cacheDisplay(in: host.bounds, to: bitmap)
      try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
        to: URL(filePath: output).appending(path: "RootDrop.png"))
    }
    XCTAssertTrue(target.performDragOperation(drag))
    for _ in 0..<200 where model.switching || model.indexing || model.current != "생활상식/보험.md" {
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertEqual(model.current, "생활상식/보험.md")
    XCTAssertEqual(model.filter, .folder("생활상식"))
    XCTAssertEqual(try vault.read("생활상식/보험.md").text, "# 보험\n\n#기록")
    XCTAssertEqual(try vault.read("생활상식/자동차/점검.md").text, "# 점검")
  }
}
