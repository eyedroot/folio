import FolioCore
import Foundation

enum EmbeddedNoteLoader {
  struct Content: Sendable {
    let path: String
    let title: String
    let records: [ReadingRecord]
    let truncated: Bool
  }

  enum Outcome: Sendable {
    case content(Content)
    case missing
    case ambiguous
    case recursive(String)
    case missingHeading(String)
    case tooLarge(String)
  }

  static func load(
    target: String, source: String, vault: Vault, notes: [NoteSummary], ancestors: Set<String>
  ) throws -> Outcome {
    let (_, fragment) = NoteResolver.split(target)
    let matches = NoteResolver(notes).resolve(target, from: source)
    guard !matches.isEmpty else { return .missing }
    guard matches.count == 1, let path = matches.first else { return .ambiguous }
    guard !ancestors.contains(path) else { return .recursive(path) }
    let file = try vault.validateAttachmentPath(path)
    let values = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
    guard values.isRegularFile == true else { throw VaultError.invalidPath }
    guard (values.fileSize ?? 0) <= 256 * 1024 else { return .tooLarge(path) }
    let document = try vault.read(path)
    guard document.size <= 256 * 1024 else { return .tooLarge(path) }
    let parsed = ReadingDocument(document.text)
    let selected: ArraySlice<ReadingRecord>
    if let fragment, !fragment.isEmpty {
      guard
        let start = parsed.records.firstIndex(where: { record in
          guard case .heading(_, let text) = record.block else { return false }
          return text.trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedCaseInsensitiveCompare(
              fragment.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
        }), case .heading(let level, _) = parsed.records[start].block
      else {
        return .missingHeading(path)
      }
      let rest = parsed.records[(start + 1)...]
      let end =
        rest.firstIndex(where: { record in
          guard case .heading(let next, _) = record.block else { return false }
          return next <= level
        }) ?? parsed.records.endIndex
      selected = parsed.records[start..<end]
    } else {
      selected = parsed.records[...]
    }
    let title = notes.first(where: { $0.path == path })?.title ?? path.noteStem
    return .content(
      Content(
        path: path, title: title, records: Array(selected.prefix(100)),
        truncated: selected.count > 100))
  }

  static func title(_ target: String, fallback: String) -> String {
    let parts = target.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
    guard parts.count == 2 else { return fallback }
    let alias = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
    return alias.isEmpty ? fallback : (alias.removingPercentEncoding ?? alias)
  }

  static func link(_ target: String, from source: String, notes: [NoteSummary]) -> String {
    if target.hasPrefix(NoteOutline.tagScheme) { return target }
    if let scheme = URL(string: target)?.scheme?.lowercased(),
      ["https", "http", "mailto"].contains(scheme)
    {
      return target
    }
    let (name, fragment) = NoteResolver.split(target)
    let ext = (name as NSString).pathExtension.lowercased()
    let options =
      ext.isEmpty || ext == "md" ? NoteResolver(notes).resolve(target, from: source) : []
    if options.count > 1 { return target }
    let path = options.count == 1 ? options[0] : NoteResolver.relativePath(name, from: source)
    guard let path else { return target }
    let encoded = path.replacingOccurrences(of: "%", with: "%25")
      .replacingOccurrences(of: "#", with: "%23")
      .replacingOccurrences(of: "|", with: "%7C")
    return "/" + encoded + (fragment.map { "#" + $0 } ?? "")
  }
}

actor EmbeddedNoteReader {
  static let shared = EmbeddedNoteReader()

  func load(
    target: String, source: String, vault: Vault, notes: [NoteSummary], ancestors: Set<String>
  ) throws -> EmbeddedNoteLoader.Outcome {
    try Task.checkCancellation()
    return try EmbeddedNoteLoader.load(
      target: target, source: source, vault: vault, notes: notes, ancestors: ancestors)
  }
}
