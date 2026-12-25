import Foundation

public struct VisualBlock: Identifiable, Sendable {
  public var id: Int
  public private(set) var kind: ReadingBlock
  public private(set) var language: String?
  public private(set) var placement: MediaAlignment?
  public private(set) var table: MarkdownTable?
  public private(set) var content: String
  public private(set) var calloutTitle: String?
  public private(set) var prefix = ""
  public private(set) var suffix = ""
  public private(set) var original: String
  public var leading: String
  public let newline: String
  private var rawPlacement: String
  private var changeBody = false
  private var changeTitle = false
  private var calloutHeader = ""
  private var quotePrefixes = [String]()

  init(
    id: Int, record: ReadingRecord, raw: String, leading: String, newline: String, marker: String
  ) {
    self.id = id
    self.kind = record.block
    self.language = record.language
    self.placement = record.placement
    self.rawPlacement = marker
    self.original = raw
    self.content = raw
    self.leading = leading
    self.newline = newline
    switch record.block {
    case .heading(let level, let title):
      let parts = HeadingParts(raw, level: level, title: title)
      prefix = parts.prefix
      content = parts.content
      suffix = parts.suffix
    case .list:
      if let marker = raw.prefixMatch(
        of: /^[ \t]*(?:[+*-]|\d+[.)])(?:[ \t]+|$)(?:\[[ xX]\](?:[ \t]+|$))?/)
      {
        prefix = String(marker.0)
        content = String(raw.dropFirst(prefix.count))
      }
    case .callout(let callout):
      let lines = SourceLines(raw)
      calloutHeader = lines.contents.first ?? ""
      calloutTitle = callout.title
      content = callout.body
      quotePrefixes = Self.prefixes(lines.contents.dropFirst())
    case .quote(let text):
      content = text
      quotePrefixes = Self.prefixes(SourceLines(raw).contents[...])
    case .code(let code):
      let lines = SourceLines(raw)
      if let first = lines.contents.first, let open = first.prefixMatch(of: /^[ \t]*(`{3,}|~{3,})/)
      {
        prefix = first + (lines.endings.first.flatMap { $0.isEmpty ? nil : $0 } ?? newline)
        let delimiter = String(open.1)
        let last = lines.contents.last?.trimmingCharacters(in: .whitespaces) ?? ""
        let closed =
          lines.contents.count > 1 && last.count >= delimiter.count
          && last.allSatisfy { $0 == delimiter.first }
        let end = lines.contents.count - (closed ? 1 : 0)
        content = end > 1 ? lines.content(1..<end) : ""
        if closed {
          suffix = (end > 1 ? lines.endings[end - 1] : newline) + (lines.contents.last ?? "")
        }
      } else {
        content = code.hasSuffix("\n") ? String(code.dropLast()) : code
        prefix = "    "
      }
    case .table: table = MarkdownTable(raw)
    default: break
    }
  }

  private static func prefixes(_ lines: ArraySlice<String>) -> [String] {
    lines.map { line in line.prefixMatch(of: /^[ \t]*> ?/).map { String($0.0) } ?? "" }
  }

  public var holdsText: Bool {
    switch kind {
    case .image, .separator: false
    default: true
    }
  }

  public var isSimple: Bool {
    switch kind {
    case .heading, .paragraph, .list: true
    default: false
    }
  }

  public var markdown: String {
    let raw: String
    if let table {
      raw = table.markdown
    } else if !changeBody && !changeTitle {
      raw = original
    } else {
      switch kind {
      case .quote, .callout:
        var start = ""
        if let title = calloutTitle {
          var header = calloutHeader
          if changeTitle, case .callout(let previous) = kind {
            header = String(header.dropLast(previous.title.count))
            if !title.isEmpty && header.last?.isWhitespace != true { header += " " }
            header += title
          }
          if !changeBody {
            let rest = original.dropFirst(calloutHeader.count)
            return rawPlacement + header + rest
          }
          start = header + (content.isEmpty ? "" : newline)
        }
        let body = content.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
          .enumerated().map { i, part in
            (quotePrefixes.indices.contains(i) ? quotePrefixes[i] : "> ") + String(part)
          }.joined(separator: newline)
        raw = start + (calloutTitle != nil && content.isEmpty ? "" : body)
      case .code where prefix == "    ":
        raw = content.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
          .map { "    " + $0 }.joined(separator: newline)
      default: raw = prefix + content + suffix
      }
    }
    return rawPlacement + raw
  }

  public mutating func setContent(_ value: String) {
    guard !content.utf8.elementsEqual(value.utf8) else { return }
    content = value.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).joined(
      separator: newline)
    if case .code = kind { protectFence() }
    changeBody = true
  }

  // A pasted closing fence belongs inside the code, so lengthen only the enclosing fence.
  private mutating func protectFence() {
    guard let marker = prefix.prefixMatch(of: /^[ \t]*(`{3,}|~{3,})/),
      let token = marker.1.first
    else { return }
    let largest = content.split(whereSeparator: \.isNewline).reduce(0) { longest, row in
      let line = row.trimmingCharacters(in: .whitespaces)
      return line.allSatisfy { $0 == token } ? max(longest, line.count) : longest
    }
    guard largest >= marker.1.count else { return }
    let enlarged = String(repeating: token, count: largest + 1)
    prefix.replaceSubrange(marker.1.startIndex..<marker.1.endIndex, with: enlarged)
    if !suffix.isEmpty { suffix = newline + enlarged }
  }

  public mutating func setCodeLanguage(_ name: String) {
    guard case .code = kind, name.isEmpty || name.wholeMatch(of: /[A-Za-z0-9_+#.-]+/) != nil,
      let marker = prefix.prefixMatch(of: /^[ \t]*(?:`{3,}|~{3,})[ \t]*/)
    else { return }
    let begin = marker.0.endIndex
    let end = prefix[begin...].firstIndex(where: \.isWhitespace) ?? prefix.endIndex
    prefix.replaceSubrange(begin..<end, with: name)
    language = name.isEmpty ? nil : name
    changeBody = true
  }

  var indentation: String { String(prefix.prefix(while: { $0 == " " || $0 == "\t" })) }

  /// A nested list has to start at 1 to be read as a list, so a moved item takes a new number.
  mutating func renumber(_ number: Int) {
    guard case .list(let marker, let checked, let line, let depth, let text) = kind,
      let range = prefix.range(of: #"\d+"#, options: .regularExpression)
    else { return }
    prefix.replaceSubrange(range, with: String(number))
    kind = .list(
      marker: marker.replacing(/\d+/, with: String(number)), checked: checked, line: line,
      depth: depth, text: text)
  }

  mutating func indent(replacing old: String, with new: String, depth: Int) {
    guard case .list(let marker, let checked, let line, _, let text) = kind, prefix.hasPrefix(old)
    else { return }
    prefix = new + prefix.dropFirst(old.count)
    kind = .list(marker: marker, checked: checked, line: line, depth: depth, text: text)
    changeBody = true
  }

  public mutating func addTableRow() { table?.appendRow() }
  public mutating func addTableColumn() { table?.appendColumn() }

  public mutating func setTitle(_ value: String) {
    guard calloutTitle != nil, calloutTitle != value else { return }
    calloutTitle = value.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
      .joined(separator: " ")
    changeTitle = true
  }

  public mutating func place(_ value: MediaAlignment?) {
    guard placement != value else { return }
    switch kind {
    case .image, .table:
      placement = value
      rawPlacement = value.map { $0.comment + newline } ?? ""
    default: return
    }
  }

  /// The width written after the last `|`, as Obsidian does.
  public var imageWidth: Int? {
    guard case .image(let target) = kind else { return nil }
    return target.split(separator: "|").dropFirst().last?.split(separator: "x").first.flatMap {
      Int($0)
    }
  }

  public mutating func setImageWidth(_ width: Int?) {
    guard case .image(let target) = kind, width != imageWidth else { return }
    // Inside a table or a link label the separator would be escaped, but an image block has neither.
    func resized(_ text: Substring, keepsFirst: Bool) -> String {
      var parts = text.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
      if parts.count > (keepsFirst ? 1 : 0),
        parts.last?.wholeMatch(of: /\d+(?:x\d+)?/) != nil
      {
        parts.removeLast()
      }
      if let width { parts.append(String(width)) }
      return parts.joined(separator: "|")
    }
    if let match = original.firstMatch(of: /!\[\[(.+?)\]\]/) {
      original.replaceSubrange(
        match.1.startIndex..<match.1.endIndex, with: resized(match.1, keepsFirst: true))
    } else if let match = original.firstMatch(of: /!\[([^\]]*)\]\(/) {
      original.replaceSubrange(
        match.1.startIndex..<match.1.endIndex,
        with: match.1.isEmpty ? width.map(String.init) ?? "" : resized(match.1, keepsFirst: false))
    } else {
      return
    }
    kind = .image(resized(target[...], keepsFirst: true))
  }

  public mutating func alignColumn(_ index: Int, _ alignment: MediaAlignment?) {
    table?.setAlignment(alignment, column: index)
  }

  public mutating func editCell(_ text: String, row: Int, column: Int) {
    table?.setCell(text, row: row, column: column)
  }

  public mutating func toggleTask() {
    guard case .list(let marker, let state?, let line, let depth, let label) = kind,
      let check = prefix.range(of: #"\[[ xX]\]"#, options: .regularExpression)
    else { return }
    prefix.replaceSubrange(check, with: state ? "[ ]" : "[x]")
    kind = .list(marker: marker, checked: !state, line: line, depth: depth, text: label)
    changeBody = true
  }

  /// Turns a paragraph that starts with a list, heading or quote marker into that block.
  public mutating func applyTypedMarker() -> Bool {
    let marker: Substring
    let style: BlockStyle
    switch kind {
    case .paragraph:
      if let match = content.prefixMatch(of: /(?:[-+*]|(\d{1,9})[.)])[ ]/) {
        marker = match.0
        style = match.1 == nil ? .bullet : .numbered
      } else if let match = content.prefixMatch(of: /(#{1,6})[ ]/) {
        marker = match.0
        style = .heading(match.1.count)
      } else if let match = content.prefixMatch(of: />[ ]/) {
        marker = match.0
        style = .quote
      } else {
        return false
      }
    case .list(_, nil, _, _, _):
      guard let match = content.prefixMatch(of: /\[[ xX]?\][ ]/) else { return false }
      let typed = String(match.0)
      content.removeFirst(typed.count)
      let done = typed.lowercased().contains("x")
      prefix += done ? "[x] " : "[ ] "
      if case .list(let symbol, _, let line, let depth, let text) = kind {
        kind = .list(marker: symbol, checked: done, line: line, depth: depth, text: text)
      }
      changeBody = true
      return true
    case .heading:
      // A heading keeps its text and takes the level that was typed in front of it.
      guard let match = content.prefixMatch(of: /(#{1,6})[ ]/) else { return false }
      marker = match.0
      style = .heading(match.1.count)
    default: return false
    }
    let typed = String(marker)
    content.removeFirst(typed.count)
    changeStyle(style)
    if style == .numbered || style == .bullet,
      case .list(_, _, let line, let depth, let text) = kind
    {
      prefix = typed
      kind = .list(
        marker: style == .bullet ? "•" : typed.trimmingCharacters(in: .whitespaces), checked: nil,
        line: line, depth: depth, text: text)
    }
    return true
  }

  public mutating func changeStyle(_ style: BlockStyle) {
    guard isSimple else { return }
    let originalIndent = String(prefix.prefix(while: { $0 == " " || $0 == "\t" }))
    suffix = ""
    switch style {
    case .heading(let level):
      kind = .heading(level, content)
      prefix = String(repeating: "#", count: min(6, max(1, level))) + " "
    case .body:
      kind = .paragraph(content)
      prefix = ""
    case .task, .bullet, .numbered:
      let checked: Bool? = style == .task ? false : nil
      let marker = style == .numbered ? "1." : "•"
      kind = .list(
        marker: marker, checked: checked, line: 0, depth: originalIndent.count / 4, text: content)
      prefix = originalIndent + (style == .numbered ? "1. " : (style == .task ? "- [ ] " : "- "))
    case .quote:
      kind = .quote(content)
      prefix = ""
    case .code:
      kind = .code(content)
      prefix = "```" + newline
      suffix = newline + "```"
      protectFence()
    case .indent, .outdent:
      if style == .indent {
        prefix = "    " + prefix
      } else {
        prefix = String(prefix.dropFirst(min(4, originalIndent.count)))
      }
      if case .list(let marker, let checked, let line, let depth, let text) = kind {
        kind = .list(
          marker: marker, checked: checked, line: line,
          depth: max(0, depth + (style == .indent ? 1 : -1)), text: text)
      }
    }
    changeBody = true
  }
}

public enum BlockStyle: Equatable, Sendable {
  case heading(Int)
  case body, bullet, numbered, task, quote, code, indent, outdent
}

public struct VisualDocument: Sendable {
  public private(set) var blocks: [VisualBlock]
  public let newline: String
  public private(set) var tail: String
  private var nextID: Int

  public init(_ source: String) {
    let lines = SourceLines(source)
    let records = ReadingDocument(source).records
    let separator = lines.newline
    var built = [VisualBlock]()
    var consumed = 0
    var ending = ""
    for record in records {
      let lower = record.lines.lowerBound
      let upper = record.lines.upperBound
      let start = lower - (record.placement == nil ? 0 : 1)
      guard start >= consumed, upper <= lines.contents.count else { continue }
      let gap =
        ending + lines.content(consumed..<start)
        + (start > consumed ? lines.endings[start - 1] : "")
      let marker = start == lower ? "" : lines.contents[start] + lines.endings[start]
      built.append(
        VisualBlock(
          id: built.count, record: record, raw: lines.content(lower..<upper),
          leading: gap, newline: separator, marker: marker))
      consumed = upper
      ending = lines.endings[upper - 1]
    }
    var remainder = ending + lines.content(consumed..<lines.contents.count)
    if consumed < lines.contents.count { remainder += lines.endings.last ?? "" }
    if built.isEmpty {
      built.append(
        VisualBlock(
          id: 0, record: ReadingRecord(.paragraph(""), lines: 0..<1), raw: "",
          leading: remainder, newline: separator, marker: ""))
      remainder = ""
    }
    blocks = built
    tail = remainder
    newline = separator
    nextID = built.count
  }

  public var markdown: String {
    var result = ""
    for block in blocks {
      result += block.leading
      result += block.markdown
    }
    return result + tail
  }

  public mutating func update(_ id: Int, _ edit: (inout VisualBlock) -> Void) {
    guard let index = blocks.firstIndex(where: { $0.id == id }) else { return }
    edit(&blocks[index])
  }

  @discardableResult
  public mutating func insert(_ raw: String, after id: Int?, compact: Bool = false) -> Int {
    let insertion =
      id.flatMap { match in blocks.firstIndex { $0.id == match }.map { $0 + 1 } } ?? blocks.count
    let gap = compact ? newline : newline + newline
    let record = ReadingDocument(raw).records.first ?? ReadingRecord(.paragraph(raw), lines: 0..<1)
    let next = nextID
    nextID += 1
    blocks.insert(
      VisualBlock(id: next, record: record, raw: raw, leading: gap, newline: newline, marker: ""),
      at: insertion)
    return next
  }

  // Returns the inserted block. The empty paragraph stays below blocks that cannot hold a caret.
  public mutating func insert(_ raw: String, atEmptyParagraph id: Int) -> Int? {
    guard let index = blocks.firstIndex(where: { $0.id == id }),
      case .paragraph = blocks[index].kind, blocks[index].content.isEmpty
    else { return nil }
    let leading = blocks[index].leading
    let inserted = insert(raw, after: id)
    let block = blocks.remove(at: index + 1)
    if block.holdsText {
      blocks[index] = block
    } else {
      blocks[index].leading = block.leading
      blocks.insert(block, at: index)
    }
    blocks[index].leading = leading
    return inserted
  }

  public mutating func pasteBlock(_ text: String, into id: Int) -> Bool {
    guard let index = blocks.firstIndex(where: { $0.id == id }),
      case .paragraph = blocks[index].kind, blocks[index].content.isEmpty,
      text.hasPrefix("```") || text.hasPrefix("~~~") || text.hasPrefix(">")
    else { return false }
    return replaceWithBlock(text, at: index)
  }

  /// A quote whose first line is a callout header becomes that callout once the line is finished.
  public mutating func formCallout(_ id: Int) -> Bool {
    guard let index = blocks.firstIndex(where: { $0.id == id }),
      case .quote = blocks[index].kind, blocks[index].content.hasPrefix("[!"),
      blocks[index].content.contains(where: \.isNewline)
    else { return false }
    return replaceWithBlock(blocks[index].markdown, at: index)
  }

  private mutating func replaceWithBlock(_ text: String, at index: Int) -> Bool {
    let normalized = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
      .joined(separator: newline)
    let fragment = VisualDocument(normalized)
    guard fragment.blocks.count == 1, var block = fragment.blocks.first, block.leading.isEmpty,
      fragment.tail.allSatisfy(\.isNewline)
    else { return false }
    switch block.kind {
    case .code where !block.suffix.isEmpty, .callout: break
    default: return false
    }
    block.id = blocks[index].id
    block.leading = blocks[index].leading
    blocks[index] = block
    if index + 1 == blocks.count && tail.isEmpty { tail = fragment.tail }
    return true
  }

  /// Moves a list item and the items below it one level in or out. An item can only go under the
  /// item before it, because deeper indentation would turn it into a code block.
  public mutating func indentList(_ id: Int, deeper: Bool) -> Bool {
    guard let index = blocks.firstIndex(where: { $0.id == id }),
      case .list(_, _, _, let depth, _) = blocks[index].kind
    else { return false }
    let level = deeper ? depth : depth - 1
    var parent: VisualBlock?
    for block in blocks[..<index].reversed() {
      guard case .list(_, _, _, let other, _) = block.kind, other >= level else { break }
      if other == level {
        parent = block
        break
      }
    }
    guard level >= 0, let parent else { return false }
    let old = blocks[index].indentation
    var new = parent.indentation
    if deeper {
      let usesTabs = blocks.contains { $0.isSimple && $0.indentation.contains("\t") }
      let marker = parent.prefix.dropFirst(new.count).prefix(while: { !$0.isWhitespace }).count + 1
      new += usesTabs ? "\t" : String(repeating: " ", count: max(4, marker))
    }
    blocks[index].indent(replacing: old, with: new, depth: depth + (deeper ? 1 : -1))
    var number = 1
    for block in blocks[..<index].reversed() {
      guard case .list(let marker, _, _, let other, _) = block.kind,
        other >= depth + (deeper ? 1 : -1)
      else { break }
      if other == depth + (deeper ? 1 : -1) {
        number = (Int(marker.prefix(while: \.isNumber)) ?? 0) + 1
        break
      }
    }
    blocks[index].renumber(number)
    for child in blocks.indices[(index + 1)...] {
      guard case .list(_, _, _, let other, _) = blocks[child].kind, other > depth else { break }
      blocks[child].indent(replacing: old, with: new, depth: other + (deeper ? 1 : -1))
    }
    return true
  }

  /// Applies block Markdown that ends with Return: a rule, a table header or an embedded file.
  /// Returns the block that takes the caret.
  public mutating func applyTypedLine(_ id: Int, _ line: String) -> Int? {
    guard let index = blocks.firstIndex(where: { $0.id == id }),
      case .paragraph = blocks[index].kind
    else { return nil }
    let text = line.trimmingCharacters(in: .whitespaces)
    var raw = text
    if text.wholeMatch(of: /\|(?:[^|\n]*\|)+/) != nil,
      text.contains(where: { $0 != "|" && !$0.isWhitespace })
    {
      let columns = MarkdownTable(text + "\n" + Self.rule(like: text))?.columnCount ?? 0
      guard columns > 0 else { return nil }
      raw =
        text + newline + Self.rule(like: text) + newline + "|"
        + String(repeating: "  |", count: columns)
    } else if text.wholeMatch(of: /-{3,}|\*{3,}|_{3,}|!\[\[[^\]\n]+\]\]|!\[[^\]\n]*\]\([^)\n]+\)/)
      == nil
    {
      return nil
    }
    let leading = blocks[index].leading
    blocks[index].setContent("")
    guard let inserted = insert(raw, atEmptyParagraph: id) else { return nil }
    if let first = blocks.firstIndex(where: { $0.id == inserted }) {
      blocks[first].leading = leading
      if blocks[first].table != nil { return inserted }
      if blocks.indices.contains(first + 1), blocks[first + 1].isSimple {
        return blocks[first + 1].id
      }
    }
    return insert("", after: inserted)
  }

  private static func rule(like header: String) -> String {
    "|" + String(repeating: " --- |", count: header.filter { $0 == "|" }.count - 1)
  }

  @discardableResult
  public mutating func split(_ id: Int, left: String, right: String) -> Int {
    guard let index = blocks.firstIndex(where: { $0.id == id }), blocks[index].isSimple else {
      return id
    }
    let before = blocks[index]
    if right.isEmpty, case .paragraph = before.kind {
      if left.hasPrefix(">"), let end = left.firstIndex(of: "]"), !left.contains(where: \.isNewline)
      {
        let token = String(left[...end]).replacingOccurrences(of: "\\[", with: "[")
          .replacingOccurrences(of: "\\]", with: "]").replacingOccurrences(of: "\\|", with: "|")
        let header = token + String(left[left.index(after: end)...])
        if replaceWithBlock(header + newline + "> ", at: index) { return id }
      }
      let shortcut = left.replacingOccurrences(of: "\\`", with: "`").replacingOccurrences(
        of: "\\~", with: "~")
      if let match = shortcut.wholeMatch(of: /(`{3,}|~{3,})[ \t]*([a-zA-Z0-9_+#.\-]*)[ \t]*/) {
        let fence = String(match.1)
        let raw = shortcut + newline + newline + fence
        let record = ReadingRecord(
          .code(""), lines: 0..<3, language: match.2.isEmpty ? nil : String(match.2))
        blocks[index] = VisualBlock(
          id: id, record: record, raw: raw, leading: before.leading, newline: newline, marker: "")
        return id
      }
    }
    if case .list(_, _, _, let depth, _) = before.kind, left.isEmpty, right.isEmpty {
      if depth > 0, indentList(id, deeper: false) { return id }
      blocks[index].changeStyle(.body)
      blocks[index].setContent("")
      if index > 0 { blocks[index].leading = newline + newline }
      return id
    }
    blocks[index].setContent(left)
    var after = VisualBlock(
      id: nextID, record: ReadingRecord(.paragraph(right), lines: 0..<1),
      raw: right, leading: newline + newline, newline: newline, marker: "")
    if case .list(let marker, let checked, _, let depth, _) = before.kind {
      var leader = before.prefix
      if checked != nil {
        leader = leader.replacingOccurrences(
          of: #"\[[xX]\]"#, with: "[ ]", options: .regularExpression)
      }
      var nextMarker = marker
      if let number = Int(marker.dropLast()), number < Int.max {
        nextMarker = "\(number+1)."
        leader = leader.replacingOccurrences(
          of: #"\d+[.)]"#, with: nextMarker, options: .regularExpression)
      }
      let list = ReadingBlock.list(
        marker: nextMarker, checked: checked == nil ? nil : false,
        line: 0, depth: depth, text: right)
      after = VisualBlock(
        id: nextID, record: ReadingRecord(list, lines: 0..<1),
        raw: leader + right, leading: newline, newline: newline, marker: "")
    }
    blocks.insert(after, at: index + 1)
    nextID += 1
    return after.id
  }

  public mutating func joinPrevious(_ id: Int) -> Int? {
    guard let i = blocks.firstIndex(where: { $0.id == id }), blocks[i].isSimple else { return nil }
    if case .heading = blocks[i].kind {
      blocks[i].changeStyle(.body)
      return id
    }
    if case .list = blocks[i].kind {
      blocks[i].changeStyle(.body)
      if i > 0 { blocks[i].leading = newline + newline }
      return id
    }
    guard i > 0, blocks[i - 1].isSimple else { return nil }
    let value = blocks[i - 1].content + blocks[i].content
    blocks[i - 1].setContent(value)
    blocks.remove(at: i)
    return blocks[i - 1].id
  }
}
