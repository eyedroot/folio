import AppKit

@MainActor public enum SyntaxHighlighter {
  private struct Language {
    let keywords: Set<String>
    let lineComments: [String]
    let blockComments: Bool
    let hashComments: Bool
    let tripleStrings: Bool
    let markup: Bool
  }

  private static func language(_ name: String?) -> Language? {
    let key =
      (name ?? "").lowercased().split(whereSeparator: { $0.isWhitespace }).first.map(String.init)
      ?? ""
    let common =
      "if else for while return break continue switch case default import export class struct enum protocol extension func let var const new true false nil null self super try catch throw async await public private static in do guard type interface"
    let extra: String
    var line = ["//"]
    var blocks = true
    var hash = false
    var triple = false
    var markup = false
    switch key {
    case "":
      extra =
        "fn def function print select from where package use mut pub match elif except lambda yield None True False"
      hash = true
      triple = true
    case "mermaid":
      extra =
        "flowchart graph lr rl td tb bt subgraph end direction style classdef linkstyle sequencediagram participant actor as autonumber opt par alt and rect note activate deactivate loop over statediagram state classdiagram erdiagram pie title gantt section gitgraph mindmap timeline journey quadrantchart xychart"
      line = ["%%"]
      blocks = false
    case "swift":
      extra =
        "actor associatedtype some any where as is defer init deinit throws rethrows weak unowned mutating nonmutating override final internal fileprivate open operator subscript"
    case "rust", "rs":
      extra =
        "fn mut impl trait pub use mod crate match ref move unsafe loop dyn box const type where as extern macro_rules"
    case "python", "py":
      extra =
        "def lambda elif except finally raise with as from pass yield global nonlocal None True False and or not is del assert async await"
      line = []
      blocks = false
      hash = true
      triple = true
    case "javascript", "js", "jsx", "typescript", "ts", "tsx":
      extra =
        "function undefined typeof instanceof delete void this of extends implements keyof namespace declare readonly satisfies"
    case "bash", "sh", "shell", "zsh":
      extra = "then fi elif esac done function local export source echo exit elif in select until"
      line = []
      blocks = false
      hash = true
    case "json", "jsonc": extra = "true false null"
    case "yaml", "yml":
      extra = "true false null yes no on off"
      line = []
      blocks = false
      hash = true
    case "sql":
      extra =
        "select from where join left right inner outer on as group by order having limit offset insert into values update set delete create alter drop table index primary key foreign references distinct union all and or not null is like case when then else end asc desc"
      line = ["--"]
    case "php":
      extra =
        "function echo foreach as namespace use extends implements trait abstract final public protected private static $this array unset isset require include"
    case "html", "xml":
      extra = "html head body div span script style class id href src"
      line = []
      blocks = false
      markup = true
    case "css", "scss":
      extra = "important media supports keyframes from to"
      line = []
    case "go", "golang":
      extra =
        "package func defer go chan map range select type interface struct make len cap append nil"
    case "c", "cpp", "c++", "java", "kotlin", "kt", "csharp", "cs":
      extra =
        "void int char bool double float long short unsigned signed namespace using include package public protected private static final abstract interface extends implements class this nullptr null auto constexpr override"
    default: return nil
    }
    return Language(
      keywords: Set((common + " " + extra).split(separator: " ").map { $0.lowercased() }),
      lineComments: line, blockComments: blocks, hashComments: hash, tripleStrings: triple,
      markup: markup)
  }

  private static func color(_ light: NSColor, _ dark: NSColor) -> NSColor {
    NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
    }
  }
  private static let keyword = color(
    NSColor(calibratedRed: 0.48, green: 0.20, blue: 0.68, alpha: 1),
    NSColor(calibratedRed: 0.82, green: 0.60, blue: 0.95, alpha: 1))
  private static let string = color(
    NSColor(calibratedRed: 0.62, green: 0.20, blue: 0.15, alpha: 1),
    NSColor(calibratedRed: 0.95, green: 0.64, blue: 0.55, alpha: 1))
  private static let comment = color(
    NSColor(calibratedRed: 0.30, green: 0.43, blue: 0.31, alpha: 1),
    NSColor(calibratedRed: 0.55, green: 0.70, blue: 0.56, alpha: 1))
  private static let number = color(
    NSColor(calibratedRed: 0.15, green: 0.30, blue: 0.70, alpha: 1),
    NSColor(calibratedRed: 0.55, green: 0.70, blue: 0.98, alpha: 1))

  public static func attributedString(_ code: String, language: String?, font: NSFont? = nil)
    -> NSAttributedString
  {
    let result = NSMutableAttributedString(
      string: code,
      attributes: [
        .font: font ?? NSFont.monospacedSystemFont(ofSize: 14, weight: .regular),
        .foregroundColor: NSColor.labelColor,
      ])
    apply(to: result, range: NSRange(location: 0, length: result.length), language: language)
    return result
  }

  public static func apply(
    to text: NSMutableAttributedString, range: NSRange, language name: String?
  ) {
    guard let language = language(name), range.location != NSNotFound, range.location >= 0,
      range.length >= 0, NSMaxRange(range) <= text.length
    else { return }
    let source = text.string as NSString
    let end = NSMaxRange(range)
    var i = range.location
    func starts(_ value: String, at index: Int) -> Bool {
      let length = (value as NSString).length
      return index + length <= end
        && source.substring(with: NSRange(location: index, length: length)) == value
    }
    func paint(_ start: Int, _ color: NSColor) {
      text.addAttribute(
        .foregroundColor, value: color, range: NSRange(location: start, length: i - start))
    }
    func word(_ c: unichar) -> Bool {
      (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 48 && c <= 57) || c == 95
    }
    while i < end {
      let start = i
      let c = source.character(at: i)
      if let marker = language.lineComments.first(where: { starts($0, at: i) })
        ?? (language.hashComments && c == 35 ? "#" : nil)
      {
        i += (marker as NSString).length
        while i < end && source.character(at: i) != 10 && source.character(at: i) != 13 { i += 1 }
        paint(start, comment)
      } else if language.markup && starts("<!--", at: i) {
        i += 4
        while i < end && !starts("-->", at: i) { i += 1 }
        if i < end { i += 3 }
        paint(start, comment)
      } else if language.markup && c == 60 {
        i += 1
        if i < end && source.character(at: i) == 47 { i += 1 }
        while i < end && (word(source.character(at: i)) || source.character(at: i) == 45) { i += 1 }
        paint(start, keyword)
      } else if language.blockComments && starts("/*", at: i) {
        i += 2
        while i < end && !starts("*/", at: i) { i += 1 }
        if i < end { i += 2 }
        paint(start, comment)
      } else if c == 34 || c == 39 || c == 96 {
        let quote = source.substring(with: NSRange(location: i, length: 1))
        let delimiter =
          language.tripleStrings && starts(quote + quote + quote, at: i)
          ? quote + quote + quote : quote
        let length = (delimiter as NSString).length
        i += length
        while i < end {
          if source.character(at: i) == 92 {
            i = min(i + 2, end)
            continue
          }
          if starts(delimiter, at: i) {
            i += length
            break
          }
          if length == 1 && c != 96
            && (source.character(at: i) == 10 || source.character(at: i) == 13)
          {
            break
          }
          i += 1
        }
        paint(start, string)
      } else if word(c) {
        i += 1
        while i < end && word(source.character(at: i)) { i += 1 }
        let token = source.substring(with: NSRange(location: start, length: i - start)).lowercased()
        if c >= 48 && c <= 57 {
          paint(start, number)
        } else if language.keywords.contains(token) {
          paint(start, keyword)
        }
      } else {
        i += 1
      }
    }
  }
}
