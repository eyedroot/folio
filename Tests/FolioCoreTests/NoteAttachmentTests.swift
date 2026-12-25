import XCTest

@testable import FolioCore

final class NoteAttachmentTests: XCTestCase {
  private func withVault(_ exercise: (Vault, URL) throws -> Void) throws {
    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let root = base.appending(path: "보관함")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: base) }
    try exercise(Vault(root: root), base)
  }

  private func destination(_ markdown: String, from note: String) throws -> String {
    let target = try XCTUnwrap(markdown.split(separator: "(", maxSplits: 1).last?.dropLast())
    return try XCTUnwrap(
      NoteResolver.relativePath(NoteResolver.split(String(target)).path, from: note))
  }

  func testCopiesExternalFileBesideNoteWithoutOverwriting() throws {
    try withVault { vault, base in
      try vault.createFolder("여행")
      let source = base.appending(path: "예약.pdf")
      try Data("원본".utf8).write(to: source)
      let first = try vault.importAttachment(from: source, into: "여행")
      XCTAssertTrue(first.hasPrefix("[예약.pdf]("))
      XCTAssertEqual(try destination(first, from: "여행/일정.md"), "여행/예약.pdf")
      XCTAssertEqual(try Data(contentsOf: vault.root.appending(path: "여행/예약.pdf")), Data("원본".utf8))
      try Data("변경".utf8).write(to: source)
      let second = try vault.importAttachment(from: source, into: "여행")
      XCTAssertEqual(try destination(second, from: "여행/일정.md"), "여행/예약 2.pdf")
      XCTAssertEqual(try Data(contentsOf: vault.root.appending(path: "여행/예약.pdf")), Data("원본".utf8))
      XCTAssertEqual(
        try Data(contentsOf: vault.root.appending(path: "여행/예약 2.pdf")), Data("변경".utf8))
      XCTAssertEqual(try Data(contentsOf: source), Data("변경".utf8))
    }
  }

  func testEmbeddedImagePreservesSpecialCharactersAcrossMarkdownParsing() throws {
    try withVault { vault, _ in
      try vault.createFolder("사진")
      let filename = "지도 [남쪽] #5% | (원본).png"
      let markdown = try vault.importAttachment(
        data: Data([1, 2, 3]), filename: filename, into: "사진")
      XCTAssertTrue(markdown.hasPrefix("![지도 \\[남쪽\\]"))
      XCTAssertTrue(markdown.contains("%23"))
      XCTAssertTrue(markdown.contains("%25"))
      XCTAssertTrue(markdown.contains("%7C"))
      let image = try XCTUnwrap(ReadingDocument(markdown).blocks.first)
      guard case .image(let target) = image else { return XCTFail("Expected an embedded image") }
      let decoded = NoteResolver.split(target)
      XCTAssertNil(decoded.fragment)
      XCTAssertEqual(decoded.path, filename)
      XCTAssertEqual(NoteResolver.relativePath(decoded.path, from: "사진/계획.md"), "사진/" + filename)
      XCTAssertEqual(
        try Data(contentsOf: vault.root.appending(path: "사진/" + filename)), Data([1, 2, 3]))
    }
  }

  func testExistingVaultFileUsesRelativePathWithoutCopy() throws {
    try withVault { vault, _ in
      try vault.createFolder("자료")
      try vault.createFolder("여행")
      try vault.createFolder("여행/일정")
      let name = "지도 #1.png"
      let existing = try vault.addAttachment("자료/" + name, data: Data([7, 8]))
      let markdown = try vault.importAttachment(from: existing, into: "여행/일정")
      XCTAssertTrue(markdown.hasPrefix("![지도 #1.png](../../"))
      let image = try XCTUnwrap(ReadingDocument(markdown).blocks.first)
      guard case .image(let target) = image else { return XCTFail("Expected an embedded image") }
      XCTAssertEqual(
        NoteResolver.relativePath(NoteResolver.split(target).path, from: "여행/일정/계획.md"),
        "자료/" + name)
      XCTAssertEqual(
        try FileManager.default.contentsOfDirectory(
          atPath: vault.root.appending(path: "여행/일정").path), [])
      XCTAssertEqual(try Data(contentsOf: existing), Data([7, 8]))
    }
  }

  func testRejectsUnsafePathsAndNonFilesWithoutModifyingVault() throws {
    try withVault { vault, base in
      for filename in [
        ".secret.png", "../x.png", "a/b.png", "a\\b.png", "a:b.png", "노트.MD", "a\n.png", "",
      ] {
        XCTAssertThrowsError(
          try vault.importAttachment(data: Data(), filename: filename, into: ""), filename)
      }
      XCTAssertThrowsError(
        try vault.importAttachment(data: Data(), filename: "file.txt", into: "../outside"))
      XCTAssertThrowsError(
        try vault.importAttachment(data: Data(), filename: "file.txt", into: "/outside"))
      XCTAssertThrowsError(try vault.importAttachment(from: base, into: ""))
      let source = base.appending(path: "원본.txt")
      try Data("original".utf8).write(to: source)
      let alias = vault.root.appending(path: "alias.txt")
      try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: source)
      XCTAssertThrowsError(try vault.importAttachment(from: alias, into: ""))
      XCTAssertEqual(try Data(contentsOf: source), Data("original".utf8))
      XCTAssertEqual(
        try FileManager.default.contentsOfDirectory(atPath: vault.root.path), ["alias.txt"])
    }
  }
}
