import FolioCore
import Foundation
import XCTest

@testable import FolioApp

final class EmbeddedNoteTests: XCTestCase {
  private func fixture() throws -> (URL, Vault, [NoteSummary]) {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(
      at: root.appending(path: "폴더"), withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    _ = try vault.create("폴더/원본.md", text: "# 원본\n\n원본 내용")
    _ = try vault.create(
      "폴더/대상 #1.md", text: "# 대상\n\n첫 문단\n\n## 중간\n\n선택한 문단\n\n### 하위\n\n하위 내용\n\n## 다음\n\n제외할 문단")
    let notes = [
      NoteSummary(path: "폴더/원본.md", title: "원본", preview: "", modified: .distantPast),
      NoteSummary(
        path: "폴더/대상 #1.md", title: "대상", preview: "", modified: .distantPast, aliases: ["별칭"]),
    ]
    return (root, vault, notes)
  }

  func testWikiEmbedsReachBothReadingAndVisualViews() throws {
    let (root, vault, notes) = try fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    for markdown in ["![[대상 %231.md]]", "![[별칭]]", "![[대상 %231.md#중간|표시]]"] {
      guard case .image(let readingTarget)? = ReadingDocument(markdown).records.first?.block,
        case .image(let visualTarget)? = VisualDocument(markdown).blocks.first?.kind
      else { return XCTFail("The embed must be a block in both modes") }
      XCTAssertEqual(readingTarget, visualTarget)
      guard
        case .content = try EmbeddedNoteLoader.load(
          target: readingTarget, source: "폴더/원본.md", vault: vault, notes: notes,
          ancestors: ["폴더/원본.md"])
      else {
        return XCTFail("The embed must resolve in both modes")
      }
    }
  }

  func testResolvesEncodedPathAndAliasWithoutChangingVault() throws {
    let (root, vault, notes) = try fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let before = try Data(contentsOf: root.appending(path: "폴더/대상 #1.md"))
    for target in ["대상 %231.md", "별칭", "폴더/대상 %231.md|표시"] {
      guard
        case .content(let result) = try EmbeddedNoteLoader.load(
          target: target, source: "폴더/원본.md", vault: vault, notes: notes, ancestors: ["폴더/원본.md"])
      else {
        return XCTFail("Missing embedded note for \(target)")
      }
      XCTAssertEqual(result.path, "폴더/대상 #1.md")
      XCTAssertGreaterThan(result.records.count, 1)
    }
    XCTAssertEqual(try Data(contentsOf: root.appending(path: "폴더/대상 #1.md")), before)
  }

  func testHeadingEmbedIncludesSubheadingsAndStopsAtNextPeer() throws {
    let (root, vault, notes) = try fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    guard
      case .content(let result) = try EmbeddedNoteLoader.load(
        target: "대상 %231.md#중간", source: "폴더/원본.md", vault: vault, notes: notes,
        ancestors: ["폴더/원본.md"])
    else {
      return XCTFail("Missing heading")
    }
    let descriptions = result.records.map { String(describing: $0.block) }.joined(separator: " ")
    XCTAssertTrue(descriptions.contains("선택한 문단"))
    XCTAssertTrue(descriptions.contains("하위 내용"))
    XCTAssertFalse(descriptions.contains("첫 문단"))
    XCTAssertFalse(descriptions.contains("제외할 문단"))
  }

  func testMissingHeadingAndRecursiveEmbedAreExplicit() throws {
    let (root, vault, notes) = try fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    guard
      case .missingHeading = try EmbeddedNoteLoader.load(
        target: "대상 %231.md#없음", source: "폴더/원본.md", vault: vault, notes: notes,
        ancestors: ["폴더/원본.md"])
    else {
      return XCTFail("A missing heading must be visible")
    }
    guard
      case .recursive = try EmbeddedNoteLoader.load(
        target: "원본.md", source: "폴더/원본.md", vault: vault, notes: notes, ancestors: ["폴더/원본.md"])
    else {
      return XCTFail("A recursive embed must not load")
    }
  }

  func testPreviewIsBoundedAndOriginalUnchanged() throws {
    let (root, vault, _) = try fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let text = (0..<130).map { "문단 \($0)" }.joined(separator: "\n\n")
    _ = try vault.create("large.md", text: text)
    let notes = [NoteSummary(path: "large.md", title: "large", preview: "", modified: .distantPast)]
    guard
      case .content(let result) = try EmbeddedNoteLoader.load(
        target: "large.md", source: "폴더/원본.md", vault: vault, notes: notes, ancestors: [])
    else {
      return XCTFail("Missing preview")
    }
    XCTAssertTrue(result.truncated)
    XCTAssertEqual(result.records.count, 100)
    XCTAssertEqual(try vault.read("large.md").text, text)
  }

  func testEmbedAliasIsTheVisibleTitle() {
    XCTAssertEqual(EmbeddedNoteLoader.title("대상.md|표시 이름", fallback: "대상"), "표시 이름")
    XCTAssertEqual(EmbeddedNoteLoader.title("대상.md|", fallback: "대상"), "대상")
  }

  func testLargeNoteIsNotReadIntoPreview() throws {
    let (root, vault, _) = try fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let text = String(repeating: "a", count: 300 * 1024)
    _ = try vault.create("large.md", text: text)
    let notes = [NoteSummary(path: "large.md", title: "large", preview: "", modified: .distantPast)]
    guard
      case .tooLarge = try EmbeddedNoteLoader.load(
        target: "large.md", source: "폴더/원본.md", vault: vault, notes: notes, ancestors: [])
    else {
      return XCTFail("Large notes need an explicit open action")
    }
    XCTAssertEqual(try vault.read("large.md").text, text)
  }

  func testLinksInEmbeddedNoteResolveFromThatNote() throws {
    let notes = [
      NoteSummary(path: "폴더/회의.md", title: "회의", preview: "", modified: .distantPast),
      NoteSummary(path: "폴더/하위/회의.md", title: "하위 회의", preview: "", modified: .distantPast),
    ]
    XCTAssertEqual(
      EmbeddedNoteLoader.link("회의.md#제목", from: "폴더/하위/메모.md", notes: notes), "/폴더/하위/회의.md#제목")
    XCTAssertEqual(
      EmbeddedNoteLoader.link("https://example.com", from: "폴더/하위/메모.md", notes: notes),
      "https://example.com")
  }
}
