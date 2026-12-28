import FolioStrings
import Foundation
import Markdown

public struct NoteSummary: Identifiable, Equatable, Sendable, Codable {
  public var id: String { path }
  public let path: String
  public let title: String
  public let preview: String
  public let modified: Date
  public let created: Date
  public let fileSize: Int?
  public let attachments: [String]
  public let downloadRequired: Bool
  public let aliases: [String]
  /// Without the number sign, spelled as in the note.
  public let tags: [String]
  /// Only for web pages with the metadata described in `ClaudeArtifact`.
  public let isClaudeArtifact: Bool

  public var folder: String { (path as NSString).deletingLastPathComponent }

  public init(
    path: String, title: String, preview: String, modified: Date,
    created: Date? = nil, downloadRequired: Bool = false, aliases: [String] = [],
    attachments: [String] = [], tags: [String] = [],
    isClaudeArtifact: Bool = false, fileSize: Int? = nil
  ) {
    self.path = path
    self.title = title
    self.preview = preview
    self.modified = modified
    self.created = created ?? modified
    self.fileSize = fileSize
    self.attachments = attachments
    self.downloadRequired = downloadRequired
    self.aliases = aliases
    self.tags = tags
    self.isClaudeArtifact = isClaudeArtifact
  }

  /// Case does not matter, and a tag also covers the tags nested below it, as in Obsidian.
  public func hasTag(_ name: String) -> Bool {
    let name = name.searchForm
    return tags.contains { tag in
      let tag = tag.searchForm
      return tag == name || tag.hasPrefix(name + "/")
    }
  }

  /// Every tag with the number of notes, in the spelling used first, sorted by name.
  public static func tagCounts(_ notes: some Sequence<NoteSummary>) -> [(name: String, count: Int)]
  {
    var found = [String: (name: String, count: Int)]()
    for note in notes {
      for tag in note.tags { found[tag.searchForm, default: (tag, 0)].count += 1 }
    }
    return found.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }
}

public struct NoteLinks: Equatable, Sendable, Codable {
  public let outgoing: [String]
  public let backlinks: [String]
  public let unresolved: [String]
}

extension String {
  var searchForm: String { precomposedStringWithCanonicalMapping.lowercased() }
  public var noteStem: String {
    ((self as NSString).lastPathComponent as NSString).deletingPathExtension
  }
}

public struct NoteMetadata: Sendable {
  public let title: String
  let heading: String?
  public let preview: String
  public let aliases: [String]
  public let links: [String]
  public let attachments: [String]
  public let tags: [String]

  public init(text: String, path: String) {
    let (body, aliases) = Self.frontMatter(text)
    self.aliases = aliases
    var walker = Extractor()
    let markdown = Document(parsing: body, options: [.disableSmartOpts, .disableSourcePosOpts])
    walker.visit(markdown)
    heading = walker.heading
    title = String((walker.heading ?? path.noteStem).prefix(240))
    preview = walker.preview
    links = walker.links
    attachments = walker.attachments
    tags = text.contains("#") || text.hasPrefix("---") ? NoteOutline.tags(text) : []
  }

  private static func frontMatter(_ text: String) -> (String, [String]) {
    guard text.hasPrefix("---") else { return (text, []) }
    var start = text.startIndex
    var aliases = [String]()
    var inAliases = false
    for i in 0..<512 {
      guard start < text.endIndex else { break }
      let end = text[start...].firstIndex(where: \.isNewline) ?? text.endIndex
      let line = text[start..<end].trimmingCharacters(in: .whitespaces)
      start = end == text.endIndex ? end : text.index(after: end)
      if i == 0 {
        guard line == "---" else { break }
      } else if line == "---" || line == "..." {
        return (String(text[start...]), aliases)
      } else if line.hasPrefix("aliases:") || line.hasPrefix("alias:") {
        inAliases = true
        let items = line.drop(while: { $0 != ":" }).dropFirst()
        aliases += items.split(separator: ",").compactMap { cleanAlias(String($0)) }
      } else if inAliases, line.hasPrefix("- "), let value = cleanAlias(String(line.dropFirst(2))) {
        aliases.append(value)
      } else if !line.isEmpty {
        inAliases = false
      }
    }
    return (text, [])
  }

  private static func cleanAlias(_ value: String) -> String? {
    let cleaned = value.trimmingCharacters(in: CharacterSet(charactersIn: " \t[]\"'"))
    return cleaned.isEmpty ? nil : cleaned
  }

  public static func newFileStem(from text: String) -> String {
    fileStem(forTitleOf: text) ?? L("New Note")
  }

  /// Nil when the text has no first-level heading that can name a file.
  static func fileStem(forTitleOf text: String) -> String? {
    guard let title = Self(text: String(text.prefix(4096)), path: "").heading else { return nil }
    let trimmed = title.components(
      separatedBy: CharacterSet(charactersIn: "/\\:#|[]^").union(.controlCharacters)
    )
    .joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    var stem = String(trimmed.prefix(100))
    while stem.utf8.count > 220 { stem.removeLast() }
    return stem.isEmpty ? nil : stem
  }

  private struct Extractor: MarkupWalker {
    var heading: String?
    var preview = ""
    var links = [String]()
    var attachments = [String]()
    var depth = 0

    mutating func defaultVisit(_ markup: Markup) {
      guard depth < 64 else { return }
      depth += 1
      descendInto(markup)
      depth -= 1
    }

    mutating func visitHeading(_ node: Heading) {
      if heading == nil && node.level == 1 {
        let title = node.plainText.replacingOccurrences(of: "`", with: "").trimmingCharacters(
          in: .whitespacesAndNewlines)
        if !title.isEmpty { heading = title }
      }
      defaultVisit(node)
    }

    mutating func visitParagraph(_ node: Paragraph) {
      if preview.count < 160 && depth < 60 {
        let words = node.children.compactMap { child -> String? in
          if let code = child as? InlineCode { return code.code }
          return child is Image ? nil : (child as? PlainTextConvertibleMarkup)?.plainText
        }
        let raw = String(words.joined().prefix(240))
        let first = String(
          (node.parent is BlockQuote ? ObsidianCallout.removingHeaderToken(from: raw) : raw).prefix(
            192))
        let text = first.replacingOccurrences(
          of: #"!\[\[[^\]]*\]\]"#, with: "", options: .regularExpression
        ).replacingOccurrences(
          of: #"\[\[(?:[^\]\|]+\|)?([^\]]+)\]\]"#, with: "$1", options: .regularExpression
        )
        .replacingOccurrences(of: "==", with: "")
        .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if !text.isEmpty {
          preview = String((preview.isEmpty ? text : preview + " " + text).prefix(192))
        }
      }
      defaultVisit(node)
    }

    private static let wiki = try! NSRegularExpression(
      pattern: #"\[\[([^\]\|\n]+)(?:\|[^\]\n]*)?\]\]"#)

    mutating func visitText(_ text: Markdown.Text) {
      guard text.string.contains("[[") else { return }
      let raw = text.string as NSString
      for match in Self.wiki.matches(
        in: text.string, range: NSRange(location: 0, length: raw.length))
      {
        let target = raw.substring(with: match.range(at: 1))
        if match.range.location > 0, raw.character(at: match.range.location - 1) == 33,
          isAttachment(target)
        {
          addAttachment(target)
        } else {
          links.append(target)
        }
      }
    }

    private func isAttachment(_ raw: String) -> Bool {
      let ext = (NoteResolver.split(raw).path as NSString).pathExtension.lowercased()
      return [
        "jpg", "jpeg", "png", "webp", "gif", "heic", "tiff", "avif", "svg", "bmp", "pdf", "mp3",
        "m4a", "wav", "mp4", "mov", "zip", "csv", "docx", "xlsx", "pptx", "txt",
        "html", "htm", "json", "xls",
      ].contains(ext)
    }

    private mutating func addAttachment(_ raw: String) {
      guard !raw.isEmpty, !raw.contains(":"), !raw.hasPrefix("//"), !raw.contains("\n"),
        !attachments.contains(raw)
      else { return }
      attachments.append(raw)
    }

    mutating func visitImage(_ image: Markdown.Image) {
      if let target = image.source { addAttachment(target) }
    }

    mutating func visitLink(_ link: Markdown.Link) {
      if let destination = link.destination, !destination.contains(":"),
        !destination.hasPrefix("//")
      {
        if isAttachment(destination) {
          addAttachment(destination)
        } else {
          links.append(destination)
        }
      }
    }
  }
}

public struct NoteResolver: Sendable {
  private var paths = [String: [String]]()
  private var names = [String: [String]]()

  public init(_ notes: [NoteSummary]) {
    for note in notes where !note.path.isOtherDocumentPath {
      paths[note.path.searchForm, default: []].append(note.path)
      for name in Set(([note.path.noteStem] + note.aliases).map(\.searchForm)) {
        names[name, default: []].append(note.path)
      }
    }
  }

  public static func split(_ raw: String) -> (path: String, fragment: String?) {
    let components = raw.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
    let link = (components.first.map(String.init) ?? "").trimmingCharacters(
      in: .whitespacesAndNewlines)
    let parts = link.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
    let path = String(parts.first ?? "")
    let fragment = parts.count == 2 ? String(parts[1]) : nil
    return (path.removingPercentEncoding ?? path, fragment?.removingPercentEncoding ?? fragment)
  }

  public static func relativePath(_ target: String, from source: String) -> String? {
    relativePath(target, in: (source as NSString).deletingLastPathComponent)
  }

  package static func relativePath(_ target: String, in folder: String) -> String? {
    var parts = folder.split(separator: "/").map(String.init)
    if target.hasPrefix("/") { parts.removeAll() }
    for part in target.split(separator: "/") {
      switch part {
      case ".": continue
      case "..":
        guard !parts.isEmpty else { return nil }
        parts.removeLast()
      default:
        guard !part.hasPrefix("."), !part.contains("\\"), !part.contains(":") else { return nil }
        parts.append(String(part))
      }
    }
    return parts.joined(separator: "/")
  }

  public func resolve(_ target: String, from source: String) -> [String] {
    let (name, fragment) = Self.split(target)
    if name.isEmpty { return fragment == nil ? [] : [source] }
    let key = name.searchForm
    let file = key.hasSuffix(".md") ? key : key + ".md"
    if !key.contains("/") && !key.hasSuffix(".md") {
      let options = names[key] ?? []
      if !options.isEmpty { return options.sorted() }
    }
    guard let relative = Self.relativePath(file, from: source.searchForm) else { return [] }
    if let matches = paths[relative] { return matches.sorted() }
    if let matches = paths[file] { return matches.sorted() }
    if !key.contains("/") { return (names[file.noteStem] ?? []).sorted() }
    return []
  }
}
