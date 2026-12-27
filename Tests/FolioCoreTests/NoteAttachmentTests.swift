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

  private func setAttachmentFolder(_ folder: String, in vault: Vault) throws {
    let settings = vault.root.appending(path: ".obsidian", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: settings, withIntermediateDirectories: true)
    let data = try JSONSerialization.data(withJSONObject: ["attachmentFolderPath": folder])
    try data.write(to: settings.appending(path: "app.json"))
  }

  func testConfiguredVaultAttachmentFolderCreatesDirectoriesAndRelativeLinks() throws {
    try withVault { vault, base in
      try vault.createFolder("여행")
      try vault.createFolder("여행/일정")
      try setAttachmentFolder("Assets/첨부", in: vault)
      let source = base.appending(path: "예약.pdf")
      try Data("pdf".utf8).write(to: source)
      let first = try vault.importAttachment(from: source, into: "여행/일정")
      XCTAssertEqual(try destination(first, from: "여행/일정/계획.md"), "Assets/첨부/예약.pdf")
      XCTAssertEqual(
        try Data(contentsOf: vault.root.appending(path: "Assets/첨부/예약.pdf")), Data("pdf".utf8))
      XCTAssertTrue(first.contains("../../Assets/"))
      let image = try vault.importAttachment(data: Data([1, 2]), filename: "지도.png", into: "여행/일정")
      XCTAssertTrue(image.hasPrefix("!["))
      XCTAssertEqual(try destination(image, from: "여행/일정/계획.md"), "Assets/첨부/지도.png")
      let second = try vault.importAttachment(from: source, into: "여행/일정")
      XCTAssertEqual(try destination(second, from: "여행/일정/계획.md"), "Assets/첨부/예약 2.pdf")
      XCTAssertEqual(try Data(contentsOf: source), Data("pdf".utf8))
    }
  }

  func testConfiguredRelativeAndRootAttachmentFolders() throws {
    for (setting, expected) in [
      ("./assets/이미지", "여행/일정/assets/이미지/file.png"),
      ("보관/첨부/", "보관/첨부/file.png"),
      ("/", "file.png"),
      (".", "여행/일정/file.png"),
      ("./", "여행/일정/file.png"),
    ] {
      try withVault { vault, _ in
        try vault.createFolder("여행")
        try vault.createFolder("여행/일정")
        try setAttachmentFolder(setting, in: vault)
        let link = try vault.importAttachment(data: Data([7]), filename: "file.png", into: "여행/일정")
        XCTAssertEqual(try destination(link, from: "여행/일정/계획.md"), expected, setting)
        XCTAssertEqual(try Data(contentsOf: vault.root.appending(path: expected)), Data([7]))
      }
    }
  }

  func testConfiguredFolderRejectsUnsafeAndSymbolicLinkPaths() throws {
    for setting in [
      "../outside", "./../outside", "/outside", ".hidden/assets", "safe/../../outside",
    ] {
      try withVault { vault, base in
        try vault.createFolder("여행")
        try setAttachmentFolder(setting, in: vault)
        XCTAssertThrowsError(
          try vault.importAttachment(data: Data([1]), filename: "file.png", into: "여행"), setting)
        XCTAssertFalse(
          FileManager.default.fileExists(atPath: base.appending(path: "outside/file.png").path))
        XCTAssertFalse(
          FileManager.default.fileExists(atPath: vault.root.appending(path: "여행/file.png").path))
      }
    }
    try withVault { vault, base in
      let outside = base.appending(path: "outside")
      try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
      try FileManager.default.createSymbolicLink(
        at: vault.root.appending(path: "alias"), withDestinationURL: outside)
      try setAttachmentFolder("alias/nested", in: vault)
      XCTAssertThrowsError(
        try vault.importAttachment(data: Data([1]), filename: "file.png", into: ""))
      XCTAssertFalse(
        FileManager.default.fileExists(atPath: outside.appending(path: "nested/file.png").path))
    }
  }

  func testConfiguredFolderDoesNotCopyExistingVaultFile() throws {
    try withVault { vault, _ in
      try vault.createFolder("메모")
      try vault.createFolder("자료")
      let source = try vault.addAttachment("자료/file.png", data: Data([3]))
      try setAttachmentFolder("Assets", in: vault)
      let link = try vault.importAttachment(from: source, into: "메모")
      XCTAssertEqual(try destination(link, from: "메모/노트.md"), "자료/file.png")
      XCTAssertFalse(
        FileManager.default.fileExists(atPath: vault.root.appending(path: "Assets").path))
    }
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
