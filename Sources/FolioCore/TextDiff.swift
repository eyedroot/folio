import Foundation

public struct TextDiff: Sendable {
  public enum Kind: Sendable { case same, removed, added }
  public struct Step: Sendable, Equatable {
    public let kind: Kind
    public let old: Int?
    public let new: Int?
  }
  public struct Line: Sendable, Equatable {
    public let kind: Kind
    public let text: String
    public let old: Int?
    public let new: Int?
    /// Character offsets that differ from the line it replaced or was replaced by.
    public var changed: Range<Int>?
  }

  public let lines: [Line]
  public var added: Int { lines.count { $0.kind == .added } }
  public var removed: Int { lines.count { $0.kind == .removed } }

  // The matching algorithm keeps a table that grows with the square of the number of edits.
  static let editLimit = 2000

  public init(old: String, new: String) {
    self.init(oldLines: Self.split(old), newLines: Self.split(new))
  }

  public init(oldLines: [String], newLines: [String]) {
    var lines = Self.steps(oldLines, newLines).map { step in
      Line(
        kind: step.kind, text: step.new.map { newLines[$0] } ?? oldLines[step.old!],
        old: step.old, new: step.new)
    }
    var index = 0
    while index < lines.count {
      let removed = lines[index...].prefix { $0.kind == .removed }
      let added = lines[(index + removed.count)...].prefix { $0.kind == .added }
      if removed.count == added.count {
        for (before, after) in zip(removed.indices, added.indices) {
          let ranges = Self.changedRanges(lines[before].text, lines[after].text)
          lines[before].changed = ranges?.old
          lines[after].changed = ranges?.new
        }
      }
      index += max(1, removed.count + added.count)
    }
    self.lines = lines
  }

  /// Within each run of changes, removals come before additions.
  public static func steps<Element: Hashable>(_ old: [Element], _ new: [Element]) -> [Step] {
    var start = 0
    while start < min(old.count, new.count), old[start] == new[start] { start += 1 }
    var tail = 0
    while tail < min(old.count, new.count) - start,
      old[old.count - 1 - tail] == new[new.count - 1 - tail]
    { tail += 1 }
    let oldEnd = old.count - tail
    let newEnd = new.count - tail
    var removed = Set(start..<oldEnd)
    var added = Set(start..<newEnd)
    if removed.count + added.count <= editLimit {
      let difference = new[start..<newEnd].difference(from: old[start..<oldEnd])
      removed = Set(difference.removals.map { offset($0) + start })
      added = Set(difference.insertions.map { offset($0) + start })
    }
    var result = [Step]()
    var before = 0
    var after = 0
    while before < old.count || after < new.count {
      if removed.contains(before) {
        result.append(Step(kind: .removed, old: before, new: nil))
        before += 1
      } else if added.contains(after) {
        result.append(Step(kind: .added, old: nil, new: after))
        after += 1
      } else {
        result.append(Step(kind: .same, old: before, new: after))
        before += 1
        after += 1
      }
    }
    return result
  }

  private static func offset<Element>(_ change: CollectionDifference<Element>.Change) -> Int {
    switch change {
    case .insert(let offset, _, _), .remove(let offset, _, _): offset
    }
  }

  private static func split(_ text: String) -> [String] {
    var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
      .map(String.init)
    if lines.last == "" { lines.removeLast() }
    return lines
  }

  private static func changedRanges(_ old: String, _ new: String) -> (
    old: Range<Int>, new: Range<Int>
  )? {
    let before = Array(old)
    let after = Array(new)
    let shared = min(before.count, after.count)
    var start = 0
    while start < shared, before[start] == after[start] { start += 1 }
    var tail = 0
    while tail < shared - start,
      before[before.count - 1 - tail] == after[after.count - 1 - tail]
    { tail += 1 }
    // Marking a whole line says nothing more than its color already does.
    guard start + tail > 0 else { return nil }
    return (start..<(before.count - tail), start..<(after.count - tail))
  }
}

/// Runs of unchanged items away from any change, which a viewer can fold.
public enum DiffRow: Sendable, Equatable {
  case item(Int)
  case fold(Range<Int>)

  public static func rows(_ kinds: [TextDiff.Kind], context: Int) -> [DiffRow] {
    var visible = [Bool](repeating: false, count: kinds.count)
    for (index, kind) in kinds.enumerated() where kind != .same {
      for near in max(0, index - context)...min(kinds.count - 1, index + context) {
        visible[near] = true
      }
    }
    var rows = [DiffRow]()
    var index = 0
    while index < kinds.count {
      let hidden = visible[index...].prefix { !$0 }.count
      if hidden > 1 {
        rows.append(.fold(index..<(index + hidden)))
        index += hidden
      } else {
        rows.append(.item(index))
        index += 1
      }
    }
    return rows
  }
}
