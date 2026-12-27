import FolioCore
import Foundation

enum FileTypeSearch {
  static let supportedExtensions = Set(VaultFileKind.allCases.map(\.primaryExtension))

  struct Filter: Equatable, Sendable {
    let prefix: String
    let term: String
  }

  struct TypeCount: Equatable, Sendable {
    let name: String
    let count: Int
  }

  enum Results: Sendable {
    case types([TypeCount])
    case notes([NoteSummary])
  }

  static func parse(_ query: String) -> Filter? {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard text.hasPrefix(".") else { return nil }
    let parts = text.dropFirst().split(maxSplits: 1, whereSeparator: \.isWhitespace)
    let prefix = parts.first.map { String($0).lowercased() } ?? ""
    return Filter(
      prefix: VaultFileKind(fileExtension: prefix)?.primaryExtension ?? prefix,
      term: parts.count > 1 ? String(parts[1]) : "")
  }

  @concurrent static func find(_ filter: Filter, in notes: [NoteSummary]) async throws -> Results {
    var counts = [String: Int]()
    var matching = [NoteSummary]()
    for (index, note) in notes.enumerated() {
      if index.isMultiple(of: 128) { try Task.checkCancellation() }
      guard let ext = note.path.vaultFileKind?.primaryExtension else { continue }
      counts[ext, default: 0] += 1
      if ext == filter.prefix { matching.append(note) }
    }
    if supportedExtensions.contains(filter.prefix) {
      return .notes(try NoteIndex.rank(matching, matching: filter.term, limit: 100))
    }
    return .types(
      supportedExtensions.filter { $0.hasPrefix(filter.prefix) }.sorted().map {
        TypeCount(name: $0, count: counts[$0, default: 0])
      })
  }
}
