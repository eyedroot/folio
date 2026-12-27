import AppKit
import FolioCore
import FolioSheets
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class RevisionHistoryTests: XCTestCase {
  func testRenderedDifferencePairsWholeBlocks() throws {
    let old = "# 여행\n\n기차 9시\n\n| 항목 | 값 |\n| --- | --- |\n| 교통 | 1 |\n\n끝\n"
    let new = "# 여행\n\n기차 9시\n\n| 항목 | 값 |\n| --- | --- |\n| 교통 | 2 |\n\n끝\n"
    let diff = try RevisionDiff(old: Data(old.utf8), new: Data(new.utf8), isWorkbook: false)
    XCTAssertEqual(diff.lines.added, 1)
    XCTAssertEqual(diff.lines.removed, 1)
    XCTAssertEqual(diff.blocks.map(\.kind), [.same, .same, .removed, .added, .same])
    guard case .table(let rows) = diff.blocks[3].record.block else { return XCTFail("표가 아님") }
    XCTAssertEqual(rows.last, ["교통", "2"])
  }

  func testWorkbookDifferenceNamesTheChangedCells() throws {
    func book(_ cells: [String: String]) throws -> Data {
      let inputs = Dictionary(uniqueKeysWithValues: cells.map { (CellAddress($0.key)!, $0.value) })
      return try XLSXCodec.encode(Workbook(sheets: [Worksheet(name: "예산", cells: inputs)]))
    }
    let diff = try RevisionDiff(
      old: book(["A1": "교통", "B1": "42000"]),
      new: book(["A1": "교통", "B1": "45000", "B2": "=B1*2"]), isWorkbook: true)
    XCTAssertEqual(
      diff.lines.lines.filter { $0.kind != .same }.map(\.text),
      ["B1  42000", "B1  45000", "B2  =B1*2"])
    XCTAssertEqual(diff.workbook?.sheets.first?.rows, [["교통", "42000"]])
  }

  func testHistoryAndHighlightLeaveCommandHForHide() {
    let domain = "FolioHistoryKey." + UUID().uuidString
    let defaults = UserDefaults(suiteName: domain)!
    defer { defaults.removePersistentDomain(forName: domain) }
    let preferences = Preferences(defaults: defaults)
    let history = Shortcut("h", [.command, .shift])
    let highlight = Shortcut("h", [.command, .control])
    XCTAssertTrue(preferences.help(.history).hasSuffix("⇧⌘H"))
    XCTAssertTrue(preferences.help(.highlight).hasSuffix("⌃⌘H"))
    for formatting in [false, true] {
      XCTAssertNil(preferences.action(for: Shortcut("h"), formatting: formatting))
      XCTAssertNil(
        preferences.action(for: Shortcut("h", [.command, .option]), formatting: formatting))
      XCTAssertEqual(preferences.action(for: history, formatting: formatting), .history)
      XCTAssertEqual(preferences.action(for: highlight, formatting: formatting), .highlight)
    }
    preferences.assign(history, to: .quick)
    XCTAssertNotNil(preferences.shortcutError)
    preferences.assign(Shortcut("y"), to: .history)
    XCTAssertEqual(preferences.shortcut(.history).display, "⌘Y")
    preferences.assign(Shortcut("h"), to: .quick)
    XCTAssertNotNil(preferences.shortcutError)
    XCTAssertNil(preferences.action(for: Shortcut("h")))
    preferences.resetAll()
    XCTAssertEqual(preferences.action(for: history), .history)
  }

  func testLegacyHideKeyOverrideDoesNotStealHideOrResetOtherShortcuts() throws {
    let domain = "FolioHistoryKey." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let overrides = ["quick": Shortcut("h"), "history": Shortcut("y")]
    defaults.set(try JSONEncoder().encode(overrides), forKey: "shortcuts")
    let preferences = Preferences(defaults: defaults)
    XCTAssertNil(preferences.action(for: Shortcut("h")))
    XCTAssertEqual(preferences.shortcut(.quick), Shortcut("p"))
    XCTAssertEqual(preferences.action(for: Shortcut("y")), .history)
    XCTAssertNil(preferences.action(for: Shortcut("h", [.command, .shift])))
  }

  func testHistoryActionOpensTheComparisonForTheCurrentNote() async throws {
    _ = NSApplication.shared
    let domain = "FolioRevision." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 860, height: 580), styleMask: [.titled],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer {
      window.contentView = nil
      window.orderOut(nil)
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    let root = base.appending(path: "보관함")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root, history: model.history)
    let filler = (1...12).map { "\($0)일차 일정은 아직 정하지 않았다.\n\n" }.joined()
    let versions = [
      "# 교토 여행\n\n기차는 오전 9시에 출발한다.\n\n" + filler + "- [ ] 숙소 예약\n",
      "# 교토 여행\n\n기차는 오전 10시에 출발한다.\n\n" + filler + "- [ ] 숙소 예약\n- [ ] 지도 저장\n",
      "# 교토 여행\n\n기차는 오전 10시에 출발한다.\n\n" + filler
        + "- [x] 숙소 예약\n- [ ] 지도 저장\n\n| 항목 | 금액 |\n| --- | --- |\n| 교통 | 42,000 |\n",
    ]
    var file = try vault.create("여행.md", text: versions[0])
    for text in versions.dropFirst() {
      file = try vault.save("여행.md", text: text, expectedVersion: file.version)
    }
    await model.connect(root, preferred: "여행.md")
    for _ in 0..<150 where model.current != "여행.md" || model.indexing {
      try await Task.sleep(for: .milliseconds(20))
    }
    model.perform(.history)
    for _ in 0..<100 where model.historyRequest == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    let request = try XCTUnwrap(model.historyRequest)
    for (rendered, name) in [(false, "Markdown"), (true, "Rendered")] {
      let host = NSHostingView(
        rootView: NoteHistoryView(
          model: model, session: request.session, path: request.path, documentID: request.id,
          rendered: rendered))
      window.contentView = host
      window.orderBackOnBuiltInDisplay()
      try await Task.sleep(for: .milliseconds(900))
      let frame = try XCTUnwrap(host.superview)
      for (look, appearance) in [("Light", NSAppearance.Name.aqua), ("Dark", .darkAqua)] {
        window.appearance = NSAppearance(named: appearance)
        try await Task.sleep(for: .milliseconds(400))
        let bitmap = try XCTUnwrap(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
        frame.cacheDisplay(in: frame.bounds, to: bitmap)
        XCTAssertGreaterThan(tinted(bitmap), 500, "\(name) \(look)")
        if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
          try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: output).appending(path: "History-\(name)-\(look).png"))
        }
      }
    }
  }

  // Pixels in the comparison pane where red clearly outweighs blue, as removed lines do.
  private func tinted(_ bitmap: NSBitmapImageRep) -> Int {
    var count = 0
    for y in stride(from: bitmap.pixelsHigh / 5, to: bitmap.pixelsHigh * 4 / 5, by: 2) {
      for x in stride(from: bitmap.pixelsWide / 3, to: bitmap.pixelsWide, by: 2) {
        guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
        if color.redComponent - color.blueComponent > 0.04,
          color.redComponent - color.greenComponent > 0.04
        {
          count += 1
        }
      }
    }
    return count
  }
}
