import Darwin
import XCTest

@testable import FolioCore

final class VaultTests: XCTestCase {
  func testPreservesBOMAndNewlinesAndRejectsStaleVersion() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("note.md")
    let original = Data([0xef, 0xbb, 0xbf]) + Data("첫 줄\r\n두 줄\r\n".utf8)
    try original.write(to: url)
    let vault = try Vault(root: root)
    let first = try vault.read("note.md")
    XCTAssertEqual(first.text, "첫 줄\r\n두 줄\r\n")
    let unchanged = try vault.save("note.md", text: first.text, expectedVersion: first.version)
    XCTAssertEqual(unchanged.version, first.version)
    XCTAssertEqual(try Data(contentsOf: url), original)
    let changed = try vault.save("note.md", text: "첫 줄\r\n수정\r\n", expectedVersion: first.version)
    XCTAssertEqual(try Data(contentsOf: url), Data([0xef, 0xbb, 0xbf]) + Data(changed.text.utf8))
    XCTAssertThrowsError(try vault.save("note.md", text: "old", expectedVersion: first.version)) {
      XCTAssertEqual(($0 as? VaultError)?.code, "conflict")
    }
  }

  func testExclusiveCreationAndPathSafety() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = try Vault(root: root)
    try vault.createFolder("한글 폴더")
    _ = try vault.create("한글 폴더/# 메모.md", text: "원문")
    XCTAssertThrowsError(try vault.create("한글 폴더/# 메모.md", text: "overwrite")) {
      XCTAssertEqual(($0 as? VaultError)?.code, "exists")
    }
    XCTAssertThrowsError(try vault.read("../outside.md"))
    XCTAssertThrowsError(try vault.create(".hidden.md", text: "hidden"))
    try FileManager.default.createSymbolicLink(
      at: root.appendingPathComponent("link"), withDestinationURL: root.deletingLastPathComponent())
    XCTAssertThrowsError(try vault.create("link/outside.md", text: "bad"))
    _ = try vault.addAttachment("한글 폴더/# image.png", data: Data([1, 2]))
    XCTAssertThrowsError(try vault.addAttachment("한글 폴더/# image.png", data: Data([3])))
    XCTAssertEqual(try vault.read("한글 폴더/# 메모.md").text, "원문")
    XCTAssertEqual(try vault.scan().files.map(\.path), ["한글 폴더/# 메모.md"])
  }

  func testEditLockAndDeletedDocument() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = try Vault(root: root)
    let document = try vault.create("note.md", text: "original")
    var lock: VaultEditLock? = try vault.acquireEditLock("note.md")
    XCTAssertNotNil(lock)
    XCTAssertThrowsError(try vault.acquireEditLock("note.md")) {
      XCTAssertEqual(($0 as? VaultError)?.code, "locked")
    }
    lock = nil
    let next = try vault.acquireEditLock("note.md")
    withExtendedLifetime(next) {}
    try FileManager.default.removeItem(at: root.appendingPathComponent("note.md"))
    XCTAssertThrowsError(
      try vault.save("note.md", text: "edited", expectedVersion: document.version)
    ) { XCTAssertEqual(($0 as? VaultError)?.code, "not_found") }
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: root.appendingPathComponent("note.md").path))
  }
  func testPreservesMetadataAndRefusesReadOnlyFile() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = try Vault(root: root)
    let document = try vault.create("note.md", text: "original")
    let url = root.appendingPathComponent("note.md")
    let attribute = Data("tag".utf8)
    let result = attribute.withUnsafeBytes { bytes in
      setxattr(url.path, "com.example.folio-test", bytes.baseAddress, bytes.count, 0, 0)
    }
    XCTAssertEqual(result, 0)
    let changed = try vault.save("note.md", text: "edited", expectedVersion: document.version)
    XCTAssertEqual(getxattr(url.path, "com.example.folio-test", nil, 0, 0, 0), attribute.count)
    XCTAssertEqual(chmod(url.path, 0o444), 0)
    XCTAssertThrowsError(try vault.save("note.md", text: "other", expectedVersion: changed.version))
    {
      XCTAssertEqual(($0 as? VaultError)?.code, "permission_denied")
    }
    XCTAssertEqual(try vault.read("note.md").text, "edited")
  }

  func testNonUTF8PreviewNeverWritesOriginal() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = try Vault(root: root)
    let bytes = try XCTUnwrap("한글 원문".data(using: .utf16))
    let url = root.appending(path: "unicode.md")
    try bytes.write(to: url)
    XCTAssertThrowsError(try vault.read("unicode.md"))
    XCTAssertEqual(try vault.readOnlyPreview("unicode.md"), "한글 원문")
    XCTAssertEqual(try Data(contentsOf: url), bytes)
    XCTAssertThrowsError(try vault.readOnlyPreview("../unicode.md"))
  }

  func testScanKeepsAllNotesAndMetadataAcrossDirectoryBatches() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let nested = root.appending(path: "기록/하위")
    let manager = FileManager.default
    try manager.createDirectory(at: nested, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: root) }
    var expected = [String: Int]()
    for index in 0..<301 {
      let name = (index.isMultiple(of: 2) ? "기록/하위/" : "") + "메모-\(index).MD"
      let body = Data("기록 \(index)".utf8)
      try body.write(to: root.appending(path: name))
      expected[name] = body.count
    }
    try Data().write(to: nested.appending(path: ".비공개.md"))
    try Data().write(to: nested.appending(path: "첨부.png"))
    let listing = try Vault(root: root).scan()
    XCTAssertTrue(listing.warnings.isEmpty)
    XCTAssertEqual(listing.folders, ["기록", "기록/하위"])
    XCTAssertEqual(listing.files.map(\.path), expected.keys.sorted())
    for entry in listing.files {
      XCTAssertEqual(entry.size, expected[entry.path])
      XCTAssertFalse(entry.downloadRequired)
    }
  }

  func testSymlinksDoNotHideNeighboringFoldersOrIncludeTheirTargets() throws {
    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let root = base.appending(path: "보관함")
    let subfolder = root.appending(path: "기록/하위")
    let manager = FileManager.default
    try manager.createDirectory(at: subfolder, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: base) }
    try Data().write(to: subfolder.appending(path: "가.md"))
    try Data().write(to: base.appending(path: "외부.md"))
    let vault = try Vault(root: root)
    let before = try vault.scan()
    XCTAssertEqual(before.files.map(\.path), ["기록/하위/가.md"])
    try manager.createSymbolicLink(at: root.appending(path: "링크"), withDestinationURL: subfolder)
    try manager.createSymbolicLink(at: root.appending(path: "바깥"), withDestinationURL: base)
    try manager.createSymbolicLink(
      at: root.appending(path: "a"), withDestinationURL: base.appending(path: "없음"))
    let after = try vault.scan()
    XCTAssertEqual(after.folders, before.folders)
    XCTAssertEqual(after.files.map(\.path), before.files.map(\.path))
  }

  func testKoreanPathsUseTheSameWireBytesWithoutChangingBodyNormalization() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = try Vault(root: root)
    try vault.createFolder("여행")
    let name = "여행/일정.md"
    let body = "한글".decomposedStringWithCanonicalMapping
    let created = try vault.create(name.decomposedStringWithCanonicalMapping, text: body)
    let listing = try vault.scan()
    XCTAssertEqual(Array(created.path.utf8), Array(name.utf8))
    XCTAssertEqual(Array(try XCTUnwrap(listing.files.first).path.utf8), Array(name.utf8))
    XCTAssertEqual(Array(try XCTUnwrap(listing.folders.first).utf8), Array("여행".utf8))
    XCTAssertEqual(Array(try vault.read(name).text.utf8), Array(body.utf8))
  }

  func testNewKoreanNamesStayComposedOnDisk() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = try Vault(root: root)
    try vault.createFolder("기록")
    _ = try vault.create("일정.md", text: "# 일정")
    let names = try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
    XCTAssertEqual(names.map { Array($0.utf8) }, ["기록", "일정.md"].map { Array($0.utf8) })
  }
}
