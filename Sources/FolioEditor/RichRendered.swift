import FolioCore
import Foundation

struct RichRendered {
  struct Span {
    let range: NSRange
    let styles: Set<String>
  }
  private struct Unit {
    let start: Int
    let end: Int
  }
  private var buffer = NSMutableString()
  var text: String { buffer as String }
  private(set) var spans: [Span] = []
  private struct Wrapper {
    let content: NSRange
    let opening: String
    let closing: String
  }
  private var units: [Unit] = []
  private var wrappers: [Wrapper] = []
  private let source: NSString

  init(source: String, plain: Bool) {
    self.source = source as NSString
    if plain {
      append(NSRange(location: 0, length: self.source.length), styles: [])
    } else {
      parse(NSRange(location: 0, length: self.source.length), styles: [])
    }
  }
  func sourceRange(for display: NSRange) -> NSRange {
    if display.length == 0 {
      let position =
        display.location < units.count ? units[display.location].start : (units.last?.end ?? 0)
      return NSRange(location: position, length: 0)
    }
    let start = units[display.location].start
    let end = units[NSMaxRange(display) - 1].end
    return NSRange(location: start, length: end - start)
  }
  /// Where the caret shows up when it is at `position` in the source.
  func displayLocation(ofSource position: Int) -> Int {
    units.firstIndex { $0.start >= position } ?? units.count
  }
  func fragments(for display: NSRange) -> (String, String) {
    let range = sourceRange(for: display)
    func active(_ location: Int) -> [Wrapper] {
      wrappers.filter { location >= $0.content.location && location <= NSMaxRange($0.content) }
    }
    var left = source.substring(to: range.location)
    for wrapper in active(range.location).reversed() {
      if range.location == wrapper.content.location, left.hasSuffix(wrapper.opening) {
        left.removeLast(wrapper.opening.count)
      } else {
        left += wrapper.closing
      }
    }
    var right = source.substring(from: NSMaxRange(range))
    for wrapper in active(NSMaxRange(range)).reversed() {
      if NSMaxRange(range) == NSMaxRange(wrapper.content), right.hasPrefix(wrapper.closing) {
        right.removeFirst(wrapper.closing.count)
      } else {
        right = wrapper.opening + right
      }
    }
    return (left, right)
  }
  func crossesWrapper(_ display: NSRange) -> Bool {
    let range = sourceRange(for: display)
    return wrappers.contains {
      let startInside =
        range.location >= $0.content.location && range.location <= NSMaxRange($0.content)
      let endInside =
        NSMaxRange(range) >= $0.content.location && NSMaxRange(range) <= NSMaxRange($0.content)
      return startInside != endInside || (startInside && endInside && range == $0.content)
    }
  }
  static func escape(_ text: String) -> String {
    var result = ""
    for char in text {
      if "\\*~=`[]|".contains(char) { result.append("\\") }
      result.append(char)
    }
    return result
  }
  private mutating func append(_ range: NSRange, styles: Set<String>) {
    guard range.length > 0 else { return }
    let location = buffer.length
    buffer.append(source.substring(with: range))
    for index in range.location..<NSMaxRange(range) {
      units.append(Unit(start: index, end: index + 1))
    }
    if !styles.isEmpty {
      spans.append(Span(range: NSRange(location: location, length: range.length), styles: styles))
    }
  }
  /// Shows `text` for the whole source range, such as a line break for `<br>`.
  private mutating func replace(_ range: NSRange, with text: String, styles: Set<String>) {
    let location = buffer.length
    buffer.append(text)
    let length = buffer.length - location
    for _ in 0..<length { units.append(Unit(start: range.location, end: NSMaxRange(range))) }
    if !styles.isEmpty {
      spans.append(Span(range: NSRange(location: location, length: length), styles: styles))
    }
  }
  private mutating func wrap(_ content: NSRange, from start: Int, to end: Int, styles: Set<String>)
  {
    wrappers.append(
      Wrapper(
        content: content,
        opening: source.substring(
          with: NSRange(location: start, length: content.location - start)),
        closing: source.substring(
          with: NSRange(location: NSMaxRange(content), length: end - NSMaxRange(content)))))
    if styles.contains("code") || styles.contains("url") {
      append(content, styles: styles)
    } else {
      parse(content, styles: styles)
    }
  }
  private mutating func parse(_ range: NSRange, styles: Set<String>) {
    var index = range.location
    let end = NSMaxRange(range)
    while index < end {
      if let next = parseMarkup(at: index, in: range, styles: styles) {
        index = next
      } else {
        let character = source.rangeOfComposedCharacterSequence(at: index)
        append(character, styles: styles)
        index = NSMaxRange(character)
      }
    }
  }
  private static let entities = [
    "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&nbsp;": "\u{a0}",
  ]
  /// A number sign with a name that is not only digits, as in Obsidian.
  private static let tag = try! NSRegularExpression(
    pattern: #"#((?=[\d/]*[^\d/\s#])[\p{L}\p{N}\p{M}_/\-]+)"#)
  private static func isTagBoundary(_ character: unichar) -> Bool {
    character == 40
      || Unicode.Scalar(character).map(CharacterSet.whitespacesAndNewlines.contains) ?? false
  }
  private static let address = try! NSRegularExpression(
    pattern: #"https?://[^\s<>`|]*[^\s<>`|.,;:!?'")\]*_~=]"#)

  private mutating func parseMarkup(at index: Int, in range: NSRange, styles: Set<String>) -> Int? {
    let end = NSMaxRange(range)
    let rest = NSRange(location: index, length: end - index)
    func starts(_ text: String) -> Bool {
      let length = (text as NSString).length
      return length <= rest.length
        && source.substring(with: NSRange(location: index, length: length)) == text
    }
    switch source.character(at: index) {
    case 35 where styles.isDisjoint(with: ["link", "code"]):  // number sign
      guard index == 0 || Self.isTagBoundary(source.character(at: index - 1)),
        let match = Self.tag.firstMatch(in: source as String, options: .anchored, range: rest)
      else { return nil }
      let name = source.substring(with: match.range(at: 1))
      append(match.range, styles: styles.union(["tag", "target:" + NoteOutline.tagScheme + name]))
      return NSMaxRange(match.range)
    case 92:  // backslash
      guard index + 1 < end else { return nil }
      let next = NSRange(location: index + 1, length: 1)
      if source.character(at: next.location) == 10 {
        replace(NSRange(location: index, length: 2), with: "\n", styles: styles)
      } else if Self.isPunctuation(source.character(at: next.location)) {
        append(next, styles: styles)
        units[units.count - 1] = Unit(start: index, end: index + 2)
      } else {
        return nil
      }
      return index + 2
    case 38:  // ampersand
      guard let (entity, text) = Self.entities.first(where: { starts($0.key) }) else { return nil }
      replace(
        NSRange(location: index, length: entity.utf16.count), with: text, styles: styles)
      return index + entity.utf16.count
    case 60:  // less-than
      for tag in ["<br>", "<br/>", "<br />"] where starts(tag) {
        replace(NSRange(location: index, length: tag.utf16.count), with: "\n", styles: styles)
        return index + tag.utf16.count
      }
      guard starts("<http://") || starts("<https://") else { return nil }
      let close = source.range(of: ">", range: rest)
      guard close.location != NSNotFound else { return nil }
      let content = NSRange(location: index + 1, length: close.location - index - 1)
      let target = source.substring(with: content)
      guard !target.contains(where: \.isWhitespace) else { return nil }
      wrap(
        content, from: index, to: close.location + 1,
        styles: styles.union(["link", "url", "target:" + target]))
      return close.location + 1
    case 104 where !styles.contains("link") && starts("http"):
      guard index == range.location || !Self.isWord(source.character(at: index - 1)),
        let match = Self.address.firstMatch(
          in: source as String, options: .anchored, range: rest)
      else { return nil }
      append(
        match.range,
        styles: styles.union(["link", "target:" + source.substring(with: match.range)]))
      return NSMaxRange(match.range)
    case 33:  // exclamation mark
      if starts("![[") { return wikiLink(from: index, at: index + 1, end: end, styles: styles) }
      return starts("![") ? link(from: index, at: index + 1, end: end, styles: styles) : nil
    case 91:  // opening bracket
      return starts("[[")
        ? wikiLink(from: index, at: index, end: end, styles: styles)
          ?? link(from: index, at: index, end: end, styles: styles)
        : link(from: index, at: index, end: end, styles: styles)
    case 96:  // backquote
      guard index == range.location || source.character(at: index - 1) != 96 else { return nil }
      let length = run(at: index, end: end)
      guard let close = codeEnd(from: index + length, length: length, end: end) else { return nil }
      var content = NSRange(location: index + length, length: close - index - length)
      let text = source.substring(with: content)
      if text.count > 2, text.hasPrefix(" "), text.hasSuffix(" "),
        !text.allSatisfy({ $0 == " " })
      {
        content = NSRange(location: content.location + 1, length: content.length - 2)
      }
      wrap(content, from: index, to: close + length, styles: styles.union(["code"]))
      return close + length
    case 42, 95, 126, 61:  // * _ ~ =
      let length = run(at: index, end: end)
      let options: [(Int, [String])] =
        switch source.character(at: index) {
        case 126: [(2, ["strike"])]
        case 61: [(2, ["highlight"])]
        default: [(3, ["bold", "italic"]), (2, ["bold"]), (1, ["italic"])]
        }
      for (size, names) in options where size == length || length == 3 && size < 3 {
        guard let close = emphasisEnd(from: index + size, size: size, in: range, opening: index)
        else { continue }
        wrap(
          NSRange(location: index + size, length: close - index - size), from: index,
          to: close + size, styles: styles.union(names))
        return close + size
      }
      return nil
    default: return nil
    }
  }

  private mutating func wikiLink(from start: Int, at index: Int, end: Int, styles: Set<String>)
    -> Int?
  {
    guard let close = find("]]", from: index + 2, end: end) else { return nil }
    let inner = NSRange(location: index + 2, length: close - index - 2)
    let pipe = source.range(of: "|", options: [], range: inner)
    let named = pipe.location != NSNotFound
    let label =
      named ? NSRange(location: NSMaxRange(pipe), length: close - NSMaxRange(pipe)) : inner
    guard label.length > 0 else { return nil }
    let target = source.substring(
      with: named
        ? NSRange(location: inner.location, length: pipe.location - inner.location) : inner)
    wrap(label, from: start, to: close + 2, styles: styles.union(["link", "target:" + target]))
    return close + 2
  }

  private mutating func link(from start: Int, at index: Int, end: Int, styles: Set<String>) -> Int?
  {
    guard !styles.contains("link"), let labelEnd = find("](", from: index + 1, end: end),
      labelEnd > index + 1
    else { return nil }
    var close = labelEnd + 2
    var depth = 0
    while close < end {
      switch source.character(at: close) {
      case 92: close += 1
      case 40: depth += 1
      case 41 where depth == 0:
        var target = source.substring(
          with: NSRange(location: labelEnd + 2, length: close - labelEnd - 2)
        ).trimmingCharacters(in: .whitespaces)
        if let title = target.firstMatch(of: /[ \t]+(?:"[^"]*"|'[^']*')$/) {
          target.removeSubrange(title.range)
        }
        if target.hasPrefix("<"), target.hasSuffix(">") {
          target = String(target.dropFirst().dropLast())
        }
        wrap(
          NSRange(location: index + 1, length: labelEnd - index - 1), from: start, to: close + 1,
          styles: styles.union(["link", "target:" + target]))
        return close + 1
      case 41: depth -= 1
      case 10: return nil
      default: break
      }
      close += 1
    }
    return nil
  }

  private static func isPunctuation(_ unit: unichar) -> Bool {
    (33...47).contains(unit) || (58...64).contains(unit) || (91...96).contains(unit)
      || (123...126).contains(unit)
  }
  private static func isSpace(_ unit: unichar) -> Bool {
    Unicode.Scalar(unit).map(CharacterSet.whitespacesAndNewlines.contains) ?? false
  }
  private static func isWord(_ unit: unichar) -> Bool {
    // Half of a surrogate pair belongs to a letter or a symbol, never to a boundary.
    Unicode.Scalar(unit).map(CharacterSet.alphanumerics.contains) ?? true
  }
  private func run(at index: Int, end: Int) -> Int {
    var next = index
    while next < end, source.character(at: next) == source.character(at: index) { next += 1 }
    return next - index
  }
  private func codeEnd(from start: Int, length: Int, end: Int) -> Int? {
    var cursor = start
    while cursor < end {
      guard source.character(at: cursor) == 96 else {
        cursor += 1
        continue
      }
      let count = run(at: cursor, end: end)
      if count == length { return cursor }
      cursor += count
    }
    return nil
  }
  /// Spaces inside the markers mean plain text, and `_` does not work in the middle of a word.
  private func emphasisEnd(from start: Int, size: Int, in range: NSRange, opening: Int) -> Int? {
    let end = NSMaxRange(range)
    let marker = source.character(at: opening)
    guard start < end, !Self.isSpace(source.character(at: start)) else { return nil }
    if marker == 95, opening > range.location, Self.isWord(source.character(at: opening - 1)) {
      return nil
    }
    var cursor = start
    while cursor < end {
      let unit = source.character(at: cursor)
      if unit == 92 {
        cursor += 2
      } else if unit == 96 {
        let length = run(at: cursor, end: end)
        cursor = (codeEnd(from: cursor + length, length: length, end: end) ?? cursor) + length
      } else if unit == marker {
        let length = run(at: cursor, end: end)
        let next = cursor + length
        let fits = size == 1 ? length != 2 : length >= size
        if fits, next - size > start, !Self.isSpace(source.character(at: cursor - 1)),
          marker != 95 || next == end || !Self.isWord(source.character(at: next))
        {
          return next - size
        }
        cursor = next
      } else {
        cursor += 1
      }
    }
    return nil
  }
  private func find(_ needle: String, from start: Int, end: Int) -> Int? {
    guard start <= end else { return nil }
    var cursor = start
    while cursor < end {
      let found = source.range(
        of: needle, options: [], range: NSRange(location: cursor, length: end - cursor))
      guard found.location != NSNotFound else { return nil }
      var slashCount = 0
      var previous = found.location
      while previous > start && source.character(at: previous - 1) == 92 {
        slashCount += 1
        previous -= 1
      }
      if slashCount % 2 == 0 { return found.location }
      cursor = NSMaxRange(found)
    }
    return nil
  }
}
