import AppKit

public enum NoteTypography {
  public static let body: CGFloat = 16
  public static let code: CGFloat = 14
  public static let titleTracking: CGFloat = 0.2
  /// SwiftUI lays out a line of `body` text this tall, so both editors use it as a fixed height.
  public static let lineHeight: CGFloat = 19
  public static let lineSpacing: CGFloat = 6
  public static let horizontalInset: CGFloat = 32
  public static let columnWidth: CGFloat = 800

  public static func heading(_ level: Int) -> CGFloat {
    switch level {
    case 1: 26
    case 2: 21
    default: 17
    }
  }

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
