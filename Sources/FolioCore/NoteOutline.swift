import Foundation
import Markdown

/// Where the parts of a note are, by line. Lines count from 1 and include the front matter.
public struct NoteOutline: Sendable {
  /// Stands before the name when a tag is the target of a link.
  public static let tagScheme = "folio-tag:"

  public struct Heading: Sendable, Equatable {
    public let level: Int
    public let title: String
    public let line: Int
    /// The first line of the text below the heading. A heading can take two lines.
    public let bodyLine: Int
    /// The last line before the next heading of the same or a higher level.
    public let endLine: Int
  }
  public struct Task: Sendable, Equatable {
    public let line: Int
    public let text: String
    public let done: Bool
    public let heading: String?
  }

  public let headings: [Heading]
  public let tasks: [Task]
  public let lineCount: Int

  public init(_ text: String) {
    let lines = NoteLines(text)
    let start = FrontMatter(lines)?.bodyLine ?? 1
    // Blank lines in place of the front matter keep the line numbers.
    let body =
      String(repeating: "\n", count: start - 1)
      + (start <= lines.count ? String(text[lines.ranges[start - 1].lowerBound...]) : "")
    let document = Document(parsing: body, options: [.disableSmartOpts])
    var found = [(level: Int, title: String, first: Int, last: Int)]()
    for case let heading as Markdown.Heading in document.children {
      guard let range = heading.range else { continue }
      let first = range.lowerBound.line
      var last = first
      // The parser's end of an underlined heading is not reliable with every line break.
      if lines[first].drop(while: { $0 == " " }).first != "#" {
        last = (first...lines.count).first { $0 > first && Self.isUnderline(lines[$0]) } ?? first
      }
      found.append(
        (heading.level, heading.plainText.trimmingCharacters(in: .whitespaces), first, last))
    }
    headings = found.enumerated().map { index, item in
      let next = found[(index + 1)...].first { $0.level <= item.level }
      return Heading(
        level: item.level, title: item.title, line: item.first, bodyLine: item.last + 1,
        endLine: next.map { $0.first - 1 } ?? lines.count)
    }
    var walker = TaskWalker()
    walker.visit(document)
    let sections = headings
    tasks = walker.lines.sorted { $0.line < $1.line }.map { item in
      Task(
        line: item.line, text: Self.taskText(lines[item.line]), done: item.done,
        heading: sections.last { $0.line < item.line }?.title)
    }
    lineCount = lines.count
  }

  private static var taskMarker: Regex<(Substring, Substring)> {
    /^(?:[ \t>]*(?:[-+*]|\d{1,9}[.)])[ \t]+)+\[([ xX])\](?:[ \t]+|$)/
  }

  private static func isUnderline(_ line: Substring) -> Bool {
    let marks = line.trimmingCharacters(in: .whitespacesAndNewlines)
    return !marks.isEmpty && (marks.allSatisfy { $0 == "=" } || marks.allSatisfy { $0 == "-" })
  }

  private static func taskText(_ line: Substring) -> String {
    guard let match = line.prefixMatch(of: taskMarker) else {
      return line.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return line[match.range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// The heading whose title matches, or whose path of titles does, as in `Plan > Friday`.
  public func headings(matching name: String) -> [Heading] {
    let parts = name.split(separator: ">").map {
      $0.trimmingCharacters(in: CharacterSet(charactersIn: "# \t")).searchForm
    }
    let exact = headings.filter { $0.title.searchForm == name.searchForm }
    if !exact.isEmpty { return exact }
    guard let title = parts.last else { return [] }
    return headings.filter { heading in
      guard heading.title.searchForm == title else { return false }
      var rest = parts.dropLast()
      for parent in headings.reversed()
      where parent.line < heading.line && parent.endLine >= heading.endLine
        && parent.level < heading.level
      {
        if parent.title.searchForm == rest.last { rest.removeLast() }
      }
      return rest.isEmpty
    }
  }

  /// Returns the text with one task changed and every other byte kept.
  public static func settingTask(_ text: String, line: Int, done: Bool) -> String? {
    guard NoteOutline(text).tasks.contains(where: { $0.line == line }) else { return nil }
    let lines = NoteLines(text)
    guard let match = lines[line].prefixMatch(of: taskMarker) else { return nil }
    if (match.1 != " ") == done { return text }
    var result = text
    result.replaceSubrange(match.1.startIndex..<match.1.endIndex, with: done ? "x" : " ")
    return result
  }

  /// Tags in the body and in the `tags` property, without the number sign.
  public static func tags(_ text: String) -> [String] {
    let lines = NoteLines(text)
    let front = FrontMatter(lines)
    var tags = [String]()
    func add(_ raw: String) {
      let tag = raw.trimmingCharacters(in: CharacterSet(charactersIn: "# \t\"'/"))
      if !tag.isEmpty, !tag.allSatisfy(\.isNumber),
        !tags.contains(where: { $0.searchForm == tag.searchForm })
      {
        tags.append(tag)
      }
    }
    for property in front?.properties ?? []
    where ["tags", "tag"].contains(property.key.lowercased()) {
      for value in property.values {
        for tag in value.split(whereSeparator: { $0 == "," || $0 == " " }) { add(String(tag)) }
      }
    }
    var fence: (mark: Character, count: Int)?
    let start = front?.bodyLine ?? 1
    guard start <= lines.count else { return tags }
    for number in start...lines.count {
      let line = lines[number].drop { $0 == " " || $0 == "\t" || $0 == ">" }
      if let mark = line.first, mark == "`" || mark == "~" {
        let count = line.prefix { $0 == mark }.count
        if let open = fence {
          if mark == open.mark, count >= open.count { fence = nil }
          continue
        }
        if count >= 3 {
          fence = (mark, count)
          continue
        }
      }
      guard fence == nil, line.contains("#") else { continue }
      let visible = line.replacing(/`[^`]*`/, with: "``")
      for match in visible.matches(of: /(?:^|[\s(])#([\p{L}\p{N}\p{M}_\/\-]+)/) {
        add(String(match.1))
      }
    }
    return tags
  }
}

private struct TaskWalker: MarkupWalker {
  var lines = [(line: Int, done: Bool)]()
  var depth = 0
  mutating func defaultVisit(_ markup: Markup) {
    guard depth < 64 else { return }
    depth += 1
    descendInto(markup)
    depth -= 1
  }
  mutating func visitListItem(_ item: ListItem) {
    if let checkbox = item.checkbox, let line = item.range?.lowerBound.line {
      lines.append((line, checkbox == .checked))
    }
    defaultVisit(item)
  }
}

/// The lines of a text with their terminators. The subscript counts from 1.
public struct NoteLines: Sendable {
  public let text: String
  public let ranges: [Range<String.Index>]
  public var count: Int { ranges.count }
  /// The terminator used first in the text, for lines that are added to it.
  public let newline: String

  public init(_ text: String) {
    var text = text
    text.makeContiguousUTF8()
    self.text = text
    var ranges = [Range<String.Index>]()
    var start = text.startIndex
    var newline: String?
    // A line break with a carriage return is one character.
    for index in text.indices where text[index].isLineTerminator {
      let end = text.index(after: index)
      if newline == nil { newline = String(text[index..<end]) }
      ranges.append(start..<end)
      start = end
    }
    if start < text.endIndex || ranges.isEmpty { ranges.append(start..<text.endIndex) }
    self.ranges = ranges
    self.newline = newline ?? "\n"
  }

  public subscript(_ line: Int) -> Substring { text[ranges[line - 1]] }

  /// The text of the lines, or an empty text when `first` is after `last`.
  public func text(_ first: Int, _ last: Int) -> String {
    guard first <= last else { return "" }
    return String(text[ranges[first - 1].lowerBound..<ranges[last - 1].upperBound])
  }

  public func adapt(_ added: String) -> String {
    var result = ""
    for character in added { result += character.isLineTerminator ? newline : String(character) }
    return result
  }
}

extension Character {
  fileprivate var isLineTerminator: Bool { self == "\n" || self == "\r\n" || self == "\r" }
}

/// The YAML block at the start of a note. Folio changes whole top-level keys and leaves the rest.
public struct FrontMatter: Sendable {
  public struct Property: Sendable, Equatable {
    public let key: String
    /// One item for a plain value, several for a list. Nested values are kept as written.
    public let values: [String]
    public let isList: Bool
    let lines: ClosedRange<Int>
  }
  public let properties: [Property]
  /// The first line after the closing marker.
  public let bodyLine: Int

  public init?(_ text: String) { self.init(NoteLines(text)) }

  init?(_ lines: NoteLines) {
    func trimmed(_ line: Int) -> String {
      lines[line].trimmingCharacters(in: .whitespacesAndNewlines)
    }
    guard lines.count > 1, trimmed(1) == "---",
      let end = (2...lines.count).prefix(512).first(where: {
        trimmed($0) == "---" || trimmed($0) == "..."
      })
    else { return nil }
    bodyLine = end + 1
    var result = [Property]()
    var line = 2
    while line < end {
      let raw = lines[line]
      guard let match = raw.prefixMatch(of: /([^\s#\-:][^:]*|"[^"]+"):(?:\s+|$)/) else {
        line += 1
        continue
      }
      var last = line
      for next in (line + 1)..<max(line + 1, end) {
        guard let first = lines[next].first else { break }
        if first == " " || first == "\t" || first == "-" {
          last = next
        } else if !trimmed(next).isEmpty {
          break
        }
      }
      let head = raw[match.range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
      let rest = line < last ? ((line + 1)...last).map(trimmed).filter { !$0.isEmpty } : []
      let key = Self.plain(String(match.1))
      if head.hasPrefix("["), head.hasSuffix("]"), rest.isEmpty {
        let items = head.dropFirst().dropLast().split(separator: ",").map { Self.plain(String($0)) }
        result.append(Property(key: key, values: items, isList: true, lines: line...last))
      } else if head.isEmpty, !rest.isEmpty, rest.allSatisfy({ $0.hasPrefix("- ") }) {
        let items = rest.map { Self.plain(String($0.dropFirst(2))) }
        result.append(Property(key: key, values: items, isList: true, lines: line...last))
      } else {
        let value = ([head] + rest).filter { !$0.isEmpty }.joined(separator: "\n")
        result.append(
          Property(key: key, values: [Self.plain(value)], isList: false, lines: line...last))
      }
      line = last + 1
    }
    properties = result
  }

  private static func plain(_ raw: String) -> String {
    let value = raw.trimmingCharacters(in: .whitespaces)
    if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
      return (try? JSONDecoder().decode(String.self, from: Data(value.utf8)))
        ?? String(value.dropFirst().dropLast())
    }
    if value.count >= 2, value.hasPrefix("'"), value.hasSuffix("'") {
      return value.dropFirst().dropLast().replacingOccurrences(of: "''", with: "'")
    }
    return value
  }

  public enum Value: Sendable, Equatable {
    case scalar(String)
    /// Written without quotation marks, for numbers and booleans.
    case literal(String)
    case list([String])
  }

  /// Sets or, with `nil`, removes top-level keys. Returns `nil` when a key occurs twice.
  public static func updating(_ text: String, _ changes: [(key: String, value: Value?)]) -> String?
  {
    var text = text
    for (key, value) in changes {
      let lines = NoteLines(text)
      let front = FrontMatter(lines)
      let existing = front?.properties.filter { $0.key == key } ?? []
      guard existing.count < 2 else { return nil }
      let written = value.map { write(key, $0, newline: lines.newline) } ?? ""
      if let property = existing.first {
        let range =
          lines.ranges[property.lines.lowerBound - 1]
          .lowerBound..<lines.ranges[
            property.lines.upperBound - 1
          ].upperBound
        text.replaceSubrange(range, with: written)
      } else if value != nil, let front {
        text.insert(contentsOf: written, at: lines.ranges[front.bodyLine - 2].lowerBound)
      } else if value != nil {
        text = "---" + lines.newline + written + "---" + lines.newline + text
      }
    }
    return text
  }

  private static func write(_ key: String, _ value: Value, newline: String) -> String {
    switch value {
    case .scalar(let text): quoted(key) + ": " + quoted(text) + newline
    case .literal(let text): quoted(key) + ": " + text + newline
    case .list(let items):
      items.isEmpty
        ? quoted(key) + ": []" + newline
        : quoted(key) + ":" + newline
          + items.map { "  - " + quoted($0) + newline }.joined()
    }
  }

  private static func quoted(_ text: String) -> String {
    let words = ["true", "false", "yes", "no", "on", "off", "null"]
    if text.wholeMatch(of: /[\p{L}\p{N}](?:[\p{L}\p{N}\p{M} _.\/\-]*[\p{L}\p{N}\p{M}_.\/\-])?/)
      != nil,
      !words.contains(text.lowercased()), Double(text) == nil
    {
      return text
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = .withoutEscapingSlashes
    return (try? encoder.encode(text)).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
  }
}

extension TextDiff {
  /// Changes with a few unchanged lines around them, in the unified format.
  public func unified(context: Int = 2) -> String {
    DiffRow.rows(lines.map(\.kind), context: context).map { row in
      switch row {
      case .fold(let range): "@@ \(range.count) unchanged lines @@"
      case .item(let index):
        switch lines[index].kind {
        case .same: " " + lines[index].text
        case .added: "+" + lines[index].text
        case .removed: "-" + lines[index].text
        }
      }
    }.joined(separator: "\n")
  }
}
