import XCTest

@testable import FolioCore

final class NoteIndexTests: XCTestCase {
  private func withIndex(_ run: (Vault, NoteIndex, URL) throws -> Void) throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let vault = try makeVault(root.appending(path: "Vault"))
    defer { try? FileManager.default.removeItem(at: root) }
    let cache = root.appending(path: "Index")
    try run(vault, NoteIndex(vault: vault, directory: cache), cache)
  }

  private func makeVault(_ root: URL) throws -> Vault {
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return try Vault(root: root)
  }

  func testFileSizeUsesSavedBytesForListsSearchAndCachedResults() throws {
    try withIndex { vault, index, cache in
      let note = try vault.create("작업.md", text: "# 작업\n\n검색할 본문\n![[표.pdf]]")
      try index.refresh()
      XCTAssertEqual(try index.notes().first?.fileSize, note.text.utf8.count)
      XCTAssertEqual(try index.search("검색할 본문").first?.fileSize, note.text.utf8.count)
      let saved = try vault.save(
        note.path, text: note.text + "\n다음 줄", expectedVersion: note.version)
      let onDisk = try vault.read(note.path)
      XCTAssertEqual(saved.size, onDisk.size)
      XCTAssertEqual(saved.modified, onDisk.modified)
      try index.update(saved)
      let reopened = try NoteIndex(vault: vault, directory: cache)
      XCTAssertEqual(try reopened.notes().first?.fileSize, saved.text.utf8.count)
      XCTAssertEqual(try reopened.notes().first?.attachments, ["표.pdf"])
    }
  }

  func testSearchByGapsBodyQuotesAndDecomposedHangul() throws {
    try withIndex { vault, index, cache in
      let text = """
        ---
        aliases: [옛 지도, "외출"]
        ---
        # 교토 맛집 지도
        일정에서 ==강조==한 회의록과 "열차 예매" 확인
        """
      _ = try vault.create("지도.md", text: text)
      _ = try vault.create("기타.md", text: "# 자료\n경로")
      try index.refresh()
      for term in [
        "교지", "맛집", "의록", "회의록", "열차 예매", "\"열차", "외출", "옛 지도",
        "일정에서".decomposedStringWithCanonicalMapping, "지도.md",
      ] {
        XCTAssertEqual(try index.search(term).map(\.path), ["지도.md"], term)
      }
      XCTAssertEqual(try index.search("없는 글"), [])
      XCTAssertEqual(try index.search("교지").first?.preview, "일정에서 강조한 회의록과 \"열차 예매\" 확인")
      let restored = try NoteIndex(vault: vault, directory: cache)
      XCTAssertEqual(try restored.notes(), try index.notes())
      XCTAssertEqual(try vault.read("지도.md").text, text)
    }
  }

  func testLinksIgnoreCodeAndMatchSpecificTargets() throws {
    try withIndex { vault, index, _ in
      try vault.createFolder("A")
      try vault.createFolder("B")
      _ = try vault.create("A/동일.md", text: "# Notes")
      _ = try vault.create("B/동일.md", text: "# Notes")
      _ = try vault.create("노트 공백.md", text: "# 공백")
      let body = """
        ---
        example: [[속성]]
        ---
        # **문서**
        [[A/동일#문단|보기]] [[동일]] [[없음]] [공백](노트%20공백.md)
        `[[인라인]]`
        ```swift
        [[코드]]
        ```
        """
      _ = try vault.create("출발.md", text: body)
      try index.refresh()
      let links = try index.links("출발.md")
      XCTAssertEqual(links.outgoing, ["A/동일.md", "노트 공백.md"])
      XCTAssertEqual(links.unresolved, ["동일", "없음"])
      XCTAssertEqual(try index.links("A/동일.md").backlinks, ["출발.md"])
      XCTAssertEqual(try index.links("B/동일.md").backlinks, [])
      XCTAssertEqual(try index.search("문서").first?.title, "문서")
    }
  }

  func testCacheTracksChangesFromSecondConnectionAndDeletedFiles() throws {
    try withIndex { vault, index, cache in
      let doc = try vault.create("A.md", text: "# Before\nfirst draft")
      try index.refresh()
      XCTAssertEqual(try index.notes().count, 1)
      let second = try NoteIndex(vault: vault, directory: cache)
      let changed = try vault.save(
        doc.path, text: "# After\nsecond draft", expectedVersion: doc.version)
      try second.update(changed)
      XCTAssertEqual(try index.notes().first?.title, "After")
      XCTAssertTrue(try index.search("first").isEmpty)
      XCTAssertEqual(try index.search("second").count, 1)
      try FileManager.default.removeItem(at: vault.root.appending(path: doc.path))
      try index.refresh()
      XCTAssertTrue(try index.search("second").isEmpty)
      XCTAssertTrue(try index.notes().isEmpty)
    }
  }

  func testLargeBatchIsVisibleToAnotherConnectionDuringRefresh() throws {
    try withIndex { vault, index, cache in
      for number in 0..<5 {
        _ = try vault.create(
          "\(number).md", text: "# Note \(number)\n" + String(repeating: "x", count: 510_000))
      }
      let reader = try NoteIndex(vault: vault, directory: cache)
      var progressCounts: [Int] = []
      var visibleCounts: [Int] = []
      try index.refresh { done, _ in
        progressCounts.append(done)
        visibleCounts.append((try? reader.notes().count) ?? -1)
        reader.releaseUnusedPages()
      }
      XCTAssertEqual(progressCounts, [4, 5])
      XCTAssertEqual(visibleCounts, [4, 5])
      XCTAssertEqual(try reader.search("Note").count, 5)
    }
  }

  func testPathsAndHeadings() {
    XCTAssertEqual(NoteMetadata.newFileStem(from: "# 안녕/세상"), "안녕 세상")
    XCTAssertEqual(NoteMetadata.newFileStem(from: "제목 없음"), "새 메모")
    XCTAssertEqual(NoteResolver.split("A%23B.md#%EC%9E%A5").path, "A#B.md")
    XCTAssertNil(NoteResolver.relativePath("../x", from: "note.md"))
    XCTAssertEqual(NoteResolver.relativePath("../x", from: "a/note.md"), "x")
  }

  func testUpdatingEquivalentUnicodePathsReplacesTheExistingRow() throws {
    try withIndex { vault, index, _ in
      let name = "회의.md"
      let original = try vault.create(name.decomposedStringWithCanonicalMapping, text: "# Original")
      try index.update(original)
      let next = try vault.save(
        name.precomposedStringWithCanonicalMapping, text: "# Updated",
        expectedVersion: original.version)
      try index.update(next)
      XCTAssertEqual(try index.notes().map(\.title), ["Updated"])
      XCTAssertEqual(try index.search("Original").count, 0)
    }
  }

  func testFolderScopedAgentRespectsParentVaultEditorLock() throws {
    try withIndex { vault, _, _ in
      try vault.createFolder("팀")
      _ = try vault.create("팀/문서.md", text: "hello")
      let lock = try vault.acquireEditLock("팀/문서.md")
      let folder = try Vault(root: vault.root.appending(path: "팀"))
      try withExtendedLifetime(lock) {
        XCTAssertThrowsError(try folder.acquireEditLock("문서.md"))
      }
    }
  }

  func testReadingBlocksRetainKoreanCheckboxLocationsAndTableColumns() {
    let text =
      "---\naliases: [주말]\n---\n# 교토\n\n- [ ] 기차표\n- [x] 숙소\n\n| 날짜 | 동네 |\n| --- | --- |\n| 토요일 | 교토 |\n"
    let blocks = ReadingDocument(text).blocks
    XCTAssertEqual(blocks.count, 4)
    guard blocks.count == 4 else { return }
    guard case .heading(1, "교토") = blocks[0],
      case .list(_, false, 6, 0, "기차표") = blocks[1],
      case .list(_, true, 7, 0, "숙소") = blocks[2],
      case .table(let rows) = blocks[3]
    else {
      return XCTFail("Expected intact headings and list contents in reading mode")
    }
    XCTAssertEqual(rows, [["날짜", "동네"], ["토요일", "교토"]])
  }

  func testImageAndMultilineParagraph() {
    let text = "첫 줄\r\n**둘째 줄**\r\n\r\n![[첨부/사진.png]]\r\n"
    let blocks = ReadingDocument(text).blocks
    guard blocks.count == 2, case .paragraph("첫 줄\n**둘째 줄**") = blocks[0],
      case .image("첨부/사진.png") = blocks[1]
    else { return XCTFail("Missing content in CRLF document") }
  }
}
