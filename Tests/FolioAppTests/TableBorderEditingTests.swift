import AppKit
import FolioCore
import FolioStrings
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class TableBorderEditingTests: XCTestCase {
  private let area = TableSpan(origin: TableCell(1, 1), rows: 2, columns: 2)
  private let source = "| A | B | C |\r\n| --- | --- | --- |\r\n| a | b | c |\r\n| d | e | f |"

  private func selection(_ format: TableFormat = TableFormat()) -> TableSelection {
    TableSelection(area: area, format: format, rowCount: 3, columnCount: 3)
  }

  func testMenuOpensTheRequestedScopeWithoutAffectingTheExistingInspector() throws {
    _ = NSApplication.shared
    var opened = [TableBorderScope?]()
    let menu = selection().menu(perform: { _ in XCTFail() }, inspect: { opened.append($0) })
    for title in [L("Cell Borders…"), L("Table Borders…"), L("Edit table")] {
      let item = try XCTUnwrap(menu.item(withTitle: title))
      XCTAssertTrue(item.isEnabled)
      menu.performActionForItem(at: menu.index(of: item))
    }
    XCTAssertEqual(opened, [.cells, .table, nil])
  }

  func testDraftPreservesIndividualSettingsWhenChangingTableDefaultsAndResetsIndependently() throws
  {
    var block = try XCTUnwrap(VisualDocument(source).blocks.first)
    let edit = TableBorderEdit(selection(), scope: .table)
    edit.setColor(.palette(.gray))
    edit.setWidth(1.5)
    edit.scope = .outside
    edit.setWidth(4)
    edit.setColor(.ink)
    edit.scope = .table
    XCTAssertTrue(edit.summary.mixedColor)
    XCTAssertTrue(edit.summary.mixedWidth)
    edit.scope = .cells
    edit.setWidth(2)
    edit.setColor(.rgb(0x123456))
    edit.scope = .inside
    edit.setWidth(0)
    XCTAssertEqual(block.markdown, source)
    XCTAssertTrue(edit.apply(to: &block))
    let saved = try XCTUnwrap(VisualDocument(block.markdown).blocks.first)
    XCTAssertEqual(saved.tableFormat.outerBorder, TableBorder(color: .ink, width: 4))
    XCTAssertEqual(saved.tableFormat.innerBorder, TableBorder(color: .palette(.gray), width: 0))
    XCTAssertEqual(saved.tableFormat.border(at: TableCell(1, 0)), TableBorder())
    for cell in area.cells {
      XCTAssertEqual(
        saved.tableFormat.border(at: cell), TableBorder(color: .rgb(0x123456), width: 2))
    }
    let reset = TableBorderEdit(selection(saved.tableFormat), scope: .table)
    reset.reset()
    XCTAssertFalse(reset.summary.mixedColor)
    XCTAssertTrue(reset.format.hasCustomBorders)
    reset.scope = .cells
    reset.reset()
    XCTAssertTrue(reset.apply(to: &block))
    XCTAssertEqual(block.markdown, source)
  }

  func testMixedSelectionChangesOnlyTheRequestedPropertyAndRejectsStaleEdits() throws {
    var style = TableFormat()
    style.setBorder(TableBorder(color: .ink, width: 3), at: area.origin)
    style.setBorder(TableBorder(color: .palette(.blue), width: 4), at: TableCell(2, 1))
    style.setFill(.yellow, at: area.origin)
    var block = try XCTUnwrap(VisualDocument(source).blocks.first)
    XCTAssertTrue(block.setTableFormat(style))
    let edit = TableBorderEdit(selection(style), scope: .cells)
    XCTAssertTrue(edit.summary.mixedWidth)
    XCTAssertTrue(edit.summary.mixedColor)
    edit.setColor(.palette(.green))
    XCTAssertFalse(edit.summary.mixedColor)
    XCTAssertTrue(edit.summary.mixedWidth)
    XCTAssertEqual(edit.format.border(at: area.origin).width, 3)
    XCTAssertEqual(edit.format.border(at: TableCell(2, 1)).width, 4)
    XCTAssertNil(edit.format.border(at: TableCell(1, 2)).width)
    XCTAssertEqual(edit.format.fill(at: area.origin), .yellow)
    block.addTableColumn()
    let saved = block.markdown
    XCTAssertFalse(edit.apply(to: &block))
    XCTAssertEqual(block.markdown, saved)
  }

  func testMergedSelectionAndCustomColorSurviveSeparation() throws {
    var style = TableFormat()
    style.merge(area)
    let edit = TableBorderEdit(selection(style), scope: .cells)
    let color = try XCTUnwrap(
      TableBorderColor(custom: Color(.sRGB, red: 0.2, green: 0.4, blue: 0.8)))
    XCTAssertEqual(color, .rgb(0x3366CC))
    edit.setWidth(0.5)
    edit.setColor(color)
    var split = edit.format
    split.unmerge(at: area.origin)
    for cell in area.cells {
      XCTAssertEqual(split.border(at: cell), TableBorder(color: color, width: 0.5))
    }
    XCTAssertEqual(split.border(at: TableCell(0, 0)), TableBorder())
  }

  func testBorderControlsRenderWithMixedAndIndividualChoices() async throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    _ = NSApplication.shared
    let edit = TableBorderEdit(selection(), scope: .table)
    edit.setColor(.palette(.gray))
    edit.setWidth(1)
    edit.scope = .outside
    edit.setColor(.palette(.blue))
    edit.setWidth(3)
    let panel = TableBorderControls(edit: edit, tint: .teal, cancel: {}, apply: { true })
      .background(Color(nsColor: .windowBackgroundColor))
    let host = NSHostingView(rootView: panel)
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: host.fittingSize),
      styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }
    for (name, look, scope) in [
      ("Outside", NSAppearance.Name.aqua, TableBorderScope.outside),
      ("Mixed", .aqua, .table), ("Cells", .darkAqua, .cells),
    ] {
      window.appearance = NSAppearance(named: look)
      edit.scope = scope
      if scope == .cells {
        edit.setColor(.palette(.orange))
        edit.setWidth(2)
      }
      try await Task.sleep(for: .milliseconds(150))
      host.layoutSubtreeIfNeeded()
      let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
      host.cacheDisplay(in: host.bounds, to: image)
      try XCTUnwrap(image.representation(using: .png, properties: [:])).write(
        to: URL(filePath: output).appending(path: "Borders-Panel-\(name).png"))
    }
  }
}
