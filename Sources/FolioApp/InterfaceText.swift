import FolioEditor
import SwiftUI

extension EnvironmentValues {
  @Entry var interfaceFont = InterfaceFont()
  /// For readers of code and data that do not hold the preferences.
  @Entry var noteTypography = NoteTypography()
}

/// The text styles of macOS at their standard sizes.
enum InterfaceStyle {
  case title, title2, headline, callout, subheadline, caption

  var size: CGFloat {
    switch self {
    case .title: 22
    case .title2: 17
    case .headline: 13
    case .callout: 12
    case .subheadline: 11
    case .caption: 10
    }
  }
}

private struct InterfaceText: ViewModifier {
  let size: CGFloat
  let weight: Font.Weight
  let design: Font.Design
  @Environment(\.interfaceFont) private var interface

  func body(content: Content) -> some View {
    content.font(interface.font(size, weight: weight, design: design))
  }
}

extension InterfaceFont {
  /// A design other than the default, such as monospaced for commands, keeps the system font.
  func font(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font
  {
    if let family, design == .default {
      return .custom(family, fixedSize: scaled(size)).weight(weight)
    }
    return .system(size: scaled(size), weight: weight, design: design)
  }
}

extension View {
  /// `size` is the size at the standard setting of 13 points.
  func interfaceFont(
    _ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default
  ) -> some View {
    modifier(InterfaceText(size: size, weight: weight, design: design))
  }

  func interfaceFont(
    _ style: InterfaceStyle, weight: Font.Weight? = nil, design: Font.Design = .default
  ) -> some View {
    interfaceFont(
      style.size, weight: weight ?? (style == .headline ? .bold : .regular), design: design)
  }

  /// Also covers text without a font of its own. Views in a new hosting view need this again.
  func interfaceFont(from interface: InterfaceFont) -> some View {
    environment(\.interfaceFont, interface)
      .environment(\.font, interface.isStandard ? nil : interface.font(InterfaceFont.standardSize))
  }
}
