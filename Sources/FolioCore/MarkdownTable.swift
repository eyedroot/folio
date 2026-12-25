import Foundation

/// Keep whitespace and separators outside a cell edit, including escaped pipes and CRLF.
public struct MarkdownTable: Sendable {
  private var lines: [String]
  private var breaks: [String]
  private var width: Int
  public private(set) var rowCount: Int
  public var columnCount: Int { width }
  public var markdown: String {
    zip(lines, breaks).map(+).joined()
  }

  public init?(_ markdown: String) {
    let split = SourceLines(markdown)
    let lines = split.contents
    guard lines.count >= 2 else { return nil }
    let separators = Self.ranges(lines[1])
    guard !separators.isEmpty, separators.count == Self.ranges(lines[0]).count,
      separators.allSatisfy({ String(lines[1][$0]).wholeMatch(of: /:?-+:?/) != nil })
    else { return nil }
    self.lines = lines
    self.breaks = split.endings
    self.width = separators.count
    self.rowCount = lines.count - 1
  }

  public func cell(_ row: Int, _ column: Int) -> String {
    guard row >= 0 && row < rowCount, (0..<width).contains(column) else { return "" }
    let line = lines[row == 0 ? 0 : row + 1]
    let ranges = Self.ranges(line)
    guard column < ranges.count else { return "" }
    return String(line[ranges[column]]).replacingOccurrences(of: "\\|", with: "|")
  }

  public func alignment(_ column: Int) -> MediaAlignment? {
    let line = lines[1]
    let ranges = Self.ranges(line)
    guard ranges.indices.contains(column) else { return nil }
    let marks = line[ranges[column]]
    if marks.hasPrefix(":") { return marks.hasSuffix(":") ? .center : .left }
    return marks.hasSuffix(":") ? .right : nil
  }

  public mutating func setAlignment(_ alignment: MediaAlignment?, column: Int) {
    let ranges = Self.ranges(lines[1])
    guard ranges.indices.contains(column) else { return }
    let original = lines[1][ranges[column]]
    let rule = String(original.filter { $0 == "-" })
    let start = alignment == .left || alignment == .center ? ":" : ""
    let end = alignment == .right || alignment == .center ? ":" : ""
    lines[1].replaceSubrange(ranges[column], with: start + rule + end)
  }

  public mutating func setCell(_ text: String, row: Int, column: Int) {
    guard row >= 0 && row < rowCount, (0..<width).contains(column) else { return }
    let i = row == 0 ? 0 : row + 1
    var ranges = Self.ranges(lines[i])
    while ranges.count <= column {
      let hasTrailingPipe = lines[i].trimmingCharacters(in: .whitespaces).hasSuffix("|")
      lines[i] += hasTrailingPipe ? "  |" : " |  |"
      let newRanges = Self.ranges(lines[i])
      guard newRanges.count > ranges.count else { return }
      ranges = newRanges
    }
    let safe = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
      .joined(separator: "<br>").replacingOccurrences(of: "\\|", with: "|").replacingOccurrences(
        of: "|", with: "\\|")
    lines[i].replaceSubrange(ranges[column], with: safe)
  }

  public mutating func appendRow() {
    let ending = breaks.last ?? ""
    breaks[breaks.count - 1] = breaks.first(where: { !$0.isEmpty }) ?? "\n"
    lines.append("|" + String(repeating: "  |", count: width))
    breaks.append(ending)
    rowCount += 1
  }

  public mutating func appendColumn() {
    for i in lines.indices {
      let value = i == 1 ? "---" : ""
      let endsWithPipe = lines[i].trimmingCharacters(in: .whitespaces).hasSuffix("|")
      lines[i] += (endsWithPipe ? " " : " | ") + value + " |"
    }
    width += 1
  }

  private static func ranges(_ line: String) -> [Range<String.Index>] {
    var dividers: [String.Index] = []
    var escaped = false
    for i in line.indices {
      if line[i] == "|" && !escaped { dividers.append(i) }
      escaped = line[i] == "\\" && !escaped
    }
    var ranges = [Range<String.Index>]()
    var start = line.startIndex
    for end in dividers + [line.endIndex] {
      let candidate = line[start..<end]
      let left = candidate.firstIndex(where: { !$0.isWhitespace })
      if let left, let right = candidate.lastIndex(where: { !$0.isWhitespace }) {
        ranges.append(left..<line.index(after: right))
      } else if start != line.startIndex && end != line.endIndex {
        let middle = line.index(start, offsetBy: candidate.count / 2)
        ranges.append(middle..<middle)
      }
      if end != line.endIndex { start = line.index(after: end) }
    }
    return ranges
  }
}

struct SourceLines {
  var contents: [String] = []
  var endings: [String] = []

  init(_ source: String) {
    var start = source.startIndex
    for index in source.indices where source[index].isNewline {
      contents.append(String(source[start..<index]))
      endings.append(String(source[index]))
      start = source.index(after: index)
    }
    if start < source.endIndex || source.isEmpty {
      contents.append(String(source[start...]))
      endings.append("")
    }
  }
  var newline: String { endings.first(where: { !$0.isEmpty }) ?? "\n" }

  func content(_ range: Range<Int>) -> String {
    var text = ""
    for i in range {
      text.append(contentsOf: contents[i])
      if i + 1 < range.upperBound { text.append(contentsOf: endings[i]) }
    }
    return text
  }
}
