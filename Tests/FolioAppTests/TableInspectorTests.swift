import AppKit
import FolioCore
import FolioStrings
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class TableInspectorTests: XCTestCase {
  private final class InspectorWindow: NSWindow {
    override var isKeyWindow: Bool { true }
  }

  private func present(_ inspector: TableInspector, appearance: NSAppearance.Name) -> NSWindow {
    let host = NSHostingView(rootView: inspector.background(Color(nsColor: .windowBackgroundColor)))
    let window = InspectorWindow(
      contentRect: CGRect(origin: .zero, size: host.fittingSize), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: appearance)
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    return window
  }

  private func dismiss(_ window: NSWindow) {
    window.orderOut(nil)
    window.contentView = nil
  }

  private func capture(_ name: String, in window: NSWindow) throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    let host = try XCTUnwrap(window.contentView)
    host.layoutSubtreeIfNeeded()
    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
      to: URL(filePath: output).appending(path: name + ".png"))
  }

  private func click(_ window: NSWindow, x: CGFloat, y: CGFloat) async throws {
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      let event = try XCTUnwrap(
        NSEvent.mouseEvent(
          with: type, location: NSPoint(x: x, y: window.frame.height - y), modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
      window.sendEvent(event)
      try await Task.sleep(for: .milliseconds(type == .leftMouseUp ? 100 : 30))
    }
  }

  func testCellMenuIllustratesDirectionsAndChecksOnlyUniformColors() throws {
    _ = NSApplication.shared
    let range = TableSpan(origin: TableCell(0, 0), rows: 1, columns: 2)
    var style = TableFormat()
    func menu(_ span: TableSpan) -> NSMenu {
      TableSelection(area: span, format: style, rowCount: 3, columnCount: 3)
        .menu(perform: { _ in }, inspect: { _ in })
    }
    func checkedColors() throws -> [String] {
      let choices = try XCTUnwrap(menu(range).item(withTitle: L("Cell Color"))?.submenu)
      return choices.items.filter { $0.state == .on }.map(\.title)
    }
    XCTAssertEqual(try checkedColors(), [L("No Fill")])
    style.setFill(.orange, at: range.origin)
    XCTAssertTrue(try checkedColors().isEmpty)
    style.setFill(.orange, at: TableCell(0, 1))
    XCTAssertEqual(try checkedColors(), [L("Orange")])
    let single = menu(TableSpan(origin: range.origin, rows: 1, columns: 1))
    let directions = [
      L("Add Row Above"), L("Add Row Below"), L("Add Column to the Left"),
      L("Add Column to the Right"),
    ]
    let icons = try directions.map { title in
      try XCTUnwrap(single.item(withTitle: title)?.image?.tiffRepresentation)
    }
    XCTAssertEqual(Set(icons).count, directions.count)
    for title in [L("Merge Right"), L("Merge Down"), L("Delete Row"), L("Delete Column")] {
      XCTAssertNotNil(single.item(withTitle: title)?.image)
    }
    for title in [L("Merge Cells"), L("Unmerge Cells")] {
      XCTAssertNotNil(menu(range).item(withTitle: title)?.image)
    }
  }

  func testSingleCellOpensTableControlsAndPreventsDeletingTheLastRowOrColumn() async throws {
    _ = NSApplication.shared
    let area = TableSpan(origin: TableCell(0, 0), rows: 1, columns: 1)
    var headers = [TableHeader]()
    var commands = [TableCommand]()
    let inspector = TableInspector(
      selection: TableSelection(area: area, format: TableFormat(), rowCount: 1, columnCount: 1),
      shownWidth: 480, maximumWidth: 760, textWidth: 480, placement: nil, alignment: nil,
      tint: Color(nsColor: Preferences.accents[1].color), update: { headers.append($0.header) },
      place: { _ in XCTFail() }, align: { _ in XCTFail() }, perform: { commands.append($0) },
      editBorders: { _ in XCTFail() })
    let window = present(inspector, appearance: .darkAqua)
    defer { dismiss(window) }
    try await Task.sleep(for: .milliseconds(250))
    try capture("Inspector-Dark", in: window)
    try await click(window, x: 90, y: 232)
    try await click(window, x: 268, y: 232)
    XCTAssertEqual(headers, [.both, .none])
    try await click(window, x: 90, y: 104)
    try await click(window, x: 90, y: 313)
    try await click(window, x: 268, y: 313)
    XCTAssertTrue(commands.isEmpty)
    try await click(window, x: 268, y: 190)
    XCTAssertEqual(commands, [.addRowBelow])
  }

  func testTableActionsPreserveTheirSelectionAndResetKeepsMerges() async throws {
    _ = NSApplication.shared
    let language = Language.current
    Language.use("ko")
    defer { Language.use(language) }
    let area = TableSpan(origin: TableCell(1, 1), rows: 1, columns: 2)
    var style = TableFormat().filling(area, with: .blue)
    style.merge(area)
    style.banded = true
    style.header = .both
    let selection = TableSelection(area: area, format: style, rowCount: 4, columnCount: 4)
    var formats = [TableFormat]()
    var commands = [TableCommand]()
    var placements = [MediaAlignment?]()
    var columns = [MediaAlignment?]()
    var scopes = [TableBorderScope]()
    let inspector = TableInspector(
      selection: selection, shownWidth: 595, maximumWidth: 800, textWidth: 595,
      placement: nil, alignment: .left, tint: Color(nsColor: Preferences.accents[1].color),
      update: { formats.append($0) },
      place: { placements.append($0) }, align: { columns.append($0) },
      perform: { commands.append($0) },
      editBorders: { scopes.append($0) })
    let window = present(inspector, appearance: .aqua)
    defer { dismiss(window) }
    try await Task.sleep(for: .milliseconds(250))
    let host = try XCTUnwrap(window.contentView)
    let size = host.fittingSize
    XCTAssertEqual(size.width, 370, accuracy: 0.5)
    XCTAssertLessThanOrEqual(size.height, 450)
    try capture("Inspector-Cells", in: window)
    try await click(window, x: 67, y: 183)
    try await click(window, x: 90, y: 259)
    try await click(window, x: 268, y: 259)
    try await click(window, x: 315, y: 218)
    XCTAssertEqual(commands, [.fill(.red), .unmerge, .align(.center)])
    try await click(window, x: 268, y: size.height - 34)
    try await click(window, x: 300, y: 24)
    var reset = TableFormat()
    reset.merge(area)
    XCTAssertEqual(formats, [reset])

    try await click(window, x: 90, y: 62)
    XCTAssertEqual(host.fittingSize, size)
    try capture("Inspector-Table", in: window)
    try await click(window, x: 90, y: size.height - 34)
    try await click(window, x: 268, y: 190)
    var firstColumn = style
    firstColumn.header = .vertical
    XCTAssertEqual(formats, [reset, firstColumn])
    XCTAssertEqual(scopes, [.cells, .table])

    try await click(window, x: 90, y: 104)
    XCTAssertEqual(host.fittingSize, size)
    try capture("Inspector-Rows", in: window)
    commands.removeAll()
    for y in [190, 232, 313] {
      try await click(window, x: 90, y: CGFloat(y))
      try await click(window, x: 268, y: CGFloat(y))
    }
    XCTAssertEqual(
      commands,
      [.addRowAbove, .addRowBelow, .addColumnLeft, .addColumnRight, .deleteRows, .deleteColumns])

    try await click(window, x: 268, y: 104)
    XCTAssertEqual(host.fittingSize, size)
    try capture("Inspector-Layout", in: window)
    try await click(window, x: 315, y: 246)
    try await click(window, x: 340, y: 282)
    XCTAssertEqual(placements, [.center])
    XCTAssertEqual(columns, [.right])
  }
}
