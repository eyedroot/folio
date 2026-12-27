import XCTest

@testable import FolioCore

final class TypedMarkdownTests: XCTestCase {
  func testRemoteImageStoragePreservesOriginalMarkup() throws {
    let local = "![photo.png](../Assets/photo%20name.png)"
    for (source, expected, width) in [
      ("![](<https://cdn.example/a.png?x=1&amp;y=2>)", "![](<../Assets/photo%20name.png>)", nil),
      (
        "![alt|320](https://cdn.example/a(1).png?x=1 \"title\")",
        "![alt|320](../Assets/photo%20name.png \"title\")", 320
      ),
      ("https://cdn.example/a.png", local, nil),
    ] as [(String, String, Int?)] {
      var document = VisualDocument(source + "\r\n")
      var block = try XCTUnwrap(document.blocks.first)
      XCTAssertTrue(block.canStoreRemoteImage, source)
      XCTAssertTrue(block.replaceRemoteImage(with: local), source)
      XCTAssertEqual(block.markdown, expected)
      XCTAssertEqual(block.imageWidth, width)
      XCTAssertEqual(block.newline, "\r\n")
      document.update(block.id) { $0 = block }
      XCTAssertTrue(document.markdown.contains(expected))
    }
  }

  func testRemoteImageStorageRejectsUnrecognizedSyntax() throws {
    for source in [
      "![alt][id]\n\n[id]: https://cdn.example/a.png", "![[https://cdn.example/a.png]]",
    ] {
      let document = VisualDocument(source)
      for var block in document.blocks {
        let before = block.markdown
        XCTAssertFalse(block.canStoreRemoteImage, source)
        XCTAssertFalse(block.replaceRemoteImage(with: "![a](a.png)"), source)
        XCTAssertEqual(block.markdown, before)
      }
    }
    let original = "![image](https://cdn.example/photo.png)"
    var block = try XCTUnwrap(VisualDocument(original).blocks.first)
    for invalid in [
      "[link](document.pdf)", "![image](https://cdn.example/other.png)", "![image](/temp.png)",
      "![image](not-an-image.pdf)",
    ] {
      XCTAssertFalse(block.replaceRemoteImage(with: invalid), invalid)
      XCTAssertEqual(block.markdown, original)
    }
  }

  func testExplicitRemoteImageAllowsCDNAddressesAndPreservesDestinations() throws {
    for address in [
      "https://cdn.example/transform?id=5",
      "https://cdn.example/사진(원본).PNG?token=a%2Fb&amp;size=640",
      "https://cdn.example/image.jpg",
    ] {
      let markdown = try XCTUnwrap(RemoteImageTarget.imageMarkdown("  " + address + "\n"))
      let block = try XCTUnwrap(ReadingDocument(markdown).blocks.first)
      guard case .image(let target) = block else { return XCTFail(markdown) }
      XCTAssertEqual(RemoteImageTarget(target)?.url, URL(string: address))
    }
    XCTAssertNil(RemoteImageTarget.pastedMarkdown("https://cdn.example/transform?id=5"))
    XCTAssertNotNil(RemoteImageTarget.pastedMarkdown("https://cdn.example/image.PNG?size=3"))
    for invalid in [
      "", "ordinary text", "http://example.com/a.png", "file:///tmp/a.png",
      "javascript:alert(1)", "mailto:test@example.com", "https://user:pass@example.com/a",
      "https://example.com/a b", "https://example.com/a\nb", "https://example.com/a|b",
      "https://example.com/<a>", "https://example.com/a\\b",
    ] {
      XCTAssertNil(RemoteImageTarget.imageMarkdown(invalid), invalid)
    }
  }

  private func typed(_ text: String, in source: String = "문단") -> VisualBlock? {
    var block = VisualDocument(source).blocks[0]
    block.setContent(text)
    return block.applyTypedMarker() ? block : nil
  }

  func testMarkersInFrontOfTextBecomeBlocks() throws {
    for (text, markdown) in [
      ("## 제목", "## 제목"), ("###### 제목", "###### 제목"), ("- 항목", "- 항목"), ("* 항목", "* 항목"),
      ("+ ", "+ "), ("3. 셋", "3. 셋"), ("1) 하나", "1) 하나"), ("> 인용", "> 인용"),
    ] {
      let block = try XCTUnwrap(typed(text), text)
      XCTAssertEqual(block.markdown, markdown)
      XCTAssertFalse(block.content.contains(where: { "#>*+-".contains($0) }), text)
      let reopened = VisualDocument(block.markdown).blocks[0]
      XCTAssertEqual(reopened.content, block.content, text)
      XCTAssertEqual("\(reopened.kind)".prefix(5), "\(block.kind)".prefix(5), text)
    }
    for text in ["#제목", "####### 일곱", "-항목", "1.하나", "가 - 나", "#"] {
      XCTAssertNil(typed(text), text)
    }
    XCTAssertEqual(typed("### 제목", in: "# 제목")?.markdown, "### 제목")
    XCTAssertEqual(typed("[ ] 할 일", in: "- 일")?.markdown, "- [ ] 할 일")
    XCTAssertEqual(typed("[x] 끝", in: "- 일")?.markdown, "- [x] 끝")
  }

  func testListIndentationSurvivesReopening() throws {
    func depths(_ document: VisualDocument) -> [Int] {
      document.blocks.compactMap {
        if case .list(_, _, _, let depth, _) = $0.kind { return depth }
        return nil
      }
    }
    for source in ["- 가\n- 나\n- 다", "1. 가\n2. 나\n3. 다", "- [ ] 가\n- [x] 나\n- 다"] {
      var document = VisualDocument(source)
      XCTAssertFalse(document.indentList(0, deeper: true), "the first item has nothing above it")
      XCTAssertTrue(document.indentList(1, deeper: true))
      XCTAssertFalse(document.indentList(1, deeper: true), "two levels would be a code block")
      XCTAssertTrue(document.indentList(2, deeper: true))
      XCTAssertTrue(document.indentList(2, deeper: true))
      XCTAssertEqual(depths(document), [0, 1, 2])
      XCTAssertEqual(depths(VisualDocument(document.markdown)), [0, 1, 2], document.markdown)
      XCTAssertTrue(document.indentList(1, deeper: false))
      XCTAssertEqual(depths(document), [0, 0, 1], "items below move along")
      XCTAssertEqual(depths(VisualDocument(document.markdown)), [0, 0, 1], document.markdown)
      XCTAssertTrue(document.indentList(2, deeper: false))
      XCTAssertEqual(document.markdown, source)
    }
    var tabs = VisualDocument("- 가\n\t- 나\n\t- 다")
    XCTAssertTrue(tabs.indentList(2, deeper: true))
    XCTAssertEqual(tabs.markdown, "- 가\n\t- 나\n\t\t- 다")
    var spaces = VisualDocument("- 가\n  - 나\n    - 다")
    XCTAssertTrue(spaces.indentList(2, deeper: false))
    XCTAssertEqual(spaces.markdown, "- 가\n  - 나\n  - 다")
  }

  func testReturnFinishesRulesTablesAndEmbeds() throws {
    func finish(_ line: String) -> (String, Int?) {
      var document = VisualDocument("앞\n\n문단\n\n뒤")
      document.update(1) { $0.setContent(line) }
      let target = document.applyTypedLine(1, line)
      return (document.markdown, target)
    }
    XCTAssertEqual(finish("---").0, "앞\n\n---\n\n\n\n뒤", "an empty paragraph takes the caret")
    XCTAssertEqual(finish("![[그림.png|300]]").0, "앞\n\n![[그림.png|300]]\n\n\n\n뒤")
    let table = finish("| 이름 | 값 |").0
    XCTAssertEqual(table, "앞\n\n| 이름 | 값 |\n| --- | --- |\n|  |  |\n\n뒤")
    XCTAssertEqual(VisualDocument(table).blocks[1].table?.rowCount, 2)
    for text in ["--", "| 하나", "||", "![[그림.png]] 뒤"] { XCTAssertNil(finish(text).1, text) }
  }

  func testEmptyNestedItemMovesOutBeforeItEndsTheList() {
    var document = VisualDocument("- 가\n    - 나")
    document.update(1) { $0.setContent("") }
    document.split(1, left: "", right: "")
    guard case .list(_, _, _, 0, _) = document.blocks[1].kind else { return XCTFail("깊이") }
    document.split(1, left: "", right: "")
    guard case .paragraph = document.blocks[1].kind else { return XCTFail("문단") }
  }

  func testDirectImageAddressKeepsSourceUntilResizedAndProductPagesStayText() throws {
    let address = "https://cdn.example/path/item%20(3).PNG?size=200&image=a%2Fb"
    let original = "# 제품 사진\r\n\r\n" + address + "\r\n"
    var document = VisualDocument(original)
    XCTAssertEqual(document.markdown, original)
    guard case .image(let target) = try XCTUnwrap(ReadingDocument(original).blocks.last) else {
      return XCTFail("An image address on its own line should display the image.")
    }
    XCTAssertEqual(target, address)
    document.update(1) { $0.setImageWidth(320) }
    XCTAssertEqual(document.markdown, "# 제품 사진\r\n\r\n![320](<" + address + ">)\r\n")
    XCTAssertEqual(VisualDocument(document.markdown).blocks.last?.imageWidth, 320)
    var typed = VisualDocument("입력")
    typed.update(0) { $0.setContent(address) }
    XCTAssertNotNil(typed.applyTypedLine(0, address))
    guard case .image = typed.blocks.first?.kind else {
      return XCTFail("Return should embed the URL.")
    }
    for link in [
      "https://shop.example/product?image=sample.png", "[주소](\(address))", "설명 \(address)",
      "http://cdn.example/sample.png", "https://user:password@cdn.example/sample.png",
      "https://example.org/a.jpg and https://example.org/b.jpg", "`\(address)`",
    ] {
      guard case .paragraph = ReadingDocument(link).blocks.first else { return XCTFail(link) }
    }
  }

  func testResizingAMarkdownImageWithAnExternalAddressKeepsOneImage() throws {
    let address = "https://cdn.example/a%20b(1).png?size=42&crop=a%2Fb"
    var doc = VisualDocument("![](<" + address + ">)")
    doc.update(0) { $0.setImageWidth(320) }
    XCTAssertEqual(doc.markdown, "![320](<" + address + ">)")
    let reparsed = VisualDocument(doc.markdown)
    XCTAssertEqual(try XCTUnwrap(reparsed.blocks.first).imageWidth, 320)
    doc.update(0) { $0.setImageWidth(nil) }
    XCTAssertEqual(doc.markdown, "![](<" + address + ">)")
  }

  func testImageWidthIsWrittenTheWayObsidianReadsIt() {
    for (source, sized) in [
      ("![[그림.png]]", "![[그림.png|640]]"), ("![[그림.png|300]]", "![[그림.png|640]]"),
      ("![[그림.png|설명]]", "![[그림.png|설명|640]]"), ("![설명](a.png)", "![설명|640](a.png)"),
      ("![](a.png)", "![640](a.png)"), ("![설명|200x100](a.png)", "![설명|640](a.png)"),
    ] {
      var document = VisualDocument("앞\n\n" + source + "\n\n뒤")
      document.update(1) { $0.setImageWidth(640) }
      XCTAssertEqual(document.markdown, "앞\n\n" + sized + "\n\n뒤")
      XCTAssertEqual(document.blocks[1].imageWidth, 640)
      XCTAssertEqual(VisualDocument(document.markdown).blocks[1].imageWidth, 640, sized)
      document.update(1) { $0.setImageWidth(nil) }
      XCTAssertNil(VisualDocument(document.markdown).blocks[1].imageWidth)
    }
  }

  func testReadingKeepsInlineMarkdownOfHeadingsAndCells() {
    let source = "## 제목 `코드` ##\n\n| **굵게** | a \\| b |\n| --- | --- |\n| `x` | 끝 |"
    let reading = ReadingDocument(source).records
    let visual = VisualDocument(source).blocks
    XCTAssertEqual(reading[0].heading, "제목 `코드`")
    XCTAssertEqual(reading[0].heading, visual[0].content)
    guard case .table(let rows) = reading[1].block else { return XCTFail("표") }
    XCTAssertEqual(rows, [["**굵게**", "a | b"], ["`x`", "끝"]])
  }

  func testPreviewContinuesPastAShortFirstParagraph() {
    let note = NoteMetadata(
      text: "# 제목\n\n결론\n\n배포는 화요일에 한다.\n\n## 준비\n\n- 백업을 확인한다", path: "a.md")
    XCTAssertEqual(note.preview, "결론 배포는 화요일에 한다. 백업을 확인한다")
  }
}
