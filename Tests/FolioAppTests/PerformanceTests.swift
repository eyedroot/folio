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

extension PerformanceTests {
  func testNoteListScrolling() throws {
    guard let size = ProcessInfo.processInfo.environment["FOLIO_BENCHMARK"],
      let count = Int(size), (500...50_000).contains(count)
    else { throw XCTSkip("Set FOLIO_BENCHMARK to measure note list scrolling") }
    let app = NSApplication.shared
    var failure: (any Error)?
    Task {
      do { try await scrollList(count: count) } catch { failure = error }
      app.stop(nil)
      wakeWindow()
    }
    app.run()
    if let failure { throw failure }
  }

  private func wakeWindow() {
    if let event = NSEvent.otherEvent(
      with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0,
      windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0)
    {
      NSApp.postEvent(event, atStart: true)
    }
  }

  private func scrollList(count: Int) async throws {
    let domain = "FolioScroll." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let notes = base.appending(path: "Notes")
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
    let image = try XCTUnwrap(
      NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 512, pixelsHigh: 512, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0))
    let png = try XCTUnwrap(image.representation(using: .png, properties: [:]))
    try png.write(to: notes.appending(path: "sample.png"))
    for index in 0..<count {
      let text =
        "# 메모 \(index)\n\n" + String(repeating: "매월 지출 내역과 영수증. ", count: 5)
        + (index.isMultiple(of: 3) ? "\n\n![[sample.png]]" : "")
      try Data(text.utf8).write(to: notes.appending(path: "\(index).md"))
    }
    let host = LibraryView.hostingView(for: model)
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    model.mainWindow = window
    await model.connect(notes, preferred: "0.md")
    for _ in 0..<1500 where model.indexing || model.current != "0.md" {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertEqual(model.snapshot.notes.count, count)
    func rows(_ view: NSView) -> [NoteRowInput.Row] {
      (view as? NoteRowInput.Row).map { [$0] } ?? view.subviews.flatMap(rows)
    }
    for folders in [true, false] {
      model.preferences.showFolders = folders
      try await Task.sleep(for: .milliseconds(500))
      let scroll = try XCTUnwrap(rows(host).first?.enclosingScrollView)
      let clip = scroll.contentView
      let end = max(0, scroll.documentView!.bounds.height - clip.bounds.height)
      XCTAssertGreaterThan(end, 10_000)
      var samples = [Double]()
      let baseline = footprint()
      var peak = baseline
      var settled = [Int]()
      for round in 0..<4 {
        for step in 0..<180 {
          let start = ProcessInfo.processInfo.systemUptime
          let progress = Double(step) / 179
          let delta = round < 2 ? 179 * 115.0 : end
          let y = min(end, delta * (round.isMultiple(of: 2) ? progress : 1 - progress))
          clip.scroll(to: NSPoint(x: 0, y: y))
          scroll.reflectScrolledClipView(clip)
          wakeWindow()
          try await Task.sleep(for: .milliseconds(8))
          window.displayIfNeeded()
          samples.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
          if step.isMultiple(of: 10) { peak = max(peak, footprint()) }
        }
        for _ in 0..<3 {
          wakeWindow()
          try await Task.sleep(for: .milliseconds(100))
        }
        settled.append(footprint())
        let rendered = rows(host)
        XCTAssertTrue(rendered.contains { !$0.visibleRect.isEmpty })
        XCTAssertLessThan(rendered.count, 48)
        XCTAssertEqual(model.current, "0.md")
      }
      for (kind, intervals) in [
        ("continuous", samples.prefix(360)), ("jumps", samples.suffix(360)),
      ] {
        let ordered = intervals.sorted()
        print(
          String(
            format: "FOLIO scroll %@ median=%.2fms p95=%.2fms", kind, ordered[180], ordered[342]))
      }
      samples.sort()
      print(
        String(
          format:
            "FOLIO scroll columns=%d notes=%d median=%.2fms p95=%.2fms over16ms=%d/%d start=%.1fMiB peak=%.1fMiB settled=%@",
          folders ? 3 : 2, count, samples[samples.count / 2], samples[samples.count * 95 / 100],
          samples.filter { $0 > 16.67 }.count, samples.count, Double(baseline) / 1_048_576,
          Double(peak) / 1_048_576, String(describing: settled.map { $0 / 1_048_576 })))
    }
  }
}
