import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class PerformanceTests: XCTestCase {
  private func measure<Result>(_ name: String, iterations: Int, _ body: (Int) throws -> Result)
    rethrows -> Result
  {
    var samples = [Double]()
    var last: Result?
    for i in 0..<iterations {
      let start = DispatchTime.now().uptimeNanoseconds
      last = try body(i)
      samples.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
    }
    samples.sort()
    let p95 = Int(ceil(Double(samples.count) * 0.95)) - 1
    print(
      String(
        format: "FOLIO %@ n=%d median=%.2fms p95=%.2fms", name, iterations, samples[iterations / 2],
        samples[p95]))
    return last!
  }

  func testSyntheticLibrary() throws {
    guard let size = ProcessInfo.processInfo.environment["FOLIO_BENCHMARK"],
      let count = Int(size), (100...50000).contains(count)
    else { throw XCTSkip("Set FOLIO_BENCHMARK to generate a synthetic library") }
    let dir = FileManager.default.temporaryDirectory.appending(
      path: "FolioBenchmark-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let files = dir.appending(path: "notes")
    let cache = dir.appending(path: "index")
    let manager = FileManager.default
    try manager.createDirectory(at: files, withIntermediateDirectories: true)
    for i in 0..<100 {
      try manager.createDirectory(
        at: files.appending(path: "folder-\(i)"), withIntermediateDirectories: false)
    }
    var bytes = 0
    for i in 0..<count {
      let stem = "폴더 \(i % 100) 기록 \(i)"
      let paragraph = "테스트 보관함 \(i) 주간 기록과 한글 원문. This is a sample note with a few sentences. "
      let content =
        "# " + stem + "\n\n" + String(repeating: paragraph + "\n\n", count: 50)
        + (i % 50 == 0 ? "바닷가 산책과 점심\n" : "") + "[[여행 일정]]\n"
      bytes += content.utf8.count
      try Data(content.utf8).write(to: files.appending(path: "folder-\(i % 100)/\(i).md"))
    }
    print("FOLIO files=\(count) bytes=\(bytes)")
    let vault = try Vault(root: files)
    let index = try NoteIndex(vault: vault, directory: cache)
    try measure("firstIndex", iterations: 1) { _ in try index.refresh() }
    let diskSize = try manager.contentsOfDirectory(
      at: cache, includingPropertiesForKeys: [.fileSizeKey]
    ).reduce(0) {
      $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
    print("FOLIO indexBytes=\(diskSize)")
    let notes = try index.notes()
    XCTAssertEqual(notes.count, count)
    try measure("warmRefresh", iterations: 2) { _ in try index.refresh() }
    let openCount = try measure("readCachedSummaries", iterations: 30) { _ in
      try NoteIndex(vault: vault, directory: cache).notes().count
    }
    XCTAssertEqual(openCount, count)
    let snapshot = LibrarySnapshot(notes: notes, folders: index.folders)
    let rows = measure("groupRows", iterations: 30) { _ in
      BrowserRows(snapshot: snapshot, filter: .all, pins: [])
    }
    XCTAssertEqual(rows.all.count, count)
    let queries = ["바닷가", "기록 23", "sample note", "폴기1", "없는 내용"]
    let hits = try measure("search", iterations: 30) { i in
      try index.search(queries[i % queries.count], limit: 20)
    }
    XCTAssertTrue(hits.isEmpty)
    XCTAssertFalse(try index.search("바닷가").isEmpty)
    let short = try measure("shortSearch", iterations: 6) { _ in try index.search("산책", limit: 20) }
    XCTAssertFalse(short.isEmpty)
  }
}

extension PerformanceTests {
  private func footprint() -> Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(
      MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
    let size = Int(count)
    let code = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: size) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    XCTAssertEqual(code, KERN_SUCCESS)
    return Int(info.phys_footprint)
  }

  func testDocumentSwitches() async throws {
    guard ProcessInfo.processInfo.environment["FOLIO_BENCHMARK"] != nil else {
      throw XCTSkip("Set FOLIO_BENCHMARK to exercise 200 document switches")
    }
    _ = NSApplication.shared
    let domain = "FolioCycle." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = UserDefaults(suiteName: domain)!
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let source = base.appending(path: "Notes")
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
    let content = String(
      repeating: "\n한글과 **굵게** 그리고 ==강조==. A local Markdown note. [[일정]]\n", count: 128)
    for n in 0...200 {
      try Data(("# 여행 \(n)\n" + content).utf8).write(to: source.appending(path: "\(n).md"))
    }
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.orderBackOnBuiltInDisplay()
    await model.connect(source)
    for _ in 0..<200 {
      if !model.indexing && model.current != nil && !model.switching { break }
      try await Task.sleep(for: .milliseconds(30))
    }
    XCTAssertEqual(model.snapshot.notes.count, 201)
    func load(_ i: Int) async throws -> Double {
      let start = DispatchTime.now().uptimeNanoseconds
      await model.select("\(i).md")
      for _ in 0..<150 {
        window.contentView?.layoutSubtreeIfNeeded()
        if model.readingHeader?.title == "여행 \(i)" { break }
        try await Task.sleep(for: .milliseconds(1))
      }
      window.displayIfNeeded()
      XCTAssertEqual(model.current, "\(i).md")
      XCTAssertEqual(model.readingHeader?.title, "여행 \(i)")
      return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    }
    _ = try await load(0)
    try await Task.sleep(for: .seconds(1))
    let before = footprint()
    var times = [Double]()
    for i in 1...200 { times.append(try await load(i)) }
    _ = try await load(0)
    try await Task.sleep(for: .seconds(1))
    let after = footprint()
    times.sort()
    print(
      String(
        format: "FOLIO switch bytes=%d n=200 median=%.2fms p95=%.2fms delta=%.2fMiB",
        content.utf8.count,
        times[100], times[189], Double(after - before) / 1_048_576))
    model.setMode(.source)
    try await Task.sleep(for: .milliseconds(80))
    XCTAssertNotNil(model.editor.text)
    let prior = model.editor.text?.utf8.count ?? 0
    measure("insertAndLayout", iterations: 30) { _ in
      model.editor.insert("가")
      window.contentView?.layoutSubtreeIfNeeded()
      window.displayIfNeeded()
    }
    XCTAssertEqual(model.editor.text?.utf8.count, prior + 90)
    _ = await model.flush()
  }
}
