import AppKit
import FolioAgent
import FolioCore
import FolioSheets
import FolioStrings
import SwiftUI
import WebKit
import XCTest

@testable import FolioApp

private final class ActiveWindow: NSWindow {
  override var isKeyWindow: Bool { true }
  override var isMainWindow: Bool { true }
}

/// Takes the pictures of the README when `FOLIO_README` names a folder for them.
@MainActor final class ReadmeScreenshotTests: XCTestCase {
  private var output = URL(fileURLWithPath: "/")

  func testTakesTheReadmePictures() async throws {
    guard let folder = ProcessInfo.processInfo.environment["FOLIO_README"] else {
      throw XCTSkip("Set FOLIO_README to a folder to take the pictures")
    }
    output = URL(fileURLWithPath: folder)
    let language = Language.current
    defer { Language.use(language) }
    _ = NSApplication.shared
    let domain = "FolioReadme." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    model.preferences.language = "en"
    model.preferences.showFolders = true
    model.preferences.showSuccessMessages = false
    let window = ActiveWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1320, height: 820),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.appearance = NSAppearance(named: .aqua)
    defer {
      window.contentView = nil
      window.orderOut(nil)
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    let root = base.appending(path: "Notes")
    try fill(root)
    model.mainWindow = window
    window.contentView = NSHostingView(
      rootView: Localized(model.preferences) { LibraryView(model: model) })
    window.orderBackOnBuiltInDisplay()
    await model.connect(root, preferred: "Travel/Three Days in Kyoto.md")
    try await Task.sleep(for: .seconds(2))
    model.togglePin("Travel/Three Days in Kyoto.md")
    try await take(window, "notes")

    await model.select("Work/Q4 Budget.xlsx")
    let workbook = try XCTUnwrap(model.spreadsheet)
    let host = try XCTUnwrap(window.contentView)
    func sheetGrid(in view: NSView) -> SheetGridDocument? {
      (view as? SheetGridDocument) ?? view.subviews.lazy.compactMap(sheetGrid).first
    }
    let first = try XCTUnwrap(CellAddress("A1"))
    let last = try XCTUnwrap(CellAddress("F15"))
    for _ in 0..<60 {
      host.layoutSubtreeIfNeeded()
      if let grid = sheetGrid(in: host),
        grid.visibleRect.contains(grid.metrics.selectionRect(from: first, to: last))
      {
        break
      }
      try await Task.sleep(for: .milliseconds(50))
    }
    let grid = try XCTUnwrap(sheetGrid(in: host))
    XCTAssertTrue(workbook.go(to: "E8"))
    XCTAssertEqual(workbook.formula, "=SUM(E2:E7)")
    XCTAssertEqual(workbook.values[workbook.selection], .number(45920))
    XCTAssertEqual(workbook.values[last], .text("On plan"))
    try await take(window, "spreadsheet")
    XCTAssertTrue(grid.visibleRect.contains(grid.metrics.selectionRect(from: first, to: last)))
    let file = try workbook.vault.readWorkbook(workbook.path)
    try file.bytes.write(to: output.appending(path: "Q4-Budget.xlsx"))
    await model.select("Work/Sales Dashboard.html")
    try await take(window, "artifact", after: 2.5)

    await model.select("Work/Release Plan.md")
    model.setMode(.visual)
    window.appearance = NSAppearance(named: .darkAqua)
    try await take(window, "dark", after: 5)
    window.appearance = NSAppearance(named: .aqua)
    model.setMode(.reading)

    model.perform(.quick)
    try await Task.sleep(for: .milliseconds(500))
    let field = try XCTUnwrap(window.firstResponder as? NSTextView)
    field.insertText("#", replacementRange: field.selectedRange())
    try await take(window, "tags")
    field.insertText(".", replacementRange: NSRange(location: 0, length: field.string.utf16.count))
    try await take(window, "file-types")
    model.search = nil

    let home = base.appending(path: "home")
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    for path in [".cursor", ".gemini/antigravity", ".config/opencode"] {
      try FileManager.default.createDirectory(
        at: home.appending(path: path), withIntermediateDirectories: true)
    }
    // Stands for the command line tools, without any server registered.
    let tool = home.appending(path: "agent")
    try Data("#!/bin/sh\necho '[]'\n".utf8).write(to: tool)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
    let installer = AgentInstaller(
      home: home, tools: [.codex: tool, .claudeCode: tool, .grok: tool], searchesSystem: false)
    let settings = SettingsWindow(model: model, installer: installer)
    settings.appearance = NSAppearance(named: .aqua)
    settings.setContentSize(NSSize(width: 860, height: 820))
    settings.contentView = NSHostingView(
      rootView: SettingsView(model: model, installer: installer, page: .agent))
    settings.orderBackOnBuiltInDisplay()
    try await take(settings, "mcp", after: 2)
    settings.setContentSize(NSSize(width: 820, height: 600))
    settings.contentView = NSHostingView(
      rootView: SettingsView(model: model, installer: installer, page: .files))
    try await take(settings, "file-opening")
    settings.close()
  }

  private func take(_ window: NSWindow, _ name: String, after delay: Double = 1.2) async throws {
    try await Task.sleep(for: .seconds(delay))
    let frame = try XCTUnwrap(window.contentView?.superview)
    let bitmap = try XCTUnwrap(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
    frame.cacheDisplay(in: frame.bounds, to: bitmap)
    // Web content is drawn by another process, so it needs a picture of its own.
    if let web = Self.webView(in: frame) {
      let picture = try await web.takeSnapshot(configuration: nil)
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
      picture.draw(in: web.convert(web.bounds, to: nil))
      NSGraphicsContext.restoreGraphicsState()
    }
    // A window in the background draws these gray.
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let buttons: [(NSWindow.ButtonType, NSColor)] = [
      (.closeButton, NSColor(srgbRed: 1, green: 0.37, blue: 0.34, alpha: 1)),
      (.miniaturizeButton, NSColor(srgbRed: 1, green: 0.74, blue: 0.18, alpha: 1)),
      (.zoomButton, NSColor(srgbRed: 0.16, green: 0.79, blue: 0.25, alpha: 1)),
    ]
    for (type, color) in buttons {
      guard let button = window.standardWindowButton(type) else { continue }
      let place = button.convert(button.bounds, to: nil)
      let side = min(place.width, place.height)
      color.setFill()
      NSBezierPath(
        ovalIn: NSRect(
          x: place.midX - side / 2, y: place.midY - side / 2, width: side, height: side)
      ).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
      .write(to: output.appending(path: name + ".png"))
  }

  private static func webView(in view: NSView) -> WKWebView? {
    (view as? WKWebView) ?? view.subviews.lazy.compactMap(webView).first
  }

  private func fill(_ root: URL) throws {
    let day = 86400.0
    let files: [(String, Double, String)] = [
      (
        "Travel/Three Days in Kyoto.md", 0,
        """
        # Three Days in Kyoto

        This trip is for walking slowly. ==One neighborhood a day==, and longer stays where we like it.

        ![[kyoto.png]]

        > [!tip] Before you go
        > Buy the train ticket from Kansai Airport early. The first train leaves at `06:30`.

        - [x] Confirm the hotel
        - [ ] Reserve the train to Kyoto Station
        - [ ] Pack two rolls of film

        | Day | Neighborhood | Places |
        | --- | --- | --- |
        | January 8 | Arashiyama | Bamboo grove, Togetsukyo |
        | January 9 | Higashiyama | Kiyomizu-dera, Ninenzaka |

        See [[Kyoto Food Map]]. #travel #japan
        """
      ),
      (
        "Travel/Kyoto Food Map.md", 1,
        "# Kyoto Food Map\n\nA soba shop with a view of the river. Arrive before 11.\n\n#travel #food"
      ),
      (
        "Work/Release Plan.md", 0.2,
        """
        # Release Plan

        Ship small changes every week. The checks run before each release.

        ```mermaid
        flowchart LR
            A[Edit note] --> B{Changed elsewhere}
            B -->|No| C[Save to file]
            B -->|Yes| D[Keep a copy]
        ```

        ```swift
        let note = try vault.read("Release Plan.md")
        print(note.version)
        ```

        1. Run the tests
        2. Write the release notes

        #work #release
        """
      ),
      (
        "Work/Weekly Review.md", 2,
        "# Weekly Review\n\nThree things that went well, and one to change next week.\n\n#work"
      ),
      (
        "Reading/Books for This Year.md", 5,
        "# Books for This Year\n\nOne book a month, and the sentences worth keeping.\n\n#reading"
      ),
      (
        "Personal/Weekend Walk.md", 36,
        "# Weekend Walk\n\nWaited by the river until the light turned gold.\n\n#photo"
      ),
    ]
    func place(_ path: String, _ data: Data, age: Double) throws {
      let file = root.appending(path: path)
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(to: file)
      try FileManager.default.setAttributes(
        [.modificationDate: Date().addingTimeInterval(-age * day)], ofItemAtPath: file.path)
    }
    for (path, age, text) in files { try place(path, Data(text.utf8), age: age) }
    try place("Travel/kyoto.png", picture(), age: 3)
    try place("Work/Q4 Budget.xlsx", budget(), age: 0.1)
    try place("Work/Sales Dashboard.html", Data(Self.dashboard.utf8), age: 0.05)
    let vault = try Vault(root: root)
    _ = try vault.addAttachment(
      "Travel/Train Schedule.csv", data: Data("Origin,Destination,Time\nKansai,Kyoto,06:30".utf8))
    _ = try vault.addAttachment(
      "Work/Release Checklist.json", data: Data(#"{"version":"1.0","approved":false}"#.utf8))
    _ = try vault.addAttachment("Travel/Kyoto Guide.pdf", data: PDFReaderTests.samplePDF())
  }

  private func budget() throws -> Data {
    var sheet = Worksheet(name: "Budget")
    let rows: [[String]] = [
      ["Category", "October", "November", "December", "Total", "Share"],
      ["Hosting", "1200", "1260", "1310"], ["Design", "3400", "2900", "3100"],
      ["Marketing", "5200", "6100", "7400"], ["Research", "2100", "2100", "2600"],
      ["Travel", "900", "1450", "600"], ["Equipment", "1800", "300", "2200"],
    ]
    func style(bold: Bool = false, number: SheetFormat.Number = .automatic) -> Int {
      var format = SheetFormat()
      format.bold = bold
      format.number = number
      return format.index
    }
    for (row, values) in rows.enumerated() {
      for (column, value) in values.enumerated() {
        let address = CellAddress(row: row, column: column)
        sheet.cells[address] = value
        sheet.styles[address] = style(
          bold: row == 0, number: row == 0 || column == 0 ? .automatic : .number)
      }
      if row > 0 {
        sheet.cells[CellAddress(row: row, column: 4)] = "=SUM(B\(row + 1):D\(row + 1))"
        sheet.cells[CellAddress(row: row, column: 5)] = "=E\(row + 1)/E8"
        sheet.styles[CellAddress(row: row, column: 4)] = style(number: .number)
        sheet.styles[CellAddress(row: row, column: 5)] = style(number: .percent)
      }
    }
    for (column, letter) in ["", "B", "C", "D", "E"].enumerated() {
      let address = CellAddress(row: 7, column: column)
      sheet.cells[address] = column == 0 ? "Total" : "=SUM(\(letter)2:\(letter)7)"
      sheet.styles[address] = style(bold: true, number: column == 0 ? .automatic : .number)
    }
    sheet.cells[CellAddress(row: 7, column: 5)] = "=SUM(F2:F7)"
    sheet.styles[CellAddress(row: 7, column: 5)] = style(bold: true, number: .percent)
    let summary = [
      ["Month", "Plan", "Actual", "Remaining", "Used", "Status"],
      ["October", "15000", "=B8"], ["November", "15000", "=C8"],
      ["December", "16000", "=D8"], ["Quarter", "=SUM(B12:B14)", "=E8"],
    ]
    for (index, values) in summary.enumerated() {
      let row = 10 + index
      let line = row + 1
      let fields =
        index == 0
        ? values
        : values + [
          "=B\(line)-C\(line)", "=C\(line)/B\(line)", "=IF(C\(line)>B\(line),\"Over\",\"On plan\")",
        ]
      for (column, value) in fields.enumerated() {
        let address = CellAddress(row: row, column: column)
        sheet.cells[address] = value
        let number: SheetFormat.Number =
          index == 0 || column == 0 || column == 5 ? .automatic : column == 4 ? .percent : .number
        sheet.styles[address] = style(
          bold: index == 0 || index == summary.count - 1, number: number)
      }
    }
    sheet.columnWidths = [0: 18, 1: 15, 2: 15, 3: 15, 4: 15, 5: 15]
    let chart = SheetChart(
      kind: .column, first: CellAddress("A11")!, last: CellAddress("C14")!, hasHeader: true,
      hasCategories: true)
    sheet.drawings = [
      SheetDrawing(
        content: .chart(chart), frame: CGRect(x: 1, y: 411, width: 697, height: 210),
        text: "Monthly spending")
    ]
    var workbook = Workbook(sheets: [sheet])
    for row in [0, 7, 10, 14] {
      let header = row == 0 || row == 10
      for column in 0...5 {
        let address = CellAddress(row: row, column: column)
        var format = sheet.styles[address].map { workbook.format(for: $0) } ?? SheetFormat()
        format.fill = header ? 0x226856 : 0xDFEFE8
        format.textColor = header ? 0xFFFFFF : 0x173B34
        format.vertical = .center
        if header && column > 0 { format.alignment = .right }
        if !header { format.borders.top = SheetBorder(color: 0x8CA99D) }
        let style = workbook.styleIndex(for: format)
        workbook.sheets[0].styles[address] = style
      }
    }
    return try XLSXCodec.encode(workbook)
  }

  /// Hills and a river at sunset, so that the README needs no photograph.
  private func picture() throws -> Data {
    let size = NSSize(width: 1400, height: 560)
    let image = NSImage(size: size, flipped: false) { frame in
      func color(_ hex: Int) -> NSColor {
        NSColor(
          srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
          blue: CGFloat(hex & 255) / 255, alpha: 1)
      }
      NSGradient(colors: [color(0xF9C784), color(0xF28F6B), color(0x6D6A9C)])?
        .draw(in: frame, angle: 90)
      color(0xFFF1D0).setFill()
      NSBezierPath(ovalIn: NSRect(x: 930, y: 250, width: 130, height: 130)).fill()
      let hills: [(Int, Double, Double, Double)] = [
        (0x8A6F9A, 230, 60, 0.006), (0x5C5580, 170, 50, 0.009), (0x35395F, 100, 38, 0.013),
      ]
      for (index, hill) in hills.enumerated() {
        let path = NSBezierPath()
        path.move(to: .zero)
        for x in stride(from: 0.0, through: 1400, by: 10) {
          let y = hill.1 + sin(x * hill.3 + Double(index) * 2) * hill.2 + sin(x * 0.021) * 10
          path.line(to: NSPoint(x: x, y: y))
        }
        path.line(to: NSPoint(x: 1400, y: 0))
        path.close()
        color(hill.0).setFill()
        path.fill()
      }
      return true
    }
    let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
    return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
  }

  private static let dashboard = """
    <!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>Sales Dashboard</title>
    <meta name="claude:search" content="A sales dashboard with monthly revenue and regions.">
    <style>
    body{margin:0;background:#fff;color:#16202b;font:15px/1.5 -apple-system,sans-serif}
    header{background:#163b36;color:#fff;padding:34px 40px 30px}h1{margin:0;font-size:32px}
    header p{margin:6px 0 0;opacity:.75}.k{display:grid;grid-template-columns:repeat(3,1fr);gap:28px;padding:28px 40px}
    .k b{display:block;font-size:30px;line-height:1.2}.k span{color:#5d6b78}.k i{font-style:normal;color:#c2552b;font-weight:600}
    section{padding:4px 40px 30px}h2{font-size:18px;margin:0 0 12px}
    .r{display:grid;grid-template-columns:110px 1fr 60px;gap:12px;align-items:center;margin:9px 0}
    .r div{background:#e9efee;height:18px;border-radius:4px}.r u{display:block;height:18px;border-radius:4px;background:#2f7d6b}
    .r:nth-child(2) u{background:#d9693b}.r em{font-style:normal;text-align:right}
    </style></head><body><header><h1>Revenue grew 18% this quarter</h1><p>Sample data, October to December</p></header>
    <div class="k"><div><b>$482K</b><span>Revenue</span> <i>+18%</i></div><div><b>1,940</b><span>Orders</span> <i>+11%</i></div><div><b>4.6%</b><span>Conversion</span> <i>+0.4</i></div></div>
    <section><h2>Revenue by month</h2><svg viewBox="0 0 700 190" width="100%"><g stroke="#dfe6e5"><path d="M0 40H700M0 95H700M0 150H700"/></g>
    <path d="M0 140 L70 128 L140 132 L210 108 L280 112 L350 88 L420 94 L490 66 L560 70 L630 44 L700 30 V180 H0Z" fill="#2f7d6b" opacity=".13"/>
    <path d="M0 140 L70 128 L140 132 L210 108 L280 112 L350 88 L420 94 L490 66 L560 70 L630 44 L700 30" fill="none" stroke="#2f7d6b" stroke-width="3"/></svg></section>
    <section><h2>Revenue by region</h2><div class="r"><span>Americas</span><div><u style="width:82%"></u></div><em>$198K</em></div>
    <div class="r"><span>Europe</span><div><u style="width:61%"></u></div><em>$148K</em></div>
    <div class="r"><span>Asia Pacific</span><div><u style="width:56%"></u></div><em>$136K</em></div></section></body></html>
    """
}
