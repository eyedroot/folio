import Foundation
import Markdown

public enum ReadingBlock: Sendable {
  case heading(Int, String)
  case paragraph(String)
  case list(marker: String, checked: Bool?, line: Int, depth: Int, text: String)
  case table([[String]])
  case quote(String)
  case callout(ObsidianCallout)
  case image(String)
  case code(String)
  case separator
}

public enum MediaAlignment: String, CaseIterable, Sendable {
  case left, center, right
  public var comment: String { "<!-- folio-align: \(rawValue) -->" }
}

public struct ReadingRecord: Sendable {
  public let block: ReadingBlock
  public let lines: Range<Int>
  public let language: String?
  public let placement: MediaAlignment?
  public let columns: [MediaAlignment?]
  public let tableFormat: TableFormat
  let metadataLines: Int
  /// The heading as it is written, with its inline Markdown.
  public let heading: String?

  public static func fileTitle(_ title: String) -> ReadingRecord {
    let escaped = title.map { "\\*~=`[]|_<>#&".contains($0) ? "\\" + String($0) : String($0) }
      .joined()
    return ReadingRecord(.heading(1, title), lines: 0..<0, heading: escaped)
  }

  public init(
    _ block: ReadingBlock, lines: Range<Int>, language: String? = nil,
    placement: MediaAlignment? = nil, columns: [MediaAlignment?] = [], heading: String? = nil,
    tableFormat: TableFormat = TableFormat(), metadataLines: Int = 0
  ) {
    self.block = block
    self.lines = lines
    self.language = language
    self.placement = placement
    self.columns = columns
    self.heading = heading
    self.tableFormat = tableFormat
    self.metadataLines = metadataLines
  }
}

public struct ReadingDocument: Sendable {
  public let records: [ReadingRecord]
  public var blocks: [ReadingBlock] { records.map(\.block) }

  public init(_ source: String) {
    let lines = source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    var result = [ReadingRecord]()
    var frontEnd = 0
    if lines.first == "---",
      let end = lines.dropFirst().prefix(511).firstIndex(where: { $0 == "---" || $0 == "..." })
    {
      frontEnd = end + 1
    }
    let body =
      frontEnd == 0
      ? source
      : String(repeating: "\n", count: frontEnd) + lines.dropFirst(frontEnd).joined(separator: "\n")
    let document = Document(parsing: body, options: [.disableSmartOpts])

    func raw(_ node: Markup) -> String {
      guard let range = node.range else { return "" }
      let first = range.lowerBound.line - 1
      let last = range.upperBound.line - 1
      guard first >= 0, last >= first, last < lines.count else { return "" }
      var parts = [String]()
      for line in first...last {
        let bytes = lines[line].utf8
        let start = line == first ? max(0, range.lowerBound.column - 1) : 0
        let end = line == last ? range.upperBound.column - 1 : bytes.count
        parts.append(
          String(decoding: bytes.dropFirst(start).prefix(max(0, end - start)), as: UTF8.self))
      }
      return parts.joined(separator: "\n")
    }

    func emit(
      _ block: ReadingBlock, node: Markup, language: String? = nil,
      columns: [MediaAlignment?] = [], media: Bool = false
    ) {
      guard let span = node.range else { return }
      let first = max(0, span.lowerBound.line - 1)
      let end = min(lines.count, span.upperBound.line)
      guard first < end else { return }
      var alignment: MediaAlignment?
      var format = TableFormat()
      var metadataLines = 0
      if media {
        var cursor = first
        var foundFormat = false
        while cursor > 0 {
          let line = String(lines[cursor - 1])
          if alignment == nil,
            let choice = MediaAlignment.allCases.first(where: { $0.comment == line })
          {
            alignment = choice
          } else if !foundFormat, case .table(let rows) = block,
            let parsed = TableFormat(
              comment: line, rows: rows.count, columns: rows.map(\.count).max() ?? 0)
          {
            format = parsed
            foundFormat = true
          } else {
            break
          }
          cursor -= 1
        }
        while let previous = result.last, previous.lines.lowerBound >= cursor,
          previous.lines.upperBound <= first
        {
          result.removeLast()
        }
        metadataLines = first - cursor
      }
      var heading: String?
      if case .heading(let level, let title) = block {
        heading =
          HeadingParts(
            lines[first..<end].joined(separator: "\n"), level: level, title: title
          ).content
      }
      result.append(
        ReadingRecord(
          block, lines: first..<end, language: language,
          placement: alignment, columns: columns, heading: heading,
          tableFormat: format, metadataLines: metadataLines))
    }

    func append(_ node: Markup, depth: Int = 0) {
      guard depth < 32, (node.range?.lowerBound.line ?? 1) > frontEnd else { return }
      switch node {
      case let heading as Heading:
        emit(.heading(heading.level, heading.plainText), node: node)
      case let paragraph as Paragraph:
        let text = raw(paragraph)
        if paragraph.childCount == 1, let only = paragraph.child(at: 0) as? Image,
          let source = only.source
        {
          let size = only.plainText.split(separator: "|").last.map(String.init) ?? ""
          let sized = size.wholeMatch(of: /\d+(?:x\d+)?/) != nil
          emit(.image(sized ? source + "|" + size : source), node: node, media: true)
        } else if text.hasPrefix("![["), text.hasSuffix("]]"),
          !text.dropFirst(3).dropLast(2).contains("]]"), !text.contains("\n")
        {
          emit(.image(String(text.dropFirst(3).dropLast(2))), node: node, media: true)
        } else if RemoteImageTarget.isDirectImage(text) {
          emit(.image(text), node: node, media: true)
        } else {
          emit(.paragraph(text), node: node)
        }
      case let table as Table:
        let rows =
          MarkdownTable(raw(table)).map { source in
            (0..<source.rowCount).map { row in
              (0..<source.columnCount).map { source.cell(row, $0) }
            }
          }
          ?? [Array(table.head.cells.map { $0.plainText })]
          + table.body.rows.map { row in Array(row.cells.map { $0.plainText }) }
        let columns: [MediaAlignment?] = table.columnAlignments.map {
          switch $0 {
          case .left: .left
          case .center: .center
          case .right: .right
          case nil: nil
          }
        }
        emit(.table(rows), node: node, columns: columns, media: true)
      case let code as CodeBlock:
        emit(
          .code(code.code), node: node,
          language: code.language?.split(whereSeparator: \.isWhitespace).first.map(String.init))
      case is ThematicBreak: emit(.separator, node: node)
      case is BlockQuote:
        let content = raw(node).split(separator: "\n", omittingEmptySubsequences: false).map {
          line -> String in
          let unindented = line.drop(while: { $0 == " " || $0 == "\t" })
          guard unindented.first == ">" else { return String(line) }
          let rest = unindented.dropFirst()
          return String(rest.first == " " ? rest.dropFirst() : rest)
        }.joined(separator: "\n")
        if let callout = ObsidianCallout(quote: content) {
          emit(.callout(callout), node: node)
        } else {
          emit(.quote(content), node: node)
        }
      case is OrderedList, is UnorderedList:
        for (i, child) in node.children.enumerated() {
          guard let item = child as? ListItem else { continue }
          let marker = (node as? OrderedList).map { "\($0.startIndex + UInt(i))." } ?? "•"
          // An empty item has no paragraph, but it is still a line of the list.
          if item.childCount == 0, let line = item.range?.lowerBound.line, line <= lines.count {
            result.append(
              ReadingRecord(
                .list(
                  marker: marker, checked: item.checkbox.map { $0 == .checked }, line: line,
                  depth: depth, text: ""), lines: (line - 1)..<line))
          }
          for (j, part) in item.children.enumerated() {
            if j == 0, part is Paragraph {
              emit(
                .list(
                  marker: marker, checked: item.checkbox.map { $0 == .checked },
                  line: item.range?.lowerBound.line ?? 0, depth: depth, text: raw(part)), node: part
              )
            } else {
              append(part, depth: depth + 1)
            }
          }
        }
      default: emit(.paragraph(raw(node)), node: node)
      }
    }
    for node in document.children { append(node) }
    records = result
  }
}

/// A heading line split into its markers and the text between them.
struct HeadingParts {
  var prefix = ""
  var content: String
  var suffix = ""

  init(_ raw: String, level: Int, title: String) {
    content = raw
    if let match = raw.prefixMatch(of: /^[ \t]*#{1,6}(?:[ \t]+|$)/) {
      prefix = String(match.0)
      content = String(raw.dropFirst(prefix.count))
      if let ending = content.firstMatch(of: /[ \t]+#+[ \t]*$/) {
        suffix = String(ending.0)
        content = String(content[..<ending.range.lowerBound])
      }
    } else if let lineBreak = raw.firstIndex(where: \.isNewline) {
      content = String(raw[..<lineBreak])
      suffix = String(raw[lineBreak...])
    } else {
      prefix = String(repeating: "#", count: level) + " "
      content = title
    }
  }
}
