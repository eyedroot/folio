import Foundation
import Synchronization

/// The language of the interface. English is written in the source, and every other language has a
/// file in `Languages`. Only the chosen one is in memory.
public enum Language {
  public static let codes = [
    "en", "ko", "ja", "zh-Hans", "zh-Hant", "es", "fr", "de", "it", "pt-BR", "pt-PT", "nl", "sv",
    "da", "nb", "fi", "pl", "cs", "hu", "ro", "uk", "ru", "el", "tr", "vi", "th", "id", "ms", "hi",
  ]

  private struct Table {
    let code: String
    let strings: [String: String]
    init(_ code: String) {
      self.code = code
      strings = Language.strings(code)
    }
  }
  private static let table = Mutex(Table(system))

  public static var current: String { table.withLock { $0.code } }

  /// Dates and numbers in the chosen language, with the region of this Mac.
  public static var locale: Locale {
    var parts = Locale.Components(identifier: current)
    if parts.languageComponents.region == nil { parts.region = Locale.current.region }
    return Locale(components: parts)
  }

  /// Follows the Mac when `code` is nil or not supported.
  public static func use(_ code: String?) {
    let code = code.flatMap { codes.contains($0) ? $0 : nil } ?? system
    table.withLock { if $0.code != code { $0 = Table(code) } }
  }

  /// The name of a language in that language.
  public static func name(_ code: String) -> String {
    let locale = Locale(identifier: code)
    let name = locale.localizedString(forIdentifier: code) ?? code
    return name.prefix(1).uppercased(with: locale) + name.dropFirst()
  }

  static func match(_ preferred: [String]) -> String {
    Bundle.preferredLocalizations(from: codes, forPreferences: preferred + ["en"]).first ?? "en"
  }

  private static var system: String {
    if let code = ProcessInfo.processInfo.environment["FOLIO_LANGUAGE"], codes.contains(code) {
      return code
    }
    return match(Locale.preferredLanguages)
  }

  static func strings(_ code: String) -> [String: String] {
    guard code != "en", let folder,
      let data = try? Data(contentsOf: folder.appending(path: code + ".strings")),
      let list = try? PropertyListSerialization.propertyList(from: data, format: nil)
    else { return [:] }
    return list as? [String: String] ?? [:]
  }

  private final class Token {}
  /// The generated `Bundle.module` stops the process when the bundle is missing, and it does not
  /// look in the app that contains the file picker.
  private static let folder: URL? = {
    let main = Bundle.main.bundleURL
    let places = [
      Bundle.main.resourceURL, main, main.appending(path: "../Resources"),
      main.appending(path: "../../Resources"),
      Bundle(for: Token.self).bundleURL.deletingLastPathComponent(),
    ]
    return places.lazy.compactMap { place in
      place.flatMap { Bundle(url: $0.appending(path: "Folio_FolioStrings.bundle")) }?
        .resourceURL?.appending(path: "Languages")
    }.first
  }()

  fileprivate static func translate(_ text: InterfaceText) -> String {
    let pattern = table.withLock { $0.strings[text.key] } ?? text.key
    guard !text.values.isEmpty else { return pattern }
    var result = ""
    var rest = pattern[...]
    while let match = rest.firstMatch(of: /\{([0-9])\}/) {
      result += rest[..<match.range.lowerBound]
      let index = (Int(match.1) ?? 0) - 1
      result += text.values.indices.contains(index) ? text.values[index] : String(match.0)
      rest = rest[match.range.upperBound...]
    }
    return result + rest
  }
}

/// English text whose values become `{1}`, `{2}` in the key, so a translation can reorder them.
public struct InterfaceText: ExpressibleByStringInterpolation, Sendable {
  let key: String
  let values: [String]

  public init(stringLiteral value: String) {
    key = value
    values = []
  }
  public init(stringInterpolation text: Interpolation) {
    key = text.key
    values = text.values
  }
  public struct Interpolation: StringInterpolationProtocol {
    var key = ""
    var values = [String]()
    public init(literalCapacity: Int, interpolationCount: Int) {}
    public mutating func appendLiteral(_ literal: String) { key += literal }
    public mutating func appendInterpolation(_ value: some CustomStringConvertible) {
      values.append(value.description)
      key += "{\(values.count)}"
    }
  }
}

/// The text in the chosen language, or in English when there is no translation.
// swift-format-ignore: AlwaysUseLowerCamelCase
public func L(_ text: InterfaceText) -> String { Language.translate(text) }
