import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class FolderGuideTests: XCTestCase {
  func testExpandedFolderGuidesAlignAndStopAtLastChild() async throws {
    _ = NSApplication.shared
    let domain = "FolioFolderGuides." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "보관함")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    for path in ["기록", "기록/개인", "기록/개인/여행", "기록/업무", "기록/업무/회의록", "자료"] {
      try vault.createFolder(path)
    }
    _ = try vault.create("기록/개인/여행/교토.md", text: "# 교토 여행\n\n아침에 교토역에서 만난다.")
    _ = try vault.create("기록/업무/회의록/디자인.md", text: "# 디자인 회의\n\n이번 주에 시안을 검토한다.")
    _ = try vault.create(
      "자료/일정.md", text: "# 다음 주 일정\n\n| 요일 | 일정 |\n| --- | --- |\n| 월요일 | 자료 정리 |\n| 금요일 | 최종 검토 |")
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let preferences = Preferences(defaults: defaults)
    preferences.showFolders = true
    let model = Workspace(preferences: preferences, support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.titlebarAppearsTransparent = true
    let host = NSHostingView(rootView: LibraryView(model: model))
    window.contentView = host
    model.mainWindow = window
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.connect(root, preferred: "자료/일정.md")
    for _ in 0..<200 where model.indexing || model.current == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    for path in ["기록", "기록/개인", "기록/업무"] {
      model.toggleFolderExpansion(path)
    }
    try await Task.sleep(for: .milliseconds(400))

    func rows(in view: NSView) -> [FolderButton.Row] {
      if let row = view as? FolderButton.Row { return [row] }
      return view.subviews.flatMap { rows(in: $0) }
    }
    func frame(_ path: String) throws -> NSRect {
      let row = try XCTUnwrap(rows(in: host).first { $0.path == path }, path)
      return row.convert(row.bounds, to: host)
    }
    @discardableResult
    func capture(_ name: String) throws -> NSBitmapImageRep {
      let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
      host.cacheDisplay(in: host.bounds, to: bitmap)
      if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
          to: URL(fileURLWithPath: output).appending(path: "Folder-Guides-\(name).png"))
      }
      return bitmap
    }
    for (name, appearance) in [("Light", NSAppearance.Name.aqua), ("Dark", .darkAqua)] {
      window.appearance = NSAppearance(named: appearance)
      try await Task.sleep(for: .milliseconds(200))
      host.layoutSubtreeIfNeeded()
      let parent = try frame("기록")
      let first = try frame("기록/개인")
      let firstLeaf = try frame("기록/개인/여행")
      let last = try frame("기록/업무")
      let lastLeaf = try frame("기록/업무/회의록")
      let sibling = try frame("자료")
      XCTAssertEqual(first.minX - parent.minX, 14, accuracy: 0.5)
      XCTAssertEqual(abs(last.midY - lastLeaf.midY), 32, accuracy: 0.5)
      let bitmap = try capture(name)
      func brightness(_ x: CGFloat, _ y: CGFloat) throws -> CGFloat {
        let px = Int(x * CGFloat(bitmap.pixelsWide) / host.bounds.width)
        let topY = host.isFlipped ? y : host.bounds.height - y
        let py = Int(topY * CGFloat(bitmap.pixelsHigh) / host.bounds.height)
        let color = try XCTUnwrap(bitmap.colorAt(x: px, y: py)?.usingColorSpace(.deviceRGB))
        return (color.redComponent + color.greenComponent + color.blueComponent) / 3
      }
      func contrast(_ x: CGFloat, _ y: CGFloat) throws -> CGFloat {
        let difference = try brightness(x, y) - brightness(x + 4, y)
        return appearance == .darkAqua ? difference : -difference
      }
      let guideX = parent.minX - 12
      let direction: CGFloat = last.midY > parent.midY ? 1 : -1
      XCTAssertGreaterThan(try contrast(guideX, first.midY - direction * 8), 0.05, name)
      XCTAssertGreaterThan(try contrast(guideX, firstLeaf.midY), 0.05, name)
      XCTAssertGreaterThan(try contrast(guideX, last.midY - direction * 8), 0.05, name)
      XCTAssertLessThan(abs(try contrast(guideX, lastLeaf.midY)), 0.025, name)
      XCTAssertLessThan(abs(try contrast(guideX, sibling.midY)), 0.025, name)
      let branchX = guideX + 7
      XCTAssertGreaterThan(
        abs(try brightness(branchX, last.midY) - brightness(branchX, last.midY + 5)), 0.025,
        name)
    }

    model.toggleFolderExpansion("기록/개인")
    await model.selectScope(.folder("기록/업무/회의록"))
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertFalse(rows(in: host).contains { $0.path == "기록/개인/여행" })
    XCTAssertEqual(abs(try frame("기록/업무").midY - frame("기록/개인").midY), 32, accuracy: 0.5)
    try capture("Folded")

    window.appearance = NSAppearance(named: .aqua)
    for index in 1...22 { try vault.createFolder("기록/개인/여행/여행지 \(index)") }
    model.refresh()
    for _ in 0..<140 where model.indexing || model.snapshot.folders.count < 28 {
      try await Task.sleep(for: .milliseconds(20))
    }
    model.toggleFolderExpansion("기록/개인")
    model.toggleFolderExpansion("기록/개인/여행")
    try await Task.sleep(for: .milliseconds(250))
    let scroll = try XCTUnwrap(rows(in: host).first?.enclosingScrollView)
    let offset = 5.5 * FolderTreeLayout.rowHeight
    scroll.contentView.scroll(to: CGPoint(x: 0, y: offset))
    scroll.reflectScrolledClipView(scroll.contentView)
    try await Task.sleep(for: .milliseconds(260))
    XCTAssertEqual(scroll.contentView.bounds.minY, offset, accuracy: 0.5)
    let pinned = try frame("기록")
    let nested = try frame("기록/개인")
    XCTAssertEqual(abs(pinned.midY - nested.midY), 32, accuracy: 0.5)
    XCTAssertEqual(nested.minX - pinned.minX, 14, accuracy: 0.5)
    try capture("Scrolled")
  }
}
