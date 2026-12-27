import Foundation

public struct JSONSource: Sendable {
  public enum Kind: Sendable { case key, string, number, boolean, null, punctuation }
  public struct Token: Sendable {
    public let range: NSRange
    public let kind: Kind
  }
  private struct Checkpoint: Sendable {
    var token: Token?
    var longToken: Token?
  }
  private static let stride = 4096
  private static let formatLimit = 4_194_304
  public let text: String
  public let lineStarts: [Int]
  public let isValid: Bool?
  private let checkpoints: [Checkpoint]

  public init(_ text: String) {
    self.text = text
    let source = text as NSString
    var lines = [0]
    for i in 0..<source.length {
      let c = source.character(at: i)
      if c == 10 || (c == 13 && (i + 1 == source.length || source.character(at: i + 1) != 10)) {
        lines.append(i + 1)
      }
    }
    lineStarts = lines
    var checkpoints = Array(
      repeating: Checkpoint(token: nil, longToken: nil), count: source.length / Self.stride + 1)
    var cursor = 0
    while let token = Self.nextToken(source, cursor: &cursor, end: source.length) {
      let start = token.range.location
      let end = NSMaxRange(token.range)
      if token.range.length > Self.stride {
        checkpoints[start / Self.stride].longToken = token
      }
      var boundary = (start / Self.stride + 1) * Self.stride
      while boundary < end {
        checkpoints[boundary / Self.stride].token = token
        boundary += Self.stride
      }
    }
    self.checkpoints = checkpoints
    if source.length <= Self.formatLimit {
      var parser = Parser(source: source)
      let valid = parser.validate()
      isValid = parser.exceededDepth ? nil : valid
    } else {
      isValid = nil
    }
  }

  public func tokens(in range: NSRange) -> [Token] {
    tokens(in: range, limit: Int.max)
  }

  private func tokens(in range: NSRange, limit: Int) -> [Token] {
    let source = text as NSString
    guard range.location != NSNotFound, range.location >= 0, range.length > 0,
      range.location < source.length
    else { return [] }
    let end = range.location + min(range.length, source.length - range.location)
    let block = range.location / Self.stride
    var cursor = block * Self.stride
    var result: [Token] = []
    if let token = checkpoints[block].token {
      if NSMaxRange(token.range) > range.location { result.append(token) }
      cursor = NSMaxRange(token.range)
    }
    while cursor < end,
      let token = Self.nextToken(
        source, cursor: &cursor, end: end, longToken: checkpoints[block].longToken)
    {
      if token.range.location >= end { break }
      if NSMaxRange(token.range) > range.location { result.append(token) }
      if result.count > limit { break }
    }
    return result
  }

  private static func isSpace(_ c: unichar) -> Bool { c == 32 || c == 9 || c == 10 || c == 13 }
  private static func nextToken(
    _ source: NSString, cursor: inout Int, end: Int, longToken: Token? = nil
  ) -> Token? {
    let scanEnd = end
    let end = source.length
    while cursor < scanEnd {
      if let longToken, cursor == longToken.range.location {
        cursor = NSMaxRange(longToken.range)
        return longToken
      }
      let start = cursor
      let c = source.character(at: cursor)
      cursor += 1
      if c == 34 {
        var escaped = false
        while cursor < end {
          let next = source.character(at: cursor)
          cursor += 1
          if escaped {
            escaped = false
          } else if next == 92 {
            escaped = true
          } else if next == 34 {
            break
          }
        }
        var next = cursor
        while next < end && isSpace(source.character(at: next)) { next += 1 }
        return Token(
          range: NSRange(location: start, length: cursor - start),
          kind: next < end && source.character(at: next) == 58 ? .key : .string)
      }
      if c == 45 || (48...57).contains(c) {
        while cursor < end {
          let next = source.character(at: cursor)
          if !(48...57).contains(next) && next != 46 && next != 101 && next != 69 && next != 43
            && next != 45
          {
            break
          }
          cursor += 1
        }
        return Token(range: NSRange(location: start, length: cursor - start), kind: .number)
      }
      if (65...90).contains(c) || (97...122).contains(c) {
        while cursor < end {
          let next = source.character(at: cursor)
          if !(65...90).contains(next) && !(97...122).contains(next) { break }
          cursor += 1
        }
        let range = NSRange(location: start, length: cursor - start)
        let word = source.substring(with: range)
        if word == "true" || word == "false" || word == "null" {
          return Token(range: range, kind: word == "null" ? .null : .boolean)
        }
      } else if [UInt16(123), 125, 91, 93, 58, 44].contains(c) {
        return Token(range: NSRange(location: start, length: 1), kind: .punctuation)
      }
    }
    return nil
  }

  public func formatted() -> JSONSource? {
    guard isValid == true else { return nil }
    let source = text as NSString
    let tokens = tokens(in: NSRange(location: 0, length: source.length), limit: 200_000)
    guard tokens.count <= 200_000 else { return nil }
    var output = ""
    var outputBytes = 0
    var depth = 0
    func append(_ piece: String) {
      output.append(piece)
      outputBytes += piece.utf8.count
    }
    for (index, token) in tokens.enumerated() {
      let value = source.substring(with: token.range)
      let next = index + 1 < tokens.count ? source.substring(with: tokens[index + 1].range) : ""
      switch token.kind == .punctuation ? value : "" {
      case "{", "[":
        append(value)
        depth += 1
        if next != "}" && next != "]" { append("\n" + String(repeating: "  ", count: depth)) }
      case "}", "]":
        depth -= 1
        let previous = index > 0 ? source.substring(with: tokens[index - 1].range) : ""
        if previous != "{" && previous != "[" {
          append("\n" + String(repeating: "  ", count: depth))
        }
        append(value)
      case ",": append(",\n" + String(repeating: "  ", count: depth))
      case ":": append(": ")
      default: append(value)
      }
      if outputBytes > 16_777_216 { return nil }
    }
    return JSONSource(output)
  }
}

private struct Parser {
  let source: NSString
  var index = 0
  var depth = 0
  var exceededDepth = false
  var current: unichar? { index < source.length ? source.character(at: index) : nil }
  mutating func space() {
    while let c = current, c == 32 || c == 9 || c == 10 || c == 13 { index += 1 }
  }
  mutating func take(_ c: unichar) -> Bool {
    if current == c {
      index += 1
      return true
    }
    return false
  }
  mutating func validate() -> Bool {
    space()
    guard value() else { return false }
    space()
    return index == source.length
  }
  mutating func value() -> Bool {
    space()
    guard let c = current else { return false }
    if c == 34 { return string() }
    if c == 123 || c == 91 { return container(object: c == 123) }
    if c == 45 || (48...57).contains(c) { return number() }
    for word in ["true", "false", "null"] {
      let length = (word as NSString).length
      if index + length <= source.length
        && source.substring(with: NSRange(location: index, length: length)) == word
      {
        index += length
        return true
      }
    }
    return false
  }
  mutating func container(object: Bool) -> Bool {
    guard depth < 128 else {
      exceededDepth = true
      return false
    }
    depth += 1
    defer { depth -= 1 }
    index += 1
    let close: unichar = object ? 125 : 93
    space()
    if take(close) { return true }
    while true {
      if object {
        guard string() else { return false }
        space()
        guard take(58) else { return false }
      }
      guard value() else { return false }
      space()
      if take(close) { return true }
      guard take(44) else { return false }
      space()
    }
  }
  mutating func string() -> Bool {
    guard take(34) else { return false }
    while let c = current {
      index += 1
      if c == 34 { return true }
      if c < 32 { return false }
      if c == 92 {
        guard let escaped = current else { return false }
        index += 1
        if escaped == 117 {
          for _ in 0..<4 {
            guard let digit = current,
              (48...57).contains(digit) || (65...70).contains(digit) || (97...102).contains(digit)
            else { return false }
            index += 1
          }
        } else if ![UInt16(34), 92, 47, 98, 102, 110, 114, 116].contains(escaped) {
          return false
        }
      }
    }
    return false
  }
  mutating func number() -> Bool {
    _ = take(45)
    if !take(48) { guard digits() else { return false } }
    if take(46) { guard digits() else { return false } }
    if current == 101 || current == 69 {
      index += 1
      if current == 43 || current == 45 { index += 1 }
      guard digits() else { return false }
    }
    return true
  }
  mutating func digits() -> Bool {
    let start = index
    while let c = current, (48...57).contains(c) { index += 1 }
    return index > start
  }
}
