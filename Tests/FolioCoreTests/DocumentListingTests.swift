import XCTest

@testable import FolioCore

final class DocumentListingTests: XCTestCase {
  func testSupportedDocumentsAndAttachmentsAreClassified() throws {
    let root = FileManager.default.temporaryDirectory.appending(
      path: "FolioDocuments-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    func write(_ path: String, _ bytes: Data = Data()) throws {
      let url = root.appending(path: path)
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try bytes.write(to: url)
    }
    for path in [
      "note.md", "data.JSON", "old.xls", "table.csv", "photo.png", "sound.mp3",
      "Assets/attached.json", "Page_files/part.csv", "~$temp.xlsx", "slides.pptx", "file.doc",
      "file.docx", "file.rtf", "file.txt", "file.tsv",
    ] { try write(path) }
    try write(".obsidian/app.json", Data(#"{"attachmentFolderPath":"Assets"}"#.utf8))
    let vault = try Vault(root: root)
    let listing = try vault.scan(collectAttachments: true)
    XCTAssertEqual(listing.files.map(\.path), ["note.md"])
    XCTAssertEqual(listing.otherFiles.map(\.path), ["data.JSON", "old.xls", "table.csv"])
    XCTAssertEqual(listing.attachments.uniquePath(named: "attached.json"), "Assets/attached.json")
    for path in [
      "photo.png", "sound.mp3", "slides.pptx", "file.doc", "file.docx", "file.rtf", "file.txt",
      "file.tsv",
    ] {
      XCTAssertNil(path.vaultFileKind)
      XCTAssertThrowsError(try vault.documentURL(path))
    }
    XCTAssertNil("~$temp.xlsx".vaultFileKind)
    XCTAssertEqual("file.JSON".vaultFileKind, .json)
    XCTAssertEqual(
      VaultFileKind.allCases.flatMap(\.extensions),
      ["md", "xlsx", "html", "htm", "pdf", "json", "csv", "xls"])
    XCTAssertFalse("photo.png".isOtherDocumentPath)
    let metadata = NoteMetadata(
      text: "[data](report.json) ![[table.csv]] [old](file.xls) [image](photo.svg)", path: "note.md"
    )
    XCTAssertEqual(metadata.attachments, ["report.json", "table.csv", "file.xls", "photo.svg"])
    let resolver = NoteResolver(listing.otherFiles)
    XCTAssertTrue(resolver.resolve("data", from: "note.md").isEmpty)
  }

  func testTextReadEncodingLimitsAndPathValidation() throws {
    let root = FileManager.default.temporaryDirectory.appending(
      path: "FolioText-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try Data([0xef, 0xbb, 0xbf] + Array("hello".utf8)).write(to: root.appending(path: "bom.json"))
    try (Data([0xff, 0xfe]) + "안녕".data(using: .utf16LittleEndian)!).write(
      to: root.appending(path: "utf16.csv"))
    try Data([0xff]).write(to: root.appending(path: "invalid.json"))
    try Data(count: 16 * 1024 * 1024 + 1).write(to: root.appending(path: "large.json"))
    try Data("x".utf8).write(to: root.appending(path: "file.pdf"))
    try FileManager.default.createDirectory(
      at: root.appending(path: "folder.json"), withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(
      at: root.appending(path: "link.json"), withDestinationURL: root.appending(path: "bom.json"))
    let vault = try Vault(root: root)
    XCTAssertEqual(try vault.readTextDocument("bom.json"), "hello")
    XCTAssertEqual(try vault.readTextDocument("utf16.csv"), "안녕")
    for path in [
      "invalid.json", "large.json", "file.pdf", "../bom.json", "folder.json", "link.json",
    ] {
      XCTAssertThrowsError(try vault.readTextDocument(path), path)
    }
    for path in ["../bom.json", "folder.json", "link.json", "unknown.xyz"] {
      XCTAssertThrowsError(try vault.documentURL(path), path)
    }
  }
}
