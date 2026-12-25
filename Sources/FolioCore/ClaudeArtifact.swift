import Darwin
import Foundation

/// Tells pages that Claude made from other web pages, only by metadata in the page.
///
/// Claude describes the pages it publishes in `<meta name="claude:search">`. Folio adds
/// `folio:source` to a page that an agent saves, because older artifacts have no metadata.
public enum ClaudeArtifact {
  private static let headLength = 16 * 1024

  static func isMarked(_ url: URL) -> Bool {
    let file = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
    guard file >= 0 else { return false }
    defer { close(file) }
    var bytes = [UInt8](repeating: 0, count: headLength)
    let count = read(file, &bytes, headLength)
    return count > 0 && isMarked(String(decoding: bytes[..<count], as: UTF8.self))
  }

  static func isMarked(_ html: String) -> Bool {
    html.prefix(headLength).matches(of: /<meta\b[^>]*>/.ignoresCase()).contains {
      $0.output.contains(/\bname\s*=\s*["']?claude:/.ignoresCase())
        || $0.output.contains(/\bname\s*=\s*["']?folio:source\b/.ignoresCase())
          && $0.output.contains(/\bcontent\s*=\s*["']?claude/.ignoresCase())
    }
  }

  /// A complete page that names the agent it came from. The rest of the text stays as it is.
  public static func page(_ html: String, savedBy agent: String?) -> String {
    let isFragment =
      html.prefixMatch(
        of: /\s*(?:<!--.*?-->\s*)*<(?:!doctype|html)\b/
          .ignoresCase().dotMatchesNewlines()) == nil
    var page = isFragment ? "<!DOCTYPE html>\n<meta charset=\"utf-8\">\n" + html : html
    guard let agent, !agent.isEmpty else { return page }
    let name = agent.filter { $0.isLetter || $0.isNumber || " ._-".contains($0) }.prefix(60)
    let start = page.prefix(headLength)
    let place =
      start.firstMatch(of: /<head\b[^>]*>/.ignoresCase())
      ?? start.firstMatch(of: /<html\b[^>]*>/.ignoresCase())
      ?? start.firstMatch(of: /<!doctype\b[^>]*>/.ignoresCase())
    page.insert(
      contentsOf: "\n<meta name=\"folio:source\" content=\"\(name)\">",
      at: place?.range.upperBound ?? page.startIndex)
    return page
  }
}
