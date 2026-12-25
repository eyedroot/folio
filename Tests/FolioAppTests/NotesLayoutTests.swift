import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class NotesLayoutTests: XCTestCase {
  func testReadingAndEditingKeepTheSameKoreanTypeAndListBaselines() async throws {
    guard let root = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else {
      throw XCTSkip("Set FOLIO_SNAPSHOTS to compare the two native text layouts")
    }
    _ = NSApplication.shared
    let domain = "FolioLayout." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let notes = base.appending(path: "독서")
    let output = URL(fileURLWithPath: root, isDirectory: true)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1233, height: 897),
      styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let vault = try Vault(root: notes)
    let note = try vault.create(
      "기록.md", text: "# 2026년 8/8 독서 기록\n\n- 읽을 도서 선택\n- 도서관 방문\n- 책장 정리")
    model.preferences.showFolders = true
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.appearance = NSAppearance(named: .aqua)
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.setFrame(NSRect(x: 0, y: 0, width: 1233, height: 897), display: false)
    window.center()
    window.orderBackOnBuiltInDisplay()
    await model.connect(notes, preferred: note.path)
    for _ in 0..<100 {
      if model.current == note.path && !model.indexing && !model.switching { break }
      try await Task.sleep(for: .milliseconds(30))
    }
    XCTAssertEqual(model.current, note.path)
    let view = try XCTUnwrap(window.contentView?.superview)
    func snapshot(_ name: String) async throws -> NSBitmapImageRep {
      try await Task.sleep(for: .milliseconds(350))
      view.layoutSubtreeIfNeeded()
      window.displayIfNeeded()
      let pixels = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: pixels)
      let bytes = try XCTUnwrap(pixels.representation(using: .png, properties: [:]))
      try bytes.write(to: output.appending(path: "Folio-" + name + ".png"))
      return pixels
    }
    var reading: [CGRect]?
    for mode in [DocumentMode.reading, .visual] {
      model.setMode(mode)
      let pixels = try await snapshot(mode == .reading ? "NotesRead" : "NotesWrite")
      let scale = CGFloat(pixels.pixelsWide) / view.bounds.width
      func bounds(_ x: Range<Int>, _ y: Range<Int>) throws -> CGRect {
        var ink = CGRect.null
        for row in Int(CGFloat(y.lowerBound) * scale)..<Int(CGFloat(y.upperBound) * scale) {
          for column in Int(CGFloat(x.lowerBound) * scale)..<Int(CGFloat(x.upperBound) * scale) {
            guard let color = pixels.colorAt(x: column, y: row)?.usingColorSpace(.sRGB),
              color.alphaComponent > 0.5, color.brightnessComponent < 0.53
            else { continue }
            ink = ink.union(CGRect(x: column, y: row, width: 1, height: 1))
          }
        }
        return try XCTUnwrap(
          ink.isNull ? nil : ink.applying(.init(scaleX: 1 / scale, y: 1 / scale)))
      }
      let title = try bounds(525..<825, 83..<135)
      let rows = try [145..<172, 172..<199, 199..<226].map { try bounds(570..<758, $0) }
      XCTAssertEqual(title.minX, 546, accuracy: 2)
      XCTAssertEqual(rows[1].minY - rows[0].minY, 27, accuracy: 0.75)
      XCTAssertEqual(rows[2].minY - rows[1].minY, 27, accuracy: 0.75)
      if let reading {
        for (before, after) in zip(reading, [title] + rows) {
          XCTAssertEqual(before.minX, after.minX, accuracy: 1)
          XCTAssertEqual(before.minY, after.minY, accuracy: 1)
          XCTAssertEqual(before.height, after.height, accuracy: 1)
        }
      }
      reading = [title] + rows
    }
    window.setFrame(NSRect(x: 0, y: 0, width: 1023, height: 680), display: true)
    _ = try await snapshot("NotesNarrow")
    window.setFrame(NSRect(x: 0, y: 0, width: 1600, height: 760), display: true)
    func scrolls(_ node: NSView) -> [NSScrollView] {
      let descendants = node.subviews.flatMap { scrolls($0) }
      if let scroll = node as? NSScrollView { return [scroll] + descendants }
      return descendants
    }
    for mode in [DocumentMode.reading, .visual, .source] {
      model.setMode(mode)
      try await Task.sleep(for: .milliseconds(220))
      view.layoutSubtreeIfNeeded()
      let editor = try XCTUnwrap(scrolls(view).max { $0.frame.width < $1.frame.width })
      let frame = editor.convert(editor.bounds, to: view)
      XCTAssertEqual(frame.maxX, view.bounds.maxX, accuracy: 1, mode.rawValue)
      XCTAssertEqual(frame.minX, 513, accuracy: 1, mode.rawValue)
      if let text = editor.documentView as? NSTextView {
        let measure = text.bounds.width - text.textContainerInset.width * 2
        XCTAssertEqual(measure, 896, accuracy: 2)
      }
    }
    model.focusMode = true
    model.setMode(.reading)
    try await Task.sleep(for: .milliseconds(240))
    view.layoutSubtreeIfNeeded()
    let focus = try XCTUnwrap(scrolls(view).max { $0.frame.width < $1.frame.width })
    XCTAssertEqual(focus.convert(focus.bounds, to: view).maxX, view.bounds.maxX, accuracy: 1)
    XCTAssertEqual(try vault.read(note.path).version, note.version)
  }
}
