import FolioCore
import FolioEditor
import XCTest

@testable import FolioApp

@MainActor final class SlashCommandsTests: XCTestCase {
  private func note(_ path: String, _ title: String) -> NoteSummary {
    NoteSummary(path: path, title: title, preview: "", modified: .distantPast)
  }

  func testSearchesCommandsInKoreanAndEnglish() {
    XCTAssertEqual(
      SlashCommands.items("제목", notes: [], current: nil).first?.action, .format(.heading(1)))
    XCTAssertEqual(
      SlashCommands.items("quote", notes: [], current: nil).first?.action, .format(.quote))
    XCTAssertEqual(
      SlashCommands.items("체크", notes: [], current: nil).first?.action, .format(.checkbox))
    XCTAssertEqual(SlashCommands.items("table", notes: [], current: nil).first?.id, "table")
  }

  func testImageInsertionIsVisibleWithoutScrollingAndSearchableByName() {
    let visible = SlashCommands.items("", notes: [], current: nil).prefix(8)
    XCTAssertTrue(
      visible.contains { $0.id == "image" && $0.title == "이미지 삽입" && $0.detail == "파일 또는 URL" })
    for query in ["이미지", "사진", "image", "img", "photo", "이미지 URL", "image url"] {
      XCTAssertEqual(SlashCommands.items(query, notes: [], current: nil).first?.id, "image", query)
    }
  }

  func testSearchExcludesCurrentAndNonMarkdownAndCreatesNoteLinks() {
    let notes = [note("폴더/회의.md", "주간 회의"), note("현재.md", "현재"), note("다른.xlsx", "다른")]
    let results = SlashCommands.items("링크 회의", notes: notes, current: "현재.md")
    XCTAssertEqual(results.count, 1)
    XCTAssertEqual(results.first?.action, .insert("[[폴더/회의.md]]"))
    XCTAssertTrue(SlashCommands.items("링크 현재", notes: notes, current: "현재.md").isEmpty)
    XCTAssertTrue(SlashCommands.items("링크 다른", notes: notes, current: "현재.md").isEmpty)
  }

  func testEmbeddedNoteIsABlock() {
    let notes = [note("폴더/회의.md", "회의")]
    XCTAssertEqual(
      SlashCommands.items("embed 회의", notes: notes, current: nil).first?.action,
      .block("![[폴더/회의.md]]"))
  }

  func testLinkResolvesToSelectedNoteWhenRelativePathCollides() {
    let notes = [note("폴더/회의.md", "회의"), note("다른/폴더/회의.md", "다른 회의"), note("다른/현재.md", "현재")]
    let items = SlashCommands.items("링크 회의", notes: notes, current: "다른/현재.md")
    guard let selected = items.first(where: { $0.id == "폴더/회의.md" }),
      case .insert(let markdown) = selected.action
    else {
      return XCTFail("Missing note link")
    }
    XCTAssertEqual(markdown, "[[/폴더/회의.md|회의]]")
    let target = String(markdown.dropFirst(2).dropLast(2))
    XCTAssertEqual(NoteResolver(notes).resolve(target, from: "다른/현재.md"), ["폴더/회의.md"])
  }

  func testReservedCharactersAreEncodedInNoteTargets() {
    let notes = [note("폴더/회의 #1.md", "회의 #1")]
    guard
      case .insert(let markdown)? = SlashCommands.items("링크 회의", notes: notes, current: nil).first?
        .action
    else {
      return XCTFail("Missing note link")
    }
    let target = String(markdown.dropFirst(2).dropLast(2))
    XCTAssertEqual(NoteResolver(notes).resolve(target, from: "현재.md"), ["폴더/회의 #1.md"])
  }
}
