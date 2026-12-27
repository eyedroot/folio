import Foundation
import Markdown

public enum NoteTitle {
  public static func replacing(in text: String, with title: String) throws -> String {
    guard !title.isEmpty, title == title.trimmingCharacters(in: .whitespacesAndNewlines),
      title.count <= 240, title.rangeOfCharacter(from: .controlCharacters) == nil,
      !title.contains("`")
    else { throw VaultError.invalidPath }

    let punctuation = Set("#*&<>[\\]_~")
    let escaped = title.map { punctuation.contains($0) ? "\\" + String($0) : String($0) }.joined()
    let lines = NoteLines(text)
    let front = text.hasPrefix("---") ? FrontMatter(lines) : nil
    if text.hasPrefix("---"), lines[1].trimmingCharacters(in: .whitespacesAndNewlines) == "---",
      front == nil
    {
      throw VaultError.invalidPath
    }
    let bodyLine = front?.bodyLine ?? 1
    let bodyStart =
      bodyLine <= lines.count ? lines.ranges[bodyLine - 1].lowerBound : lines.text.endIndex
    let body = String(lines.text[bodyStart...])
    let document = Document(parsing: body, options: [.disableSmartOpts])
    var finder = HeadingFinder()
    finder.visit(document)

    var result = lines.text
    if let heading = finder.heading {
      guard heading.parent is Document, let range = heading.range else {
        throw VaultError.invalidPath
      }
      let first = bodyLine + range.lowerBound.line - 1
      guard first >= bodyLine, first <= lines.count else { throw VaultError.invalidPath }
      let line = lines[first]
      let content = line.trimmingCharacters(in: .newlines)
      guard !content.contains("<!--"), !content.contains("-->") else {
        throw VaultError.invalidPath
      }
      let indent = content.prefix { $0 == " " }
      guard indent.count <= 3 else { throw VaultError.invalidPath }
      let stripped = content.dropFirst(indent.count)
      let replacement: String
      if stripped.hasPrefix("#"), !stripped.hasPrefix("##") {
        replacement = String(indent) + "# " + escaped
      } else {
        guard first < lines.count else { throw VaultError.invalidPath }
        let underline = lines[first + 1].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !underline.isEmpty, underline.allSatisfy({ $0 == "=" })
        else { throw VaultError.invalidPath }
        replacement = String(indent) + escaped
      }
      let lineRange = lines.ranges[first - 1]
      let end = lineRange.upperBound
      let terminator =
        line.last.map { $0 == "\n" || $0 == "\r" || $0 == "\r\n" } == true
        ? String(line.suffix(1)) : ""
      result.replaceSubrange(lineRange.lowerBound..<end, with: replacement + terminator)
    } else {
      let prefix =
        bodyStart == lines.text.endIndex && front != nil
          && lines.text.last?.isNewline != true ? lines.newline : ""
      let suffix = body.isEmpty ? lines.newline : lines.newline + lines.newline
      result.insert(contentsOf: prefix + "# " + escaped + suffix, at: bodyStart)
    }
    guard NoteMetadata(text: result, path: "untitled.md").title == title else {
      throw VaultError.invalidPath
    }
    return result
  }
}

private struct HeadingFinder: MarkupWalker {
  var heading: Heading?
  var depth = 0

  mutating func defaultVisit(_ markup: Markup) {
    guard depth < 64 else { return }
    depth += 1
    descendInto(markup)
    depth -= 1
  }

  mutating func visitHeading(_ node: Heading) {
    if heading == nil, node.level == 1,
      !node.plainText.replacingOccurrences(of: "`", with: "").trimmingCharacters(
        in: .whitespacesAndNewlines
      ).isEmpty
    {
      heading = node
    }
    defaultVisit(node)
  }
}
