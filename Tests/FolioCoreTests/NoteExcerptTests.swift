import Foundation
import Testing

@testable import FolioCore

@Suite struct NoteExcerptTests {
  @Test func linesKeepTheirCaseAndMarkEveryMatch() {
    let excerpt = NoteExcerpt(
      "# 연동\n\nOAuth 토큰과 oauth 범위\n다른 줄\nMy OAUTH\noauth 4\noauth 5", matching: " oauth ")
    #expect(excerpt.total == 4)
    #expect(excerpt.lines.map(\.number) == [3, 5, 6])
    #expect(excerpt.lines[0].text == "OAuth 토큰과 oauth 범위")
    #expect(excerpt.lines[0].matches == [0..<5, 10..<15])
  }

  @Test func decomposedHangulMatches() {
    let excerpt = NoteExcerpt("기차 시간표".decomposedStringWithCanonicalMapping, matching: "시간")
    #expect(excerpt.lines.first?.matches == [3..<5])
  }

  @Test func longLinesAreCutAroundTheMatch() throws {
    let text = String(repeating: "가", count: 900) + "찾기" + String(repeating: "나", count: 900)
    let line = try #require(NoteExcerpt(text, matching: "찾기").lines.first)
    #expect(line.text.count <= 162)
    #expect(line.text.hasPrefix("…") && line.text.hasSuffix("…"))
    let match = try #require(line.matches.first)
    #expect(Array(line.text)[match].map(String.init).joined() == "찾기")
  }

  @Test func emptyQueryAndMissingTextGiveNothing() {
    #expect(NoteExcerpt("본문", matching: " ").lines.isEmpty)
    #expect(NoteExcerpt("본문", matching: "없음").total == 0)
  }

  @Test func exactRankingLeavesOutScatteredLetters() throws {
    let notes = ["배포 순서", "배고픈 날의 포도"].map {
      NoteSummary(path: $0 + ".md", title: $0, preview: "", modified: .distantPast)
    }
    #expect(try NoteIndex.rank(notes, matching: "배포", limit: 9).count == 2)
    #expect(
      try NoteIndex.rank(notes, matching: "배포", limit: 9, fuzzy: false).map(\.title) == ["배포 순서"])
  }
}
