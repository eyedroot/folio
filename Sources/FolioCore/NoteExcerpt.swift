import Foundation

/// The lines of a note that contain a search query.
public struct NoteExcerpt: Equatable, Sendable {
  public struct Line: Equatable, Sendable {
    public let number: Int
    public let text: String
    public let matches: [Range<Int>]
  }
  public let lines: [Line]
  /// Matching lines in the whole note, including the ones left out of `lines`.
  public let total: Int

  public init(_ text: String, matching query: String, limit: Int = 3, width: Int = 160) {
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    var lines = [Line]()
    var total = 0
    var number = 0
    if !needle.isEmpty {
      text.enumerateLines { line, stop in
        number += 1
        if number.isMultiple(of: 512), Task.isCancelled { stop = true }
        guard let first = line.range(of: needle, options: .caseInsensitive) else { return }
        total += 1
        guard lines.count < limit else { return }
        let clipped = Self.clip(line, around: first, width: width)
        lines.append(
          Line(number: number, text: clipped, matches: Self.ranges(of: needle, in: clipped)))
      }
    }
    self.lines = lines
    self.total = total
  }

  /// Character offsets of every match, so callers can style text of their own.
  public static func ranges(of query: String, in text: String) -> [Range<Int>] {
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !needle.isEmpty else { return [] }
    var result = [Range<Int>]()
    var start = text.startIndex
    while start < text.endIndex,
      let match = text.range(
        of: needle, options: .caseInsensitive, range: start..<text.endIndex),
      !match.isEmpty
    {
      let lower = text.distance(from: text.startIndex, to: match.lowerBound)
      result.append(lower..<lower + text.distance(from: match.lowerBound, to: match.upperBound))
      start = match.upperBound
    }
    return result
  }

  private static func clip(_ line: String, around match: Range<String.Index>, width: Int) -> String
  {
    let lead =
      line.index(match.lowerBound, offsetBy: -width / 4, limitedBy: line.startIndex)
      ?? line.startIndex
    let end = line.index(lead, offsetBy: width, limitedBy: line.endIndex) ?? line.endIndex
    let body = line[lead..<max(end, match.upperBound)].trimmingCharacters(in: .whitespaces)
    return (lead > line.startIndex ? "…" : "") + body + (end < line.endIndex ? "…" : "")
  }
}
