import XCTest

@testable import FolioCore

final class PDFListingTests: XCTestCase {
  func testPDFListingExcludesAttachmentsAndKeepsThemReadable() throws {
    let root = FileManager.default.temporaryDirectory.appending(
      path: "FolioPDF-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let bytes = Data("%PDF-example".utf8)
    func write(_ path: String, _ contents: Data? = nil) throws {
      let url = root.appending(path: path)
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try (contents ?? bytes).write(to: url)
    }
    for path in [
      "Report.pdf", "Nested/Plan.PDF", "Assets/Attached.pdf", "Nested/Assets/Nested.pdf",
      "Page_files/part.pdf", "Page.files/part2.pdf", ".hidden.pdf", "Note.md",
    ] { try write(path) }
    try write(".obsidian/app.json", Data(#"{"attachmentFolderPath":"./Assets"}"#.utf8))
    let vault = try Vault(root: root)
    let listing = try vault.scan(collectAttachments: true)
    XCTAssertEqual(listing.otherFiles.map(\.path), ["Nested/Plan.PDF", "Report.pdf"])
    XCTAssertEqual(listing.files.map(\.path), ["Note.md"])
    XCTAssertEqual(listing.attachments.uniquePath(named: "Attached.pdf"), "Assets/Attached.pdf")
    XCTAssertEqual(try vault.readPDF("Assets/Attached.pdf"), bytes)
    XCTAssertEqual(try vault.readPDF("Nested/Plan.PDF"), bytes)
    try write(".obsidian/app.json", Data(#"{"attachmentFolderPath":"Assets"}"#.utf8))
    XCTAssertEqual(
      try vault.scan(collectAttachments: true).otherFiles.map(\.path),
      ["Nested/Assets/Nested.pdf", "Nested/Plan.PDF", "Report.pdf"])
    XCTAssertTrue(try vault.scan().otherFiles.isEmpty)
    XCTAssertNil(try vault.scan().attachments.uniquePath(named: "Attached.pdf"))
    XCTAssertTrue("file.PDF".isPDFPath)
    XCTAssertTrue("file.PDF".isOtherDocumentPath)
    XCTAssertFalse("file.pdf.txt".isPDFPath)
  }

  func testPDFReadRejectsUnsafePathsAndNonFiles() throws {
    let root = FileManager.default.temporaryDirectory.appending(
      path: "FolioPDF-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let target = root.appending(path: "target.pdf")
    try Data("test".utf8).write(to: target)
    try FileManager.default.createSymbolicLink(
      at: root.appending(path: "link.pdf"), withDestinationURL: target)
    try FileManager.default.linkItem(at: target, to: root.appending(path: "hard.pdf"))
    try FileManager.default.createDirectory(
      at: root.appending(path: "folder.pdf"), withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    for path in [
      "../target.pdf", ".hidden.pdf", "link.pdf", "hard.pdf", "folder.pdf", "target.txt",
    ] {
      XCTAssertThrowsError(try vault.readPDF(path), path)
    }
  }
}
