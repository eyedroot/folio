import AppKit
import FolioCore
import FolioSheets
import XCTest

@testable import FolioApp

@MainActor final class SheetFormatChangeTests: XCTestCase {
  func testPatchChangesOnlyChosenAttributesAcrossDifferentFormats() {
    var first = SheetFormat()
    first.bold = true
    first.fill = 0xFAAA00
    first.borders.left = SheetBorder(line: .dashed, color: 0x112233)
    var second = SheetFormat()
    second.italic = true
    second.fill = 0x00AAFF
    second.number = .currency
    var patch = SheetFormatChange()
    patch.textColor = .some(0x123456)
    patch.underline = true
    let a1 = CellAddress("A1")!
    let b1 = CellAddress("B1")!
    patch.apply(to: &first, at: a1, from: a1, to: b1)
    patch.apply(to: &second, at: b1, from: a1, to: b1)
    XCTAssertEqual(first.fill, 0xFAAA00)
    XCTAssertEqual(second.fill, 0x00AAFF)
    XCTAssertTrue(first.bold)
    XCTAssertTrue(second.italic)
    XCTAssertEqual(second.number, .currency)
    XCTAssertEqual(first.borders.left, SheetBorder(line: .dashed, color: 0x112233))
    XCTAssertTrue(first.underline)
    XCTAssertTrue(second.underline)
    XCTAssertEqual(first.textColor, 0x123456)
    XCTAssertEqual(second.textColor, 0x123456)
  }

  func testResetAndExplicitDefaultColorAreDistinctFromNoChange() {
    let address = CellAddress("A1")!
    var format = SheetFormat()
    format.fill = 0xFF0000
    format.textColor = 0x0000FF
    format.bold = true
    var patch = SheetFormatChange()
    patch.fill = .some(nil)
    patch.apply(to: &format, at: address, from: address, to: address)
    XCTAssertNil(format.fill)
    XCTAssertEqual(format.textColor, 0x0000FF)
    XCTAssertTrue(format.bold)
    patch = SheetFormatChange()
    patch.reset = true
    patch.italic = true
    patch.apply(to: &format, at: address, from: address, to: address)
    var expected = SheetFormat()
    expected.italic = true
    XCTAssertEqual(format, expected)
  }

  func testBorderPresetsComposeAndUseFinalLineAndColor() {
    let first = CellAddress("A1")!
    let last = CellAddress("B2")!
    var patch = SheetFormatChange()
    patch.borderPresets = [.outside, .inside]
    patch.border = SheetBorder(line: .double, color: 0x123456)
    for row in 0...1 {
      for column in 0...1 {
        var format = SheetFormat()
        patch.apply(to: &format, at: CellAddress(row: row, column: column), from: first, to: last)
        XCTAssertEqual(format.borders.top, patch.border)
        XCTAssertEqual(format.borders.bottom, patch.border)
        XCTAssertEqual(format.borders.left, patch.border)
        XCTAssertEqual(format.borders.right, patch.border)
      }
    }
    patch.borderPresets.append(.none)
    var cleared = SheetFormat()
    patch.apply(to: &cleared, at: first, from: first, to: last)
    XCTAssertEqual(cleared.borders, SheetBorders())
  }

  func testRangePatchHasOneUndoAndPersistsAfterReopen() async throws {
    _ = NSApplication.shared
    let base = FileManager.default.temporaryDirectory.appending(
      path: "FolioFormat-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let root = base.appending(path: "vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let session = try await SpreadsheetSession.create(vault: vault, path: "book.xlsx")
    session.toggleBold()
    session.select(CellAddress("B1")!)
    session.toggleItalic()
    session.select(CellAddress("A1")!)
    session.select(CellAddress("B1")!, extending: true)
    var patch = SheetFormatChange()
    patch.fill = .some(0xFFDD00)
    patch.borderPresets = [.outside]
    let first = session.topLeft
    let last = session.bottomRight
    XCTAssertTrue(
      session.formatRange { format, address in
        patch.apply(to: &format, at: address, from: first, to: last)
      })
    XCTAssertEqual(session.format(at: first).fill, 0xFFDD00)
    XCTAssertEqual(session.format(at: last).fill, 0xFFDD00)
    XCTAssertTrue(session.format(at: first).bold)
    XCTAssertTrue(session.format(at: last).italic)
    session.undo.undo()
    XCTAssertNil(session.format(at: first).fill)
    XCTAssertNil(session.format(at: last).fill)
    XCTAssertNil(session.format(at: first).borders.top)
    XCTAssertTrue(session.format(at: first).bold)
    XCTAssertTrue(session.format(at: last).italic)
    session.undo.redo()
    let saved = await session.flush()
    XCTAssertTrue(saved)
    let reopened = try await SpreadsheetSession.open(vault: vault, path: session.path)
    XCTAssertEqual(reopened.format(at: first).fill, 0xFFDD00)
    XCTAssertEqual(reopened.format(at: last).fill, 0xFFDD00)
    XCTAssertNotNil(reopened.format(at: first).borders.left)
    XCTAssertNotNil(reopened.format(at: last).borders.right)
  }
}
