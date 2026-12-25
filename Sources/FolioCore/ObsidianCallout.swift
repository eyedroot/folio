import FolioStrings
import Foundation

public struct ObsidianCallout: Sendable, Equatable {
  public enum Kind: String, Sendable, CaseIterable {
    case note, notice, abstract, info, todo, tip, success, question, warning, failure, danger, bug,
      example,
      quote

    public var title: String {
      switch self {
      case .note: L("Note")
      case .notice: L("Notice")
      case .abstract: L("Summary")
      case .info: L("Info")
      case .todo: L("To Do")
      case .tip: L("Tip")
      case .success: L("Success")
      case .question: L("Question")
      case .warning: L("Warning")
      case .failure: L("Failure")
      case .danger: L("Danger")
      case .bug: L("Bug")
      case .example: L("Example")
      case .quote: L("Quote")
      }
    }

    init(_ name: String) {
      switch name.lowercased() {
      case "summary", "tldr": self = .abstract
      case "hint", "important": self = .tip
      case "check", "done": self = .success
      case "help", "faq": self = .question
      case "caution", "attention": self = .warning
      case "fail", "missing": self = .failure
      case "error": self = .danger
      case "cite": self = .quote
      default: self = Self(rawValue: name.lowercased()) ?? .note
      }
    }
  }

  public let type: String
  public let kind: Kind
  public let title: String
  public let metadata: String?
  public let expanded: Bool?
  public let body: String
  public let token: String

  public var displayTitle: String {
    guard title.isEmpty else { return title }
    return kind == .note && type != "note" ? type.capitalized : kind.title
  }

  private static func header(_ line: String) -> (String, String?, Bool?, String)? {
    guard
      let match = line.prefixMatch(
        of: /^[ \t]*\[!([A-Za-z0-9_-]+)(?:\|([^\]\r\n]+))?\]([+-]?)[ \t]*/)
    else { return nil }
    let open: Bool? = match.3 == "+" ? true : (match.3 == "-" ? false : nil)
    return (match.1.lowercased(), match.2.map(String.init), open, String(match.0))
  }

  public init?(quote: String) {
    let parts = quote.split(
      maxSplits: 1, omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    guard let first = parts.first,
      let (type, metadata, expanded, token) = Self.header(String(first))
    else { return nil }
    self.type = type
    self.kind = Kind(type)
    self.metadata = metadata
    self.expanded = expanded
    self.token = token
    self.title = String(first.dropFirst(token.count))
    self.body = parts.count > 1 ? String(parts[1]) : ""
  }

  static func removingHeaderToken(from text: String) -> String {
    guard text.hasPrefix("[!"), let (_, _, _, token) = header(text) else { return text }
    return String(text.dropFirst(token.count))
  }
}
