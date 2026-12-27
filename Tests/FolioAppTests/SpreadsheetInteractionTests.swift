import AppKit
import FolioCore
import FolioSheets
import FolioStrings
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class SpreadsheetInteractionTests: XCTestCase {
  private final class SheetWindow: NSWindow {
    override var isKeyWindow: Bool { true }
  }

  private func withWorkbook(
    _ run:
      @MainActor (Workspace, SpreadsheetSession, SheetGridDocument, NSWindow) async throws -> Void
  ) async throws {
    _ = NSApplication.shared
    let domain = "FolioSheetInteraction." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "Vault")
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let prefs = Preferences(defaults: defaults)
    prefs.showFolders = true
    prefs.showSuccessMessages = false
    let model = Workspace(preferences: prefs, support: base, isolated: true)
    let window = SheetWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1350, height: 800),
      styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.titlebarAppearsTransparent = true
    window.appearance = NSAppearance(named: .aqua)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    _ = try vault.create("회의.md", text: "# 주간 회의\n\n다음 달 계획")
    _ = try vault.createWorkbook("분기 예산.xlsx", bytes: XLSXCodec.encode(Workbook()))
    model.mainWindow = window
    window.contentView = LibraryView.hostingView(for: model)
    window.orderBackOnBuiltInDisplay()
    await model.connect(root, preferred: "분기 예산.xlsx")
    for _ in 0..<150 where model.spreadsheet?.grid == nil || model.switching || model.indexing {
      try await Task.sleep(for: .milliseconds(20))
    }
    let session = try XCTUnwrap(model.spreadsheet)
    try await Task.sleep(for: .milliseconds(120))
    let grid = try XCTUnwrap(session.grid)
    try await run(model, session, grid, window)
    let saved = await session.flush()
    XCTAssertTrue(saved, session.issue ?? "")
  }

  private func capture(_ window: NSWindow, _ name: String) async throws {
    guard let out = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    try await Task.sleep(for: .milliseconds(220))
    let view = try XCTUnwrap(window.contentView)
    view.layoutSubtreeIfNeeded()
    let image = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: image)
    try XCTUnwrap(image.representation(using: .png, properties: [:])).write(
      to: URL(fileURLWithPath: out).appending(path: name + ".png"))
  }

  private func mouse(
    _ grid: NSView, from first: NSPoint, to last: NSPoint? = nil, count: Int = 1
  ) throws {
    let window = try XCTUnwrap(grid.window)
    @MainActor func event(_ type: NSEvent.EventType, _ point: NSPoint) throws -> NSEvent {
      try XCTUnwrap(
        NSEvent.mouseEvent(
          with: type, location: grid.convert(point, to: nil), modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, eventNumber: 0, clickCount: count, pressure: type == .leftMouseUp ? 0 : 1))
    }
    let down = try event(.leftMouseDown, first)
    XCTAssertTrue(window.contentView?.hitTest(down.locationInWindow) === grid)
    if count == 1 {
      window.postEvent(try event(.leftMouseUp, last ?? first), atStart: true)
      if let last { window.postEvent(try event(.leftMouseDragged, last), atStart: true) }
    }
    window.sendEvent(down)
    if count > 1 { window.sendEvent(try event(.leftMouseUp, first)) }
  }

  private func center(_ label: String, in grid: SheetGridDocument) -> NSPoint {
    let frame = grid.metrics.cellRect(CellAddress(label)!)
    return NSPoint(x: frame.midX, y: frame.midY)
  }

  func testFormulaBarCanSelectWholeColumnsAndRowsByTheirHeaders() async throws {
    try await withWorkbook { _, session, grid, window in
      session.paste("1\t2\n3\t4")
      try self.mouse(grid, from: self.center("D3", in: grid))
      let container = try XCTUnwrap(grid.enclosingScrollView?.superview as? SheetGridContainer)
      let field = try XCTUnwrap(session.formulaField)
      XCTAssertTrue(window.makeFirstResponder(field))
      let text = try XCTUnwrap(window.firstResponder as? NSTextView)
      text.insertText("=SUM(", replacementRange: text.selectedRange())
      try self.mouse(container.columns, from: NSPoint(x: 56, y: 12), to: NSPoint(x: 168, y: 12))
      XCTAssertTrue(window.firstResponder === text)
      XCTAssertEqual(session.formula, "=SUM(A:B")
      XCTAssertEqual(session.selectionLabel, "D3")
      guard window.firstResponder === text else {
        session.cancelFormula()
        return
      }
      text.insertText(")+SUM(", replacementRange: text.selectedRange())
      try self.mouse(container.rows, from: NSPoint(x: 15, y: 13))
      XCTAssertTrue(window.firstResponder === text)
      XCTAssertEqual(session.formula, "=SUM(A:B)+SUM(1:1")
      guard window.firstResponder === text else {
        session.cancelFormula()
        return
      }
      text.insertText(")", replacementRange: text.selectedRange())
      text.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      for _ in 0..<50 where session.values[CellAddress("D3")!] == nil {
        try await Task.sleep(for: .milliseconds(10))
      }
      XCTAssertEqual(session.values[CellAddress("D3")!], .number(13))
    }
  }

  func testFormulaBarClicksAndKeyboardKeepFocusInD1() async throws {
    try await withWorkbook { model, session, grid, window in
      session.paste("1\t2\t3")
      try self.mouse(grid, from: self.center("D1", in: grid))
      XCTAssertEqual(session.selectionLabel, "D1")
      try await Task.sleep(for: .milliseconds(80))
      let field = try XCTUnwrap(session.formulaField)
      XCTAssertTrue(window.makeFirstResponder(field))
      let text = try XCTUnwrap(window.firstResponder as? NSTextView)
      text.insertText("=(", replacementRange: text.selectedRange())
      try self.mouse(grid, from: self.center("A1", in: grid))
      XCTAssertEqual(session.formula, "=(A1")
      XCTAssertEqual(session.selectionLabel, "D1")
      XCTAssertTrue(text === window.firstResponder)
      guard text === window.firstResponder else { return }
      text.insertText("+", replacementRange: text.selectedRange())
      try self.mouse(grid, from: self.center("B1", in: grid))
      text.insertText(")*", replacementRange: text.selectedRange())
      text.doCommand(by: #selector(NSResponder.moveLeft(_:)))
      XCTAssertEqual(text.string, "=(A1+B1)*C1")
      model.perform(.absoluteReference)
      XCTAssertEqual(text.string, "=(A1+B1)*$C$1")
      XCTAssertEqual(grid.references.count, 3)
      try await self.capture(window, "Sheet-Formula-Bar")
      text.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      XCTAssertEqual(session.values[CellAddress("D1")!], .number(9))
      XCTAssertEqual(session.selectionLabel, "D2")
      XCTAssertTrue(window.firstResponder === grid)
      XCTAssertTrue(grid.references.isEmpty)
      try self.mouse(grid, from: self.center("D1", in: grid), count: 2)
      let editing = try XCTUnwrap(grid.activeText)
      let old = editing.string as NSString
      editing.setSelectedRange(old.range(of: "B1"))
      try self.mouse(grid, from: self.center("C1", in: grid))
      XCTAssertEqual(editing.string, "=(A1+C1)*$C$1")
      editing.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
      XCTAssertEqual(session.formula, "=(A1+B1)*$C$1")
      XCTAssertEqual(session.selectionLabel, "D1")
      XCTAssertTrue(window.firstResponder === grid)
    }
  }

  func testInlineReferenceClickKeepsTheFieldEditorAndDoesNotReplaceMarkedText() async throws {
    try await withWorkbook { _, session, grid, window in
      session.paste("1\t2\t3")
      try self.mouse(grid, from: self.center("D1", in: grid))
      grid.beginEditing(replace: true)
      let text = try XCTUnwrap(grid.activeText)
      text.insertText("=", replacementRange: text.selectedRange())
      try self.mouse(grid, from: self.center("A1", in: grid))
      XCTAssertTrue(window.firstResponder === text)
      XCTAssertEqual(text.string, "=A1")
      XCTAssertEqual(session.selectionLabel, "D1")
      text.insertText("+", replacementRange: text.selectedRange())
      text.setMarkedText(
        "한", selectedRange: NSRange(location: 1, length: 0),
        replacementRange: text.selectedRange())
      XCTAssertTrue(text.hasMarkedText())
      let range = text.markedRange()
      let original = text.string
      try self.mouse(grid, from: self.center("C1", in: grid))
      XCTAssertTrue(window.firstResponder === text)
      XCTAssertEqual(text.string, original)
      XCTAssertEqual(text.markedRange(), range)
      XCTAssertEqual(session.selectionLabel, "D1")
      text.unmarkText()
      text.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
      XCTAssertNil(session.sheet.cells[CellAddress("D1")!])
    }
  }

  func testAutoSumAndDragInTheGridKeepOneUndoPerFill() async throws {
    try await withWorkbook { _, session, grid, window in
      session.paste("1\t2\t3\n4\t5\t6\n7\t8\t9")
      try self.mouse(grid, from: self.center("D1", in: grid))
      session.autoSum()
      let editor = try XCTUnwrap(grid.activeText)
      XCTAssertEqual(editor.string, "=SUM(A1:C1)")
      try self.mouse(grid, from: self.center("A1", in: grid), to: self.center("C1", in: grid))
      XCTAssertEqual(editor.string, "=SUM(A1:C1)")
      editor.doCommand(by: #selector(NSResponder.insertTab(_:)))
      XCTAssertEqual(session.values[CellAddress("D1")!], .number(6))
      XCTAssertEqual(session.selectionLabel, "E1")
      try self.mouse(grid, from: self.center("D1", in: grid))
      session.toggleBold()
      let handle = try XCTUnwrap(grid.fillHandle.cursorRect(in: grid))
      try self.mouse(
        grid, from: NSPoint(x: handle.midX, y: handle.midY), to: self.center("D3", in: grid))
      XCTAssertEqual(session.sheet.cells[CellAddress("D2")!], "=SUM(A2:C2)")
      XCTAssertEqual(session.values[CellAddress("D3")!], .number(24))
      XCTAssertTrue(session.format(at: CellAddress("D3")!).bold)
      session.undo.undo()
      XCTAssertNil(session.sheet.cells[CellAddress("D2")!])
      XCTAssertNil(session.sheet.cells[CellAddress("D3")!])
      XCTAssertFalse(session.format(at: CellAddress("D3")!).bold)
      XCTAssertTrue(window.firstResponder === grid)
    }
  }

  func testChartAndAbsoluteImageSurviveEditsReorderingAndReopen() async throws {
    try await withWorkbook { model, session, grid, window in
      session.paste(
        "구분\t예산\t지출\t잔액\n교통\t50\t32\t=B2-C2\n식비\t80\t65\t=B3-C3\n도서\t30\t25\t=B4-C4\n여가\t50\t45\t=B5-C5"
      )
      XCTAssertTrue(session.go(to: "A1:D5"))
      session.applyBorders(.all, border: SheetBorder(color: 0x83A5A0))
      session.applyBorders(.outside, border: SheetBorder(line: .medium, color: 0x177968))
      XCTAssertTrue(session.go(to: "A1:D1"))
      session.setFormat {
        $0.fill = 0x177968
        $0.textColor = 0xFFFFFF
        $0.bold = true
        $0.alignment = .center
        $0.vertical = .center
      }
      session.resizeRow(0, height: 36)
      XCTAssertTrue(session.go(to: "D2:D5"))
      session.setFormat { $0.fill = 0xDFF2E8 }
      XCTAssertTrue(session.go(to: "A1:C5"))
      session.insertChart(.column)
      var chart = try XCTUnwrap(session.selectedDrawing)
      chart.text = "분기 예산과 지출"
      chart.frame = CGRect(x: 8, y: 168, width: 438, height: 248)
      session.updateDrawing(chart)
      session.insertShape(.roundRect)
      var shape = try XCTUnwrap(session.selectedDrawing)
      shape.text = "예산 검토"
      shape.frame = CGRect(x: 490, y: 56, width: 142, height: 55)
      session.updateDrawing(shape)
      let image = NSImage(size: NSSize(width: 64, height: 36))
      image.lockFocus()
      NSColor.systemOrange.setFill()
      NSRect(x: 0, y: 0, width: 64, height: 36).fill()
      image.unlockFocus()
      let input = session.vault.root.deletingLastPathComponent().appending(path: "sample.tiff")
      try XCTUnwrap(image.tiffRepresentation).write(to: input)
      model.chooseImage = { input }
      await model.chooseSheetImage()
      var photo = try XCTUnwrap(session.selectedDrawing)
      guard case .image = photo.content else {
        return XCTFail("The file picker did not insert the image")
      }
      photo.frame = CGRect(x: 490, y: 168, width: 142, height: 80)
      session.updateDrawing(photo)
      session.addSheet()
      XCTAssertTrue(session.renameSheet(0, to: "가계부 '26"))
      XCTAssertTrue(session.renameSheet(1, to: "정산"))
      XCTAssertTrue(session.moveSheet(from: 0, to: 1))
      session.useSheet(1)
      XCTAssertTrue(session.go(to: "D5"))
      try await self.capture(window, "Sheet-Budget-Light")
      window.appearance = NSAppearance(named: .darkAqua)
      try await self.capture(window, "Sheet-Budget-Dark")
      let ok = await session.flush()
      XCTAssertTrue(ok, session.issue ?? "")
      let file = try await SpreadsheetSession.open(vault: session.vault, path: session.path)
      XCTAssertEqual(file.sheetNames, ["정산", "가계부 '26"])
      file.useSheet(1)
      XCTAssertTrue(file.supportsSheetStructure)
      XCTAssertTrue(file.supportsFormatting)
      XCTAssertEqual(file.sheet.drawings, [chart, shape, photo])
      XCTAssertEqual(file.sheet.rowHeights[0], 36)
      XCTAssertEqual(file.format(at: CellAddress("D5")!).fill, 0xDFF2E8)
      XCTAssertEqual(file.format(at: CellAddress("B1")!).borders.top?.line, .medium)
      file.selectHeader(.rows, index: 2)
      file.changeSelection(.rows, inserting: false)
      guard case .chart(let shorter) = file.sheet.drawings.first?.content else {
        return XCTFail("The chart was lost on row deletion")
      }
      XCTAssertEqual(shorter.last, CellAddress("C4"))
      XCTAssertEqual(file.sheet.drawings.last?.frame, photo.frame)
      XCTAssertEqual(file.sheet.cells[CellAddress("D3")!], "=B3-C3")
      file.undo.undo()
      XCTAssertEqual(file.sheet.drawings, [chart, shape, photo])
      file.select(CellAddress("B2")!)
      file.formula = "120"
      XCTAssertTrue(file.renameSheet(1, to: "가계부"))
      XCTAssertTrue(file.moveSheet(from: 1, to: 0))
      let resaved = await file.flush()
      XCTAssertTrue(resaved, file.issue ?? "")
      let reopened = try await SpreadsheetSession.open(vault: session.vault, path: session.path)
      XCTAssertEqual(reopened.sheetNames, ["가계부", "정산"])
      XCTAssertEqual(reopened.values[CellAddress("D2")!], .number(88))
      XCTAssertEqual(reopened.sheet.drawings, [chart, shape, photo])
      if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
        try session.vault.readWorkbook(session.path).bytes.write(
          to: URL(fileURLWithPath: output).appending(path: "Sheet-Budget.xlsx"))
      }
      XCTAssertNotNil(grid.window)
    }
  }
}
