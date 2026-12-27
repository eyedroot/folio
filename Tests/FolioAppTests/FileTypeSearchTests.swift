import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class FileTypeSearchTests: XCTestCase {
  private func note(_ path: String) -> NoteSummary {
    NoteSummary(
      path: path, title: (path as NSString).deletingPathExtension, preview: "",
      modified: .distantPast)
  }

  func testExtensionsAndFilteredTitlesAndPaths() async throws {
    let notes = [
      note("업무/계약서.PDF"), note("개인/계약서.pdf"), note("계약서.md"),
      note("a.htm"), note("b.html"), note("a.xls"), note("b.xlsx"), note("hidden.txt"),
    ]
    func types(_ query: String) async throws -> [FileTypeSearch.TypeCount] {
      guard
        case .types(let result) = try await FileTypeSearch.find(
          XCTUnwrap(FileTypeSearch.parse(query)), in: notes)
      else {
        XCTFail()
        return []
      }
      return result
    }
    func paths(_ query: String) async throws -> [String] {
      guard
        case .notes(let result) = try await FileTypeSearch.find(
          XCTUnwrap(FileTypeSearch.parse(query)), in: notes)
      else {
        XCTFail()
        return []
      }
      return result.map(\.path)
    }
    let all = try await types(".")
    XCTAssertEqual(all.map(\.name), ["csv", "html", "json", "md", "pdf", "xls", "xlsx"])
    XCTAssertEqual(all.map(\.count), [0, 2, 0, 1, 2, 1, 1])
    let absent = try await types(".JS")
    XCTAssertEqual(absent, [.init(name: "json", count: 0)])
    let unsupported = try await types(".txt")
    XCTAssertTrue(unsupported.isEmpty)
    let partial = try await types(".pd")
    XCTAssertEqual(partial, [.init(name: "pdf", count: 2)])
    let result0 = try await paths(".PDF 계약서")
    XCTAssertEqual(result0, ["업무/계약서.PDF", "개인/계약서.pdf"])
    let result1 = try await paths(".pdf 업무")
    XCTAssertEqual(result1, ["업무/계약서.PDF"])
    let result2 = try await paths(".htm")
    XCTAssertEqual(Set(result2), ["a.htm", "b.html"])
    let result3 = try await paths(".html")
    XCTAssertEqual(result3, result2)
    let filtered = try await paths(".HTM b")
    XCTAssertEqual(filtered, ["b.html"])
    let html = try await types(".ht")
    XCTAssertEqual(html, [.init(name: "html", count: 2)])
    let result4 = try await paths(".xls")
    XCTAssertEqual(result4, ["a.xls"])
    let result5 = try await paths(".xlsx")
    XCTAssertEqual(result5, ["b.xlsx"])
    XCTAssertNil(FileTypeSearch.parse("회의"))
  }

  func testEmptyVaultStillOffersEverySupportedExtension() async throws {
    let extensions = ["csv", "html", "json", "md", "pdf", "xls", "xlsx"]
    for prefix in ["", "xl", "ht"] {
      let filter = try XCTUnwrap(FileTypeSearch.parse("." + prefix))
      guard case .types(let types) = try await FileTypeSearch.find(filter, in: []) else {
        return XCTFail("Expected type suggestions for .\(prefix)")
      }
      XCTAssertEqual(
        types, extensions.filter { $0.hasPrefix(prefix) }.map { .init(name: $0, count: 0) })
    }
    let filter = try XCTUnwrap(FileTypeSearch.parse(".xlsx "))
    guard case .notes(let matches) = try await FileTypeSearch.find(filter, in: [note("item.xls")])
    else { return XCTFail("An exact extension should filter the files") }
    XCTAssertTrue(matches.isEmpty)
  }

  private func withQuickSearch(
    extensions: [String], _ run: (Workspace, NSWindow, NSTextView) async throws -> Void
  ) async throws {
    _ = NSApplication.shared
    let domain = "FolioFileType." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    _ = try vault.create("메모.md", text: "# 메모")
    _ = try vault.addAttachment("계약서.pdf", data: PDFReaderTests.samplePDF())
    for ext in extensions {
      _ = try vault.addAttachment("자료.\(ext)", data: Data())
    }
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: .aqua)
    window.titlebarAppearsTransparent = true
    model.mainWindow = window
    window.contentView = LibraryView.hostingView(for: model)
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.connect(root, preferred: "메모.md")
    try await wait { !model.indexing && model.snapshot.otherFiles.count == extensions.count + 1 }
    model.perform(.quick)
    try await wait { window.firstResponder is NSTextView }
    let field = try XCTUnwrap(window.firstResponder as? NSTextView)
    field.insertText(".", replacementRange: field.selectedRange())
    try await Task.sleep(for: .milliseconds(300))
    try await run(model, window, field)
  }

  func testQuickSearchSelectsTypeThenOpensPDF() async throws {
    try await withQuickSearch(extensions: ["json", "csv", "xls", "xlsx", "html", "htm"]) {
      model, window, field in
      guard
        case .types(let types) = try await FileTypeSearch.find(
          XCTUnwrap(FileTypeSearch.parse(".")), in: model.snapshot.notes)
      else { return XCTFail() }
      XCTAssertEqual(types.count, 7)
      XCTAssertEqual(types.map(\.count), [1, 2, 1, 1, 1, 1, 1])
      try capture(window, "FileType-List")
      field.insertText("pd", replacementRange: field.selectedRange())
      try await Task.sleep(for: .milliseconds(200))
      field.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      try await wait { field.string == ".pdf " }
      XCTAssertNotNil(model.search)
      XCTAssertTrue(window.firstResponder === field)
      try await Task.sleep(for: .milliseconds(300))
      try capture(window, "FileType-PDF")
      field.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      try await wait { model.current == "계약서.pdf" }
      XCTAssertNil(model.search)
    }
  }

  func testSelectingMissingXLSXKeepsSearchOpenAndCurrentNoteIntact() async throws {
    try await withQuickSearch(extensions: ["html", "json"]) { model, window, field in
      try capture(window, "Types-Missing-Light")
      window.appearance = NSAppearance(named: .darkAqua)
      window.setContentSize(NSSize(width: 840, height: 540))
      try await Task.sleep(for: .milliseconds(300))
      try capture(window, "Types-Missing-Dark")
      let host = try XCTUnwrap(window.contentView)
      XCTAssertEqual(host.bounds.size, NSSize(width: 840, height: 540))
      @MainActor func scrolls(_ view: NSView) -> [NSScrollView] {
        ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap { scrolls($0) }
      }
      let list = try XCTUnwrap(
        scrolls(host).first { scroll in
          let frame = scroll.convert(scroll.bounds, to: host)
          return abs(frame.midX - host.bounds.midX) < 1 && frame.height > 100
        })
      let firstPosition = list.documentVisibleRect.minY
      field.doCommand(by: #selector(NSResponder.moveUp(_:)))
      try await Task.sleep(for: .milliseconds(250))
      try capture(window, "Types-Selected-XLSX")
      XCTAssertEqual(
        list.documentVisibleRect.minY, firstPosition, accuracy: 0.5,
        "Selecting the last extension must not scroll the first one out of view.")
      XCTAssertLessThanOrEqual(
        try XCTUnwrap(list.documentView).bounds.height, list.contentView.bounds.height + 1,
        "All file types should fit without scrolling at the minimum window size.")
      field.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      try await Task.sleep(for: .milliseconds(250))
      XCTAssertEqual(field.string, ".xlsx ")
      try capture(window, "Types-Empty-XLSX")
      field.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      try await Task.sleep(for: .milliseconds(150))
      XCTAssertTrue(window.firstResponder === field)
      XCTAssertEqual(model.search, .quick)
      XCTAssertEqual(model.current, "메모.md")
    }
  }

  private func wait(_ condition: () -> Bool, line: UInt = #line) async throws {
    for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(25)) }
    XCTAssertTrue(condition(), line: line)
  }

  private func capture(_ window: NSWindow, _ name: String) throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    let view = try XCTUnwrap(window.contentView)
    view.layoutSubtreeIfNeeded()
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
      to: URL(fileURLWithPath: output).appending(path: name + ".png"))
  }
}
