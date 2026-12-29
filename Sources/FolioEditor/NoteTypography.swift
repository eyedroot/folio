import AppKit

/// The fonts of a document, as chosen in the settings. A nil family is the system font.
public struct NoteTypography: Equatable {
  public static let standardBody: CGFloat = 16
  public static let standardCode: CGFloat = 14
  public static let titleTracking: CGFloat = 0.2
  public static let horizontalInset: CGFloat = 32
  public static let columnWidth: CGFloat = 800

  public let family: String?
  public let body: CGFloat
  public let codeFamily: String?
  public let code: CGFloat
  public let bodyFont: NSFont
  public let codeFont: NSFont
  /// SwiftUI lays out a line of `body` text this tall, so both editors use it as a fixed height.
  public let lineHeight: CGFloat
  public let lineSpacing: CGFloat

  public init(
    family: String? = nil, body: CGFloat = standardBody, codeFamily: String? = nil,
    code: CGFloat = standardCode
  ) {
    self.family = family
    self.body = body
    self.codeFamily = codeFamily
    self.code = code
    bodyFont = .face(family, size: body)
    codeFont = .codeFace(codeFamily, size: code)
    // Hangul and other letters missing from the chosen font come from a font of the system.
    lineHeight = max(bodyFont.naturalLineHeight, NSFont.systemFont(ofSize: body).naturalLineHeight)
    lineSpacing = (body * 6 / Self.standardBody).rounded()
  }

  public func font(weight: NSFont.Weight) -> NSFont { .face(family, size: body, weight: weight) }

  /// Slightly smaller code, for comparisons and raw text.
  public var codeDetail: NSFont { .codeFace(codeFamily, size: code - 1) }

  public func heading(_ level: Int) -> CGFloat {
    let size: CGFloat =
      switch level {
      case 1: 26
      case 2: 21
      default: 17
      }
    return size * body / Self.standardBody
  }

  public func headingFont(_ level: Int) -> NSFont {
    .face(family, size: heading(level), weight: .bold)
  }

  /// Code between words follows the size of the words, not that of code blocks.
  func inlineCode(size: CGFloat) -> NSFont { .codeFace(codeFamily, size: size) }

  public static let textColor = NSColor(name: nil) { appearance in
    let style = appearance.bestMatch(from: [
      .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua, .darkAqua, .aqua,
    ])
    if style == .aqua {
      return NSColor(srgbRed: 0.27, green: 0.27, blue: 0.27, alpha: 1)
    }
    return NSColor.labelColor
  }
}

/// The font of menus, lists and panels. Sizes in the views are those at the standard size.
public struct InterfaceFont: Equatable {
  public static let standardSize: CGFloat = 13

  public let family: String?
  public let size: CGFloat
  /// How much taller a line gets than with the standard font.
  public let lineScale: CGFloat

  public init(family: String? = nil, size: CGFloat = standardSize) {
    self.family = family
    self.size = size
    let standard = NSFont.systemFont(ofSize: Self.standardSize).naturalLineHeight
    lineScale = max(
      size / Self.standardSize, NSFont.face(family, size: size).naturalLineHeight / standard)
  }

  public var isStandard: Bool { family == nil && size == Self.standardSize }

  public func scaled(_ size: CGFloat) -> CGFloat { size * self.size / Self.standardSize }

  public func font(_ size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
    .face(family, size: scaled(size), weight: weight)
  }

  /// Counts line up below each other. Not every family has digits of one width.
  public func digits(_ size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
    family == nil
      ? .monospacedDigitSystemFont(ofSize: scaled(size), weight: weight)
      : font(size, weight: weight)
  }
}

extension NSMutableAttributedString {
  private static let eastAsian = try! NSRegularExpression(
    pattern: #"[\p{Hangul}\p{Han}\p{Hiragana}\p{Katakana}]+"#)

  /// macOS draws letters missing from a serif font with AppleMyungjo or a similar font without a
  /// bold face. Bold Hangul would look like the text around it.
  func strengthenSubstitutes(in range: NSRange) {
    enumerateAttribute(.font, in: range) { value, part, _ in
      guard let font = value as? NSFont, font.fontDescriptor.symbolicTraits.contains(.bold) else {
        return
      }
      for match in Self.eastAsian.matches(in: string, range: part) {
        let letters = (string as NSString).substring(with: match.range) as CFString
        let used = CTFontCreateForString(font, letters, CFRange(location: 0, length: 1))
        if !CTFontGetSymbolicTraits(used).contains(.boldTrait) {
          addAttribute(.strokeWidth, value: -3, range: match.range)
        }
      }
    }
  }
}

extension NSFont {
  /// The system font stands in for a family that is not installed.
  static func face(_ family: String?, size: CGFloat, weight: Weight = .regular) -> NSFont {
    installed(family, size: size, weight: weight) ?? .systemFont(ofSize: size, weight: weight)
  }

  static func codeFace(_ family: String?, size: CGFloat) -> NSFont {
    installed(family, size: size, weight: .regular)
      ?? .monospacedSystemFont(ofSize: size, weight: .regular)
  }

  private static func installed(_ family: String?, size: CGFloat, weight: Weight) -> NSFont? {
    guard let family else { return nil }
    let traits = [NSFontDescriptor.TraitKey.weight: weight]
    return NSFont(
      descriptor: NSFontDescriptor(fontAttributes: [.family: family, .traits: traits]), size: size)
  }

  public var naturalLineHeight: CGFloat { ceil(ascender - descender + leading) }

  /// Many families have no bold or italic face. Those are drawn heavier or slanted instead, so
  /// that the emphasis is never lost.
  func emphasized(bold: Bool, italic: Bool) -> [NSAttributedString.Key: Any] {
    let manager = NSFontManager.shared
    var font = self
    var attributes: [NSAttributedString.Key: Any] = [:]
    if bold {
      font = manager.convert(font, toHaveTrait: .boldFontMask)
      if !manager.traits(of: font).contains(.boldFontMask) { attributes[.strokeWidth] = -3 }
    }
    if italic {
      font = manager.convert(font, toHaveTrait: .italicFontMask)
      if !manager.traits(of: font).contains(.italicFontMask) { attributes[.obliqueness] = 0.2 }
    }
    attributes[.font] = font
    return attributes
  }
}
