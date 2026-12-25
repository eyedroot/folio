import AppKit
import FolioCore
import FolioSheets
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class SheetPreviewTests: XCTestCase {
  func testRevisionPreviewCalculatesAndLimitsCells() throws {
    var sheet = Worksheet(
      name: "예산",
      cells: [
        CellAddress("A1")!: "1200", CellAddress("A2")!: "=A1*2",
        CellAddress("A100")!: "끝", CellAddress("Z1")!: "먼 열",
      ])
    sheet.styles[CellAddress("A2")!] = {
      var format = SheetFormat()
      format.number = .currency
      return format.index
    }()
    let book = Workbook(sheets: [sheet, Worksheet(name: "빈 시트")])
    let preview = try WorkbookPreview(XLSXCodec.encode(book))
    XCTAssertEqual(preview.sheets.map(\.name), ["예산", "빈 시트"])
    XCTAssertEqual(preview.sheets[0].rows[0][0], "1200")
    XCTAssertEqual(preview.sheets[0].rows[1][0], "₩2,400")
    XCTAssertEqual(preview.sheets[0].rows.count, WorkbookPreview.rowLimit)
    XCTAssertEqual(preview.sheets[0].columnCount, WorkbookPreview.columnLimit)
    XCTAssertTrue(preview.sheets[0].truncated)
    XCTAssertTrue(preview.sheets[1].rows.isEmpty)
    XCTAssertFalse(preview.sheets[1].truncated)
  }

  func testSpreadsheetPageShowsTheGridInBothColumnLayouts() async throws {
    _ = NSApplication.shared
    let domain = "FolioSheetView." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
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
    let vault = try Vault(root: root)
    _ = try vault.create("메모.md", text: "# 여행 메모\n\n기차 시간 확인")
    for (name, title, age) in [("독서", "12월 독서 목록", -60.0), ("가계", "가계부 정리 방법", 60)] {
      let file = try vault.create(name + ".md", text: "# \(title)\n\n다시 읽을 문장")
      try FileManager.default.setAttributes(
        [.modificationDate: Date().addingTimeInterval(-age)],
        ofItemAtPath: root.appending(path: file.path).path)
    }
    window.titlebarAppearsTransparent = true
    let host = NSHostingView(rootView: LibraryView(model: model))
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    await model.connect(root, preferred: "메모.md")
    for _ in 0..<150 where model.current != "메모.md" || model.indexing {
      try await Task.sleep(for: .milliseconds(20))
    }
    await model.createWorkbook(named: "예산")
    let session = try XCTUnwrap(model.spreadsheet)
    session.paste("항목\t금액\t비율\n교통\t42000\t=B2/B4\n식비\t58000\t=B3/B4\n합계\t=SUM(B2:B3)")
    XCTAssertTrue(session.go(to: "B2:B4"))
    session.toggleNumber(.currency)
    XCTAssertTrue(session.go(to: "C2:C3"))
    session.toggleNumber(.percent)
    XCTAssertTrue(session.go(to: "A1:C1"))
    session.toggleBold()
    session.addSheet()
    session.useSheet(0)
    func grids(_ view: NSView) -> [SheetGridContainer] {
      (view as? SheetGridContainer).map { [$0] } ?? view.subviews.flatMap(grids)
    }
    for (width, folders) in [(1260.0, true), (840.0, false)] {
      model.preferences.showFolders = folders
      window.setContentSize(NSSize(width: width, height: 820))
      try await Task.sleep(for: .milliseconds(600))
      host.layoutSubtreeIfNeeded()
      let grid = try XCTUnwrap(grids(host).first)
      XCTAssertEqual(grids(host).count, 1)
      XCTAssertGreaterThan(grid.frame.height, 500)
      XCTAssertGreaterThan(grid.frame.width, 450)
      XCTAssertGreaterThan(grid.grid.frame.height, 5000)
      XCTAssertEqual(grid.grid.canvas.frame, grid.scroll.contentView.bounds)
      let picture = try XCTUnwrap(grid.bitmapImageRepForCachingDisplay(in: grid.bounds))
      grid.cacheDisplay(in: grid.bounds, to: picture)
      let header = NSRect(x: 48, y: 0, width: 300, height: 26)
      let cells = NSRect(x: 160, y: 30, width: 110, height: 90)
      XCTAssertGreaterThan(inkedPixels(in: header, of: picture, width: grid.bounds.width), 40)
      XCTAssertGreaterThan(inkedPixels(in: cells, of: picture, width: grid.bounds.width), 200)
      if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
        for (name, look) in [("Light", NSAppearance.Name.aqua), ("Dark", .darkAqua)] {
          window.appearance = NSAppearance(named: look)
          try await Task.sleep(for: .milliseconds(300))
          let frame = try XCTUnwrap(host.superview)
          let bitmap = try XCTUnwrap(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
          frame.cacheDisplay(in: frame.bounds, to: bitmap)
          let folder = URL(fileURLWithPath: output)
          try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
          try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            .write(to: folder.appending(path: "Sheet-\(name)-\(Int(width)).png"))
        }
      }
    }
    let saved = await model.flush()
    XCTAssertTrue(saved)
    if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
      let copy = URL(fileURLWithPath: output).appending(path: "Sheet.xlsx")
      try Data(contentsOf: root.appending(path: "예산.xlsx")).write(to: copy)
    }
  }

  private func inkedPixels(in rect: NSRect, of picture: NSBitmapImageRep, width: CGFloat) -> Int {
    let scale = CGFloat(picture.pixelsWide) / width
    func brightness(_ x: Int, _ y: Int) -> CGFloat {
      picture.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)?.brightnessComponent ?? 0
    }
    let base = brightness(Int((rect.minX + 4) * scale), Int((rect.minY + 4) * scale))
    var count = 0
    for y in Int(rect.minY * scale)..<Int(rect.maxY * scale) {
      for x in Int(rect.minX * scale)..<Int(rect.maxX * scale)
      where abs(brightness(x, y) - base) > 0.3 { count += 1 }
    }
    return count
  }
}
