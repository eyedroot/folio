import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class MemoryLifetimeTests: XCTestCase {
  private final class Watch {
    weak var object: AnyObject?
    let name: String
    init(_ object: AnyObject, _ name: String) {
      self.object = object
      self.name = name
    }
  }

  private func footprint() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(
      MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
  }

  func testClosedDocumentsAreReleasedAndMemorySettles() throws {
    let app = NSApplication.shared
    var failure: (any Error)?
    Task {
      do { try await switchDocuments() } catch { failure = error }
      app.stop(nil)
      postEvent()
    }
    app.run()
    if let failure { throw failure }
  }

  // AppKit empties its autorelease pool when an event arrives, as it does with every key or click.
  private func postEvent() {
    guard
      let event = NSEvent.otherEvent(
        with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0)
    else { return }
    NSApp.postEvent(event, atStart: true)
  }

  private func switchDocuments() async throws {
    let domain = "FolioLifetime." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let root = base.appending(path: "보관함")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let body = String(repeating: "본문 문단입니다. [[다음]]\n\n", count: 200)
    _ = try vault.create("처음.md", text: "# 처음\n\n" + body)
    _ = try vault.create("다음.md", text: "# 다음\n\n![[처음.md]]\n\n" + body)
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800), styleMask: [.titled],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.orderBackOnBuiltInDisplay()
    defer {
      window.contentView = nil
      window.orderOut(nil)
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.connect(root, preferred: "처음.md")
    for _ in 0..<150 where model.current != "처음.md" || model.indexing {
      try await Task.sleep(for: .milliseconds(20))
    }
    await model.createWorkbook(named: "시트")
    func grids(_ view: NSView) -> [SheetGridContainer] {
      (view as? SheetGridContainer).map { [$0] } ?? view.subviews.flatMap(grids)
    }
    func containers(_ view: NSView) -> [NSTextContainer] {
      ((view as? NSTextView)?.textContainer).map { [$0] } ?? view.subviews.flatMap(containers)
    }
    var watched = [Watch]()
    var samples = [Double]()
    for round in 0..<24 {
      await model.select("시트.xlsx")
      try await Task.sleep(for: .milliseconds(60))
      let sheet = try XCTUnwrap(model.spreadsheet)
      sheet.paste("\(round)\t=A1*2")
      sheet.undo.undo()
      watched.append(Watch(sheet, "sheet \(round)"))
      for _ in 0..<50 where window.contentView.map(grids)?.first?.grid.session !== sheet {
        postEvent()
        try await Task.sleep(for: .milliseconds(10))
      }
      let grid = try XCTUnwrap(window.contentView.map(grids)?.first)
      XCTAssertTrue(grid.grid.session === sheet)
      watched.append(Watch(grid, "grid \(round)"))
      for (path, mode) in [("처음.md", DocumentMode.visual), ("다음.md", .source)] {
        await model.select(path)
        model.setMode(mode)
        if let visual = model.visual { watched.append(Watch(visual, "visual \(round)")) }
        try await Task.sleep(for: .milliseconds(60))
        for container in window.contentView.map(containers) ?? [] {
          watched.append(Watch(container, "text \(path) \(round)"))
        }
      }
      postEvent()
      try await Task.sleep(for: .milliseconds(20))
      samples.append(footprint())
    }
    try await Task.sleep(for: .seconds(1))
    // SwiftUI may hold the views it replaced last.
    let alive = watched.filter { $0.object != nil && !$0.name.hasSuffix(" 23") }.map(\.name)
    XCTAssertEqual(alive.count, 0, alive.prefix(8).joined(separator: ", "))
    let growth = samples[23] - samples[11]
    print("LIFETIME footprint", samples.map { Int($0) }, "growth", growth)
    XCTAssertLessThan(growth, 12)
  }
}
