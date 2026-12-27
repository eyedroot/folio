import XCTest

@testable import FolioCore

final class VisualDocumentTests: XCTestCase {
  func testFileTitleStaysOutOfBodyEditsAndYieldsToARealHeading() throws {
    let front = "---\r\naliases: [계획]\r\n---\r\n\r\n"
    let rest = "\r\n\r\n%%  남겨 두기  %%\r\n"
    let file = "Q1_계획 [안]"
    var document = VisualDocument(front + "본문" + rest)
    let body = try XCTUnwrap(document.blocks.first)
    document.showFileTitle(file)
    document.showFileTitle(file)
    XCTAssertEqual(document.blocks.count, 3)
    let title = try XCTUnwrap(document.blocks.first)
    XCTAssertEqual(title.content, #"Q1\_계획 \[안\]"#)
    XCTAssertEqual(document.markdown, front + "본문" + rest)
    XCTAssertEqual(document.joinPrevious(body.id), title.id)
    document.update(body.id) { $0.setContent("본문 수정") }
    document.showFileTitle(file)
    XCTAssertEqual(document.markdown, front + "본문 수정" + rest)
    document.update(body.id) { $0.changeStyle(.heading(1)) }
    document.showFileTitle(file)
    XCTAssertEqual(document.blocks.first?.id, body.id)
    XCTAssertEqual(document.markdown, front + "# 본문 수정" + rest)
  }

  func testEditingSuggestedTitlePreservesFrontMatterAndTableSource() throws {
    let front = "---\r\naliases: [계획]\r\n---\r\n"
    let table = "|  A | B |\r\n| --- | ---: |\r\n| C\\|D | E |\r\n"
    for source in [front + table, front, String(front.dropLast()), table, ""] {
      var document = VisualDocument(source)
      document.showFileTitle("Q1_계획")
      let title = try XCTUnwrap(document.blocks.first)
      let empty = document.split(title.id, left: title.content, right: "")
      XCTAssertEqual(document.joinPrevious(empty), title.id)
      XCTAssertEqual(document.markdown, source)
      document.update(title.id) { $0.setContent(title.content + " 수정") }
      document.showFileTitle("Q1_계획")
      let prefix = source.hasPrefix("---") ? front : ""
      let suffix = source.hasSuffix(table) ? table : ""
      let separator = document.newline + document.newline
      XCTAssertEqual(document.markdown, prefix + "# Q1\\_계획 수정" + separator + suffix)
      let reopened = VisualDocument(document.markdown)
      XCTAssertEqual(reopened.blocks.first?.content, #"Q1\_계획 수정"#)
      XCTAssertEqual(reopened.blocks.last?.table?.cell(1, 0), suffix.isEmpty ? nil : "C|D")
    }
  }

  func testRoundTripDoesNotReprintYAMLWhitespaceUnknownSyntaxOrEscapes() throws {
    let markdown = """
      ---
      aliases: [설계, '계획']
      other: "original value" # note
      ---
      #  **목표** 및 [[자료|참조]] ###

      줄 하나
      **원문**과 `inline`, ==별도==

      > [!summary]+ 요약
      > 본문
      >
      > > [!warning] 주의

      - [x] 확인
        - 선택

      ![[첨부/그림.png|280]]

      | 제목  | 내용 |
      | :--- | ---: |
      | a\\|b | 한글  |

      ```swift
      let answer = 42
      ```

      %%third-party: retain%%
      """
    for eol in ["\n", "\r\n"] {
      for ending in ["", eol + eol] {
        let original = markdown.replacingOccurrences(of: "\n", with: eol) + ending
        var doc = VisualDocument(original)
        XCTAssertEqual(Array(doc.markdown.utf8), Array(original.utf8))
        XCTAssertEqual(doc.blocks.first?.content, "**목표** 및 [[자료|참조]]")
        let item = try XCTUnwrap(doc.blocks.first { $0.content.hasPrefix("줄 하나") })
        doc.update(item.id) {
          $0.setContent($0.content.replacingOccurrences(of: "줄 하나", with: "줄 둘"))
        }
        XCTAssertEqual(
          Array(doc.markdown.utf8),
          Array(original.replacingOccurrences(of: "줄 하나", with: "줄 둘").utf8))
      }
    }
  }

  func testCalloutTypesFoldsAndMetadataAreNotPlainQuotes() throws {
    let source = "> [!SUMMARY|custom]- 한 줄 결론\n> 첫 **문장**\n> 다음 줄\n\n> [!check]+\n> 완료\n\n> 일반 인용\n"
    let blocks = ReadingDocument(source).blocks
    XCTAssertEqual(blocks.count, 3)
    guard blocks.count == 3, case .callout(let summary) = blocks[0],
      case .callout(let check) = blocks[1], case .quote("일반 인용") = blocks[2]
    else {
      return XCTFail("Expected 2 callouts and a plain quote")
    }
    XCTAssertEqual(summary.kind, .abstract)
    XCTAssertEqual(summary.metadata, "custom")
    XCTAssertEqual(summary.expanded, false)
    XCTAssertEqual(summary.title, "한 줄 결론")
    XCTAssertEqual(summary.body, "첫 **문장**\n다음 줄")
    XCTAssertEqual(check.expanded, true)
    XCTAssertEqual(check.kind, .success)
    XCTAssertEqual(check.displayTitle, "성공")
    XCTAssertFalse(NoteMetadata(text: source, path: "테스트.md").preview.contains("[!"))
    var doc = VisualDocument(source)
    doc.update(0) {
      $0.setTitle("다른 결론")
      $0.setContent("본문 1\n본문 2")
    }
    XCTAssertEqual(
      doc.markdown, "> [!SUMMARY|custom]- 다른 결론\n> 본문 1\n> 본문 2\n\n> [!check]+\n> 완료\n\n> 일반 인용\n")
  }

  func testWholeBlockPasteRequiresAnEmptyParagraphAndOneCompleteBlock() {
    var doc = VisualDocument("처음\r\n\r\n마지막\r\n")
    let pasted = "```mermaid\ngraph LR\nA[시작] --> B[끝]\n```\n"
    XCTAssertFalse(doc.pasteBlock(pasted, into: 0))
    let id = doc.insert("", after: 0)
    XCTAssertFalse(doc.pasteBlock("```mermaid\ngraph LR", into: id))
    XCTAssertFalse(doc.pasteBlock(pasted + "\n남은 문단", into: id))
    XCTAssertFalse(doc.pasteBlock("> 일반 인용\n> 그대로", into: id))
    XCTAssertTrue(doc.pasteBlock(pasted, into: id))
    XCTAssertEqual(
      doc.markdown, "처음\r\n\r\n```mermaid\r\ngraph LR\r\nA[시작] --> B[끝]\r\n```\r\n\r\n마지막\r\n")
    let next = doc.insert("", after: id)
    XCTAssertTrue(doc.pasteBlock("> [!summary] 요약\n> 본문", into: next))
    XCTAssertEqual(doc.blocks[2].calloutTitle, "요약")
    XCTAssertEqual(doc.blocks[2].content, "본문")
  }

  func testVisualCalloutHeaderOnReturnKeepsFoldAndMetadata() throws {
    var document = VisualDocument("앞\r\n\r\n다음\r\n")
    let id = document.insert("", after: 0)
    let field = document.split(id, left: #"> \[!NoTice\|quiet\]- 여는 시간"#, right: "")
    XCTAssertEqual(field, id)
    guard case .callout(let notice) = document.blocks[1].kind else {
      return XCTFail("Return should start writing the callout body")
    }
    XCTAssertEqual(notice.metadata, "quiet")
    XCTAssertEqual(notice.expanded, false)
    document.update(id) { $0.setContent("오전 8시") }
    XCTAssertEqual(document.markdown, "앞\r\n\r\n> [!NoTice|quiet]- 여는 시간\r\n> 오전 8시\r\n\r\n다음\r\n")
    var prose = VisualDocument("본문")
    _ = prose.split(0, left: "본문 > [!tip]", right: "")
    XCTAssertEqual(prose.markdown, "본문 > [!tip]\n\n")
  }

  func testNoticeCalloutCanFoldAndKeepItsOriginalToken() throws {
    let text = "> [!NoTice|quiet]-\r\n> 앱을 다시 실행하세요.\r\n"
    guard case .callout(let notice) = ReadingDocument(text).blocks.first else {
      return XCTFail("Missing notice callout")
    }
    XCTAssertEqual(notice.displayTitle, "안내")
    XCTAssertEqual(notice.expanded, false)
    XCTAssertEqual(notice.metadata, "quiet")
    var doc = VisualDocument(text)
    XCTAssertEqual(doc.markdown, text)
    doc.update(0) { $0.setTitle("알림 설정") }
    XCTAssertEqual(doc.markdown, "> [!NoTice|quiet]- 알림 설정\r\n> 앱을 다시 실행하세요.\r\n")
    XCTAssertEqual(ObsidianCallout(quote: "[!note]")?.displayTitle, "메모")
    XCTAssertEqual(ObsidianCallout(quote: "[!custom]")?.displayTitle, "Custom")
  }

  func testMermaidFenceKeepsMetadataAndOnlyChangesEditedText() throws {
    let original =
      "# 차트\r\n\r\n~~~~Mermaid title=part1\r\nflowchart LR\r\n  A[작성] --> B[저장]\r\n~~~~\r\n"
    let record = try XCTUnwrap(ReadingDocument(original).records.last)
    XCTAssertEqual(record.language, "Mermaid")
    guard case .code(let source) = record.block else { return XCTFail("Expected fenced code") }
    XCTAssertTrue(source.contains("A[작성] --> B[저장]"))
    var doc = VisualDocument(original)
    XCTAssertEqual(doc.markdown, original)
    doc.update(1) { $0.setContent($0.content.replacingOccurrences(of: "저장", with: "완료")) }
    XCTAssertEqual(doc.markdown, original.replacingOccurrences(of: "저장", with: "완료"))
    var draft = VisualDocument("")
    let id = draft.split(0, left: "```mermaid", right: "")
    draft.update(id) { $0.setContent("graph TD\n A --> B") }
    XCTAssertEqual(draft.markdown, "```mermaid\ngraph TD\n A --> B\n```")
  }

  func testCodePreservesLanguageFenceAndNewlines() throws {
    let source = "앞\r\n\r\n````swift extra\r\nlet value = 10\r\n```\r\n````\r\n"
    var doc = VisualDocument(source)
    let code = try XCTUnwrap(doc.blocks.last)
    XCTAssertEqual(code.language, "swift")
    XCTAssertEqual(code.content, "let value = 10\r\n```")
    doc.update(code.id) { $0.setContent("let value = 11\n```") }
    XCTAssertEqual(doc.markdown, source.replacingOccurrences(of: "10", with: "11"))
  }

  func testMediaAndTableAlignmentSurviveReopeningAndResetWithoutReformatting() throws {
    let source = "![설명](img/a%20b.png)\r\n\r\n| 항목 | 설명 |\r\n| --- | ---: |\r\n| a\\|b  | c |\r\n"
    var doc = VisualDocument(source)
    XCTAssertEqual(doc.blocks.count, 2)
    doc.update(0) { $0.place(.right) }
    doc.update(1) {
      $0.place(.center)
      $0.alignColumn(0, .center)
    }
    let reopened = ReadingDocument(doc.markdown)
    XCTAssertEqual(reopened.records.map(\.placement), [.right, .center])
    XCTAssertEqual(reopened.records.last?.columns, [.center, .right])
    doc = VisualDocument(doc.markdown)
    XCTAssertEqual(doc.blocks.last?.table?.cell(1, 0), "a|b")
    doc.update(0) { $0.place(nil) }
    doc.update(1) {
      $0.place(nil)
      $0.alignColumn(0, nil)
    }
    XCTAssertEqual(doc.markdown, source)
    doc.update(1) { $0.editCell("해설 | 변경", row: 1, column: 1) }
    XCTAssertEqual(doc.markdown, source.replacingOccurrences(of: " c ", with: " 해설 \\| 변경 "))
  }

  func testNoOuterPipesAndInlineEditing() throws {
    var table = try XCTUnwrap(MarkdownTable("제목 | 값\n---|---\nA | 1"))
    table.setAlignment(.left, column: 0)
    table.setAlignment(.right, column: 1)
    table.setCell("2", row: 1, column: 1)
    XCTAssertEqual(table.markdown, "제목 | 값\n:---|---:\nA | 2")
    table.setCell("new", row: 100, column: 2)
    XCTAssertEqual(table.markdown, "제목 | 값\n:---|---:\nA | 2")
  }

  func testSplitJoinAndListsKeepExactOtherContent() {
    var doc = VisualDocument("# 제목\r\n\r\n- [x] 첫 항목\r\n\r\n내용\r\n")
    doc.update(1) { $0.toggleTask() }
    let id = doc.split(1, left: "첫", right: "항목")
    XCTAssertEqual(doc.markdown, "# 제목\r\n\r\n- [ ] 첫\r\n- [ ] 항목\r\n\r\n내용\r\n")
    doc.update(id) { $0.changeStyle(.bullet) }
    let plain = doc.split(2, left: "내", right: "용")
    XCTAssertEqual(doc.joinPrevious(plain), 2)
    XCTAssertEqual(doc.markdown, "# 제목\r\n\r\n- [ ] 첫\r\n- 항목\r\n\r\n내용\r\n")
  }

  func testFileCreationAndAttachmentsComeFromVaultInsteadOfEditTime() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let vault = try Vault(root: directory)
    let source =
      "# 자료\n\n> [!summary] 내용 요약\n\n![[그림.png|250]]\n\n![a](img.png) [pdf](자료.pdf) ![web](https://invalid.example/pic.png)\n\n`![[code.jpg]]`"
    _ = try vault.create("자료.md", text: source)
    let url = directory.appending(path: "자료.md")
    let old = Date(timeIntervalSince1970: 1_620_000_000)
    try FileManager.default.setAttributes([.creationDate: old], ofItemAtPath: url.path)
    let index = try NoteIndex(vault: vault, directory: nil)
    try index.refresh()
    let first = try XCTUnwrap(index.notes().first)
    XCTAssertEqual(first.created.timeIntervalSince1970, old.timeIntervalSince1970, accuracy: 1)
    XCTAssertEqual(first.attachments, ["그림.png", "img.png", "자료.pdf"])
    XCTAssertEqual(first.preview, "내용 요약 pdf")
    let modified = try vault.save(
      "자료.md", text: source + "\n\n추가", expectedVersion: vault.read("자료.md").version)
    XCTAssertEqual(
      try vault.read("자료.md").created.timeIntervalSince1970, old.timeIntervalSince1970, accuracy: 1)
    try index.update(modified)
    XCTAssertEqual(
      try XCTUnwrap(index.notes().first).created.timeIntervalSince1970, old.timeIntervalSince1970,
      accuracy: 1)
  }

  func testFencedCodeShortcutAndPastingClosingDelimiter() throws {
    var doc = VisualDocument("본문\r\n\r\n다음")
    let first = doc.split(0, left: "\\`\\`\\`swift", right: "")
    XCTAssertEqual(first, 0)
    XCTAssertEqual(doc.markdown, "```swift\r\n\r\n```\r\n\r\n다음")
    doc.update(first) {
      $0.setCodeLanguage("ts")
      $0.setContent("const x = 1\n```\nreturn x")
    }
    XCTAssertEqual(doc.markdown, "````ts\r\nconst x = 1\r\n```\r\nreturn x\r\n````\r\n\r\n다음")
    let parsed = ReadingDocument(doc.markdown)
    XCTAssertEqual(parsed.records.count, 2)
    XCTAssertEqual(parsed.records.first?.language, "ts")
  }

  func testExtraRowsAndColumnsKeepTableValid() throws {
    var doc = VisualDocument("이름 | 값\r\n:---|---:\r\n시간 | 24ms\r\n")
    doc.update(0) { block in
      block.addTableRow()
      block.addTableColumn()
      block.editCell("메모", row: 0, column: 2)
      block.editCell("기록", row: 2, column: 0)
      block.alignColumn(2, .center)
    }
    let table = try XCTUnwrap(VisualDocument(doc.markdown).blocks.first?.table)
    XCTAssertEqual(table.rowCount, 3)
    XCTAssertEqual(table.columnCount, 3)
    XCTAssertEqual(table.cell(2, 0), "기록")
    XCTAssertEqual(table.cell(0, 2), "메모")
    XCTAssertEqual(table.cell(1, 1), "24ms")
    XCTAssertEqual(table.alignment(2), .center)
    XCTAssertFalse(doc.markdown.replacingOccurrences(of: "\r\n", with: "").contains("\n"))
  }

  func testPastingAnImageKeepsHeadingsAndDoesNotWriteASuggestedTitle() throws {
    let image = "![지도](map.png)"
    let front = "---\r\ntags: [여행]\r\n---\r\n\r\n"
    var heading = VisualDocument(front + "## 여행\r\n\r\n오늘 일정\r\n")
    let id = try XCTUnwrap(heading.blocks.first?.id)
    let after = try XCTUnwrap(heading.pasteAttachments([image], into: id, left: "", right: "여행"))
    XCTAssertEqual(heading.markdown, front + image + "\r\n\r\n## 여행\r\n\r\n오늘 일정\r\n")
    XCTAssertEqual(heading.blocks.first { $0.id == after }?.content, "여행")

    var implicit = VisualDocument(front + "오늘 일정\r\n")
    implicit.showFileTitle("여행")
    let title = try XCTUnwrap(implicit.blocks.first?.id)
    let following = try XCTUnwrap(
      implicit.pasteAttachments([image], into: title, left: "여", right: "행"))
    XCTAssertEqual(implicit.markdown, front + image + "\r\n\r\n오늘 일정\r\n")
    XCTAssertEqual(implicit.blocks.first { $0.id == following }?.content, "오늘 일정")
  }

  func testCommandBlockReplacesTheEmptyParagraph() throws {
    var code = VisualDocument("앞\n\n뒤")
    let empty = code.insert("", after: code.blocks[0].id)
    XCTAssertNotNil(code.insert("```\n\n```", atEmptyParagraph: empty))
    XCTAssertEqual(code.markdown, "앞\n\n```\n\n```\n\n뒤")

    var embed = VisualDocument("앞")
    let last = embed.insert("", after: embed.blocks[0].id)
    let inserted = try XCTUnwrap(embed.insert("![[메모.md]]", atEmptyParagraph: last))
    XCTAssertEqual(embed.blocks.map(\.id).suffix(2), [inserted, last])
    XCTAssertEqual(embed.markdown, "앞\n\n![[메모.md]]\n\n")

    var text = VisualDocument("내용")
    XCTAssertNil(text.insert("---", atEmptyParagraph: text.blocks[0].id))
    XCTAssertEqual(text.markdown, "내용")
  }
}
