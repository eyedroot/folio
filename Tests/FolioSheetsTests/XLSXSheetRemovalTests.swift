import CoreGraphics
import XCTest

@testable import FolioSheets

final class XLSXSheetRemovalTests: XCTestCase {
  private let png = Data(
    base64Encoded:
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/aXcAAAAASUVORK5CYII="
  )!

  private func workbook() throws -> Workbook {
    var first = Worksheet(name: "First", cells: [CellAddress("A1")!: "removed value"])
    first.drawings = [
      SheetDrawing(content: .image(png), frame: CGRect(x: 10, y: 10, width: 20, height: 20)),
      SheetDrawing(
        content: .chart(
          SheetChart(
            kind: .column, first: CellAddress("A1")!, last: CellAddress("B2")!,
            hasHeader: false, hasCategories: false)),
        frame: CGRect(x: 30, y: 40, width: 200, height: 100), text: "Test"),
    ]
    let second = Worksheet(name: "Second", cells: [CellAddress("A1")!: "preserved value"])
    let third = Worksheet(name: "Third", cells: [CellAddress("A1")!: "third value"])
    return try XLSXCodec.decode(XLSXCodec.encode(Workbook(sheets: [first, second, third])))
  }

  func testDeleteReopenAndRestoreWithDrawingAssets() throws {
    var book = try workbook()
    let original = try XLSXCodec.readArchive(XLSXCodec.encode(book))
    let firstPath = book.sheets[0].partPath
    let secondPath = book.sheets[1].partPath
    let removed = try XCTUnwrap(book.removeSheet(at: 0))
    book.sheets[0].name = "Renamed"
    book.sheets.swapAt(0, 1)
    let saved = try XLSXCodec.encode(book)
    let parts = try XLSXCodec.readArchive(saved)
    XCTAssertNil(parts[firstPath])
    XCTAssertEqual(parts[secondPath], original[secondPath])
    XCTAssertFalse(parts.keys.contains { $0.hasPrefix("xl/drawings/folio-") })
    XCTAssertFalse(parts.keys.contains { $0.hasPrefix("xl/media/folio-") })
    XCTAssertFalse(parts.keys.contains { $0.hasPrefix("xl/charts/folio-") })
    let reopened = try XLSXCodec.decode(saved)
    XCTAssertEqual(reopened.sheets.map(\.name), ["Third", "Renamed"])
    XCTAssertEqual(reopened.sheets[1].cells[CellAddress("A1")!], "preserved value")
    XCTAssertTrue(book.restoreSheet(removed, at: 0))
    let restored = try XLSXCodec.decode(XLSXCodec.encode(book))
    XCTAssertEqual(restored.sheets.map(\.name), ["First", "Third", "Renamed"])
    XCTAssertEqual(restored.sheets[0].cells[CellAddress("A1")!], "removed value")
    XCTAssertEqual(restored.sheets[0].drawings, removed.drawings)
  }

  func testOnlyOriginalCanBeRemovedWhenNewSheetExists() throws {
    var book = try XLSXCodec.decode(XLSXCodec.encode(Workbook()))
    book.sheets[0].cells[CellAddress("A1")!] = "old"
    book.sheets.append(Worksheet(name: "Added", cells: [CellAddress("A1")!: "new"]))
    XCTAssertNotNil(book.removeSheet(at: 0))
    let reopened = try XLSXCodec.decode(XLSXCodec.encode(book))
    XCTAssertEqual(reopened.sheets.map(\.name), ["Added"])
    XCTAssertEqual(reopened.sheets[0].cells[CellAddress("A1")!], "new")
  }

  func testCannotRemoveLastOrUnsafeAndPlainArrayRemovalIsRejected() throws {
    var one = Workbook()
    XCTAssertNil(one.removeSheet(at: 0))
    var book = try workbook()
    book.sheets[1].cells[CellAddress("A1")!] = "=First!A1"
    XCTAssertNil(book.removeSheet(at: 0))
    book.sheets[1].cells[CellAddress("A1")!] = "preserved"
    book.usesFolioStyles = false
    XCTAssertNil(book.removeSheet(at: 0))
    book.usesFolioStyles = true
    book.sheets.remove(at: 0)
    XCTAssertThrowsError(try XLSXCodec.encode(book))
  }

  func testRestoringADeletedSheetRequiresItsIdentityAndUniqueName() throws {
    var book = try workbook()
    let first = try XCTUnwrap(book.removeSheet(at: 0))
    var impostor = Worksheet(name: first.name)
    impostor.partPath = first.partPath
    XCTAssertFalse(book.restoreSheet(impostor, at: 0))
    book.sheets[0].name = first.name
    XCTAssertFalse(book.restoreSheet(first, at: 0))
    book.sheets[0].name = "Second"
    XCTAssertTrue(book.restoreSheet(first, at: 0))
    XCTAssertFalse(book.restoreSheet(first, at: 0))
  }

  func testDeletingSharedDrawingReferenceIsRejected() throws {
    var book = try workbook()
    let drawing = try XCTUnwrap(book.sheets[0].drawingPartPath)
    let second = book.sheets[1].partPath
    let relPath = XLSXCodec.relationshipFile(for: second)
    let rels = """
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="/\(drawing)"/></Relationships>
      """
    book.parts[relPath] = Data(rels.utf8)
    XCTAssertNotNil(book.removeSheet(at: 0))
    XCTAssertThrowsError(try XLSXCodec.encode(book))
  }
  func testDeletingWithRootRelationshipToSheetIsRejected() throws {
    var book = try workbook()
    let root = try XCTUnwrap(book.parts["_rels/.rels"])
    let xml = try XLSXCodec.document(root)
    let relationship = XMLElement(name: "Relationship")
    XLSXCodec.setAttribute(relationship, "Id", "unknown")
    XLSXCodec.setAttribute(relationship, "Type", "https://example.test/reference")
    XLSXCodec.setAttribute(relationship, "Target", book.sheets[0].partPath)
    try XCTUnwrap(xml.rootElement()).addChild(relationship)
    book.parts["_rels/.rels"] = xml.xmlData(options: [.nodePreserveAll])
    XCTAssertNotNil(book.removeSheet(at: 0))
    XCTAssertThrowsError(try XLSXCodec.encode(book))
  }

  func testReplacingDrawingWithRootRelationshipIsRejected() throws {
    var book = try workbook()
    let drawing = try XCTUnwrap(book.sheets[0].drawingPartPath)
    let root = try XCTUnwrap(book.parts["_rels/.rels"])
    let xml = try XLSXCodec.document(root)
    let relationship = XMLElement(name: "Relationship")
    XLSXCodec.setAttribute(relationship, "Id", "drawing")
    XLSXCodec.setAttribute(relationship, "Type", "https://example.test/reference")
    XLSXCodec.setAttribute(relationship, "Target", drawing)
    try XCTUnwrap(xml.rootElement()).addChild(relationship)
    book.parts["_rels/.rels"] = xml.xmlData(options: [.nodePreserveAll])
    book.sheets[0].drawings[0].frame.origin.x += 5
    XCTAssertThrowsError(try XLSXCodec.encode(book))
  }

}
