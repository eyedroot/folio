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
      let hasTrailingPipe = Self.hasClosingPipe(lines[i], ranges: ranges)
      lines[i] += hasTrailingPipe ? "  |" : " |  |"
      let newRanges = Self.ranges(lines[i])
      guard newRanges.count > ranges.count else { return }
      ranges = newRanges
    }
    let range = ranges[column]
    var safe = ""
    var escaped = false
    for character in text {
      if character == "|" && !escaped { safe.append("\\") }
      if character.isNewline { safe += "<br>" } else { safe.append(character) }
      escaped = character == "\\" && !escaped
    }
    if escaped, range.upperBound < lines[i].endIndex, lines[i][range.upperBound] == "|" {
      safe.append("\\")
    }
    // An empty outside cell needs a pipe on each side, even in a table written without a border.
    if safe.allSatisfy(\.isWhitespace) {
      if column == 0, !lines[i][..<range.lowerBound].contains("|") { safe = "|" + safe }
      if column == ranges.count - 1, !lines[i][range.upperBound...].contains("|") { safe += "|" }
    }
    lines[i].replaceSubrange(range, with: safe)
  }

  public mutating func appendRow() { insertRow(at: rowCount) }

  mutating func insertRow(at index: Int) {
    guard (0...rowCount).contains(index) else { return }
    if index == 0 {
      let ending = breaks.first(where: { !$0.isEmpty }) ?? "\n"
      lines.insert("|" + String(repeating: "  |", count: width), at: 0)
      breaks.insert(ending, at: 0)
      lines.swapAt(1, 2)
      rowCount += 1
      return
    }
    let ending = breaks[index]
    if ending.isEmpty { breaks[index] = breaks.first(where: { !$0.isEmpty }) ?? "\n" }
    lines.insert("|" + String(repeating: "  |", count: width), at: index + 1)
    breaks.insert(ending, at: index + 1)
    rowCount += 1
  }

  public mutating func appendColumn() { insertColumn(at: width) }

  mutating func insertColumn(at index: Int) {
    guard (0...width).contains(index) else { return }
    for i in lines.indices {
      let ranges = Self.ranges(lines[i])
      let value = i == 1 ? "---" : ""
      if index == 0, let first = ranges.first {
        let opening = lines[i][..<first.lowerBound].contains("|") ? "" : "| "
        lines[i].insert(contentsOf: opening + value + " | ", at: first.lowerBound)
      } else if index < ranges.count {
        lines[i].insert(contentsOf: value + " | ", at: ranges[index].lowerBound)
      } else if index == ranges.count {
        let closed = Self.hasClosingPipe(lines[i], ranges: ranges)
        lines[i] += (closed ? " " : " | ") + value + " |"
      }
    }
    width += 1
  }

  mutating func deleteRows(_ range: Range<Int>) {
    guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= rowCount,
      range.count < rowCount
    else { return }
    let oldEnding = breaks.last ?? ""
    let start = range.lowerBound == 0 ? 2 : range.lowerBound + 1
    if range.lowerBound == 0 {
      // Promote the first surviving row without moving the Markdown alignment rule.
      lines[0] = lines[range.upperBound + 1]
      var header = TableLine(lines[0])
      var rule = TableLine(lines[1])
      let newWidth = max(width, header.cells.count)
      while header.cells.count < newWidth { header.cells.append("  ") }
      while rule.cells.count < newWidth { rule.cells.append(" --- ") }
      lines[0] = header.render(forceBorders: newWidth == 1)
      lines[1] = rule.render(forceBorders: newWidth == 1)
      width = newWidth
    }
    lines.removeSubrange(start..<(start + range.count))
    breaks.removeSubrange(start..<(start + range.count))
    breaks[breaks.count - 1] = oldEnding
    rowCount -= range.count
  }

  mutating func deleteColumns(_ range: Range<Int>) {
    guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= width,
      range.count < width
    else { return }
    for lineIndex in lines.indices {
      var line = TableLine(lines[lineIndex])
      let upper = min(range.upperBound, line.cells.count)
      if range.lowerBound < upper {
        line.cells.removeSubrange(range.lowerBound..<upper)
      }
      // A promoted first cell may start with a heading, list or block quote marker.
      lines[lineIndex] = line.render(
        forceBorders: range.lowerBound == 0 || width - range.count == 1)
    }
    width -= range.count
  }

  mutating func move(_ axis: TableFormat.Axis, range: Range<Int>, before boundary: Int) {
    let destination = boundary > range.upperBound ? boundary - range.count : boundary
    if axis == .row {
      var rows = [lines[0]] + Array(lines.dropFirst(2))
      let values = Array(rows[range])
      rows.removeSubrange(range)
      rows.insert(contentsOf: values, at: destination)
      if range.contains(0) || destination == 0 {
        var header = TableLine(rows[0])
        var rule = TableLine(lines[1])
        let newWidth = max(width, header.cells.count)
        while header.cells.count < newWidth { header.cells.append("  ") }
        while rule.cells.count < newWidth { rule.cells.append(" --- ") }
        rows[0] = header.render(forceBorders: true)
        lines[1] = rule.render(forceBorders: newWidth == 1)
        width = newWidth
      }
      lines = [rows[0], lines[1]] + Array(rows.dropFirst())
    } else {
      for index in lines.indices {
        var line = TableLine(lines[index])
        while line.cells.count < width { line.cells.append(index == 1 ? " --- " : "  ") }
        let values = Array(line.cells[range])
        line.cells.removeSubrange(range)
        line.cells.insert(contentsOf: values, at: destination)
        lines[index] = line.render(
          forceBorders: range.contains(0) || destination == 0 || width == 1)
      }
    }
  }

  private struct TableLine {
    var cells: [String]
    var prefix: String?
    var suffix: String?

    init(_ line: String) {
      var pieces: [String] = []
      var start = line.startIndex
      for index in MarkdownTable.dividers(in: line) {
        pieces.append(String(line[start..<index]))
        start = line.index(after: index)
      }
      pieces.append(String(line[start...]))
      let hasDivider = pieces.count > 1
      if hasDivider, pieces.first?.allSatisfy(\.isWhitespace) == true {
        prefix = pieces.removeFirst()
      }
      if hasDivider, pieces.last?.allSatisfy(\.isWhitespace) == true {
        suffix = pieces.removeLast()
      }
      cells = pieces
    }

    func render(forceBorders: Bool) -> String {
      let values = cells.isEmpty ? ["  "] : cells
      let open = prefix != nil || forceBorders || values[0].allSatisfy(\.isWhitespace)
      let close =
        suffix != nil || forceBorders || values[values.count - 1].allSatisfy(\.isWhitespace)
      var result = open ? (prefix ?? "") + "|" : ""
      for (index, value) in values.enumerated() {
        result += value
        if index + 1 < values.count || close {
          if value.reversed().prefix(while: { $0 == "\\" }).count % 2 == 1 { result += " " }
          result += "|"
        }
      }
      return result + (suffix ?? "")
    }
  }

  private static func hasClosingPipe(_ line: String, ranges: [Range<String.Index>]) -> Bool {
    guard let last = ranges.last else { return false }
    return line[last.upperBound...].contains("|")
  }

  private static func dividers(in line: String) -> [String.Index] {
    var dividers: [String.Index] = []
    var escaped = false
    for i in line.indices {
      if line[i] == "|" && !escaped { dividers.append(i) }
      escaped = line[i] == "\\" && !escaped
    }
    return dividers
  }

  private static func ranges(_ line: String) -> [Range<String.Index>] {
    var ranges = [Range<String.Index>]()
    var start = line.startIndex
    for end in dividers(in: line) + [line.endIndex] {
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
