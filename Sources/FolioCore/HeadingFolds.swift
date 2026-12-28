import Foundation

/// The parts of a note below its headings, which a reader can fold. The note itself never changes.
public struct HeadingFolds: Equatable, Sendable {
  public private(set) var keys: [Int: String] = [:]
  /// The blocks below each heading, up to the next heading of the same or a higher level.
  public private(set) var bodies: [Int: Range<Int>] = [:]

  public init(_ document: ReadingDocument) {
    self.init(
      document.records.map {
        if case .heading(let level, let title) = $0.block {
          (level, $0.heading ?? title)
        } else {
          nil
        }
      })
  }

  public init(_ document: VisualDocument) {
    // `kind` holds the title that was read. Only `content` follows the typing.
    self.init(
      document.blocks.map { block in
        if case .heading(let level, _) = block.kind { (level, block.content) } else { nil }
      })
  }

  private init(_ headings: [(level: Int, title: String)?]) {
    var open: [(index: Int, level: Int)] = []
    var seen: [String: Int] = [:]
    var isFirst = true
    func close(downTo level: Int, at end: Int) {
      while let last = open.last, last.level >= level {
        open.removeLast()
        if last.index + 1 < end { bodies[last.index] = last.index + 1..<end }
      }
    }
    for (index, heading) in headings.enumerated() {
      guard let (level, title) = heading else { continue }
      close(downTo: level, at: index)
      defer { isFirst = false }
      // Folding the title of the note would hide everything.
      if isFirst, level == 1 { continue }
      let name = "\(level) \(title)"
      seen[name, default: 0] += 1
      keys[index] = "\(seen[name] ?? 1) " + name
      open.append((index, level))
    }
    close(downTo: 0, at: headings.count)
  }

  public func hidden(_ folded: Set<String>) -> IndexSet {
    guard !folded.isEmpty else { return [] }
    var result = IndexSet()
    for (index, body) in bodies where keys[index].map(folded.contains) == true {
      result.insert(integersIn: body)
    }
    return result
  }

  /// The headings to unfold before this block can be seen.
  public func headings(above index: Int) -> Set<String> {
    Set(bodies.compactMap { $0.value.contains(index) ? keys[$0.key] : nil })
  }
}
