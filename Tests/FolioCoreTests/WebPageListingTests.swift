import XCTest

@testable import FolioCore

final class WebPageListingTests: XCTestCase {
  func testPagesAreListedWithoutAttachmentsOrSavedPageParts() throws {
    let root = FileManager.default.temporaryDirectory.appending(
      path: "FolioPages-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    func write(_ path: String, _ text: String = "<p>본문</p>") throws {
      let url = root.appending(path: path)
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(text.utf8).write(to: url)
    }
    for path in [
      "보고서.html", "업무/분석.HTM", "저장한 글.html", "저장한 글_files/frame.html",
      "첨부/메일.html", "업무/첨부/표.html", ".hidden.html",
    ] { try write(path) }
    let vault = try Vault(root: root)
    func pages() throws -> [String] {
      try vault.scan(collectAttachments: true).otherFiles.map(\.path)
    }
    let all = ["보고서.html", "업무/분석.HTM", "업무/첨부/표.html", "저장한 글.html", "첨부/메일.html"]
    XCTAssertEqual(try pages(), all)
    XCTAssertEqual(
      try vault.scan(collectAttachments: true).otherFiles.first?.fileSize, "<p>본문</p>".utf8.count)
    try write(".obsidian/app.json", #"{"attachmentFolderPath": "첨부"}"#)
    XCTAssertEqual(try pages(), all.filter { $0 != "첨부/메일.html" })
    try write(".obsidian/app.json", #"{"attachmentFolderPath": "./첨부"}"#)
    XCTAssertEqual(try pages(), ["보고서.html", "업무/분석.HTM", "저장한 글.html"])
    for everything in ["/", "./"] {
      try write(".obsidian/app.json", #"{"attachmentFolderPath": "\#(everything)"}"#)
      XCTAssertEqual(try pages(), all, everything)
    }
    XCTAssertThrowsError(try vault.webPage("../밖.html"))
    XCTAssertThrowsError(try vault.webPage(".hidden.html"))
    XCTAssertEqual(try vault.webPage("첨부/메일.html").url.lastPathComponent, "메일.html")
  }
}
