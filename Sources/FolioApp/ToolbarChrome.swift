import FolioStrings
import SwiftUI

enum ToolbarMetrics {
  static let height: CGFloat = 52
  static let button: CGFloat = 36
  static let spacing: CGFloat = 8
  static let windowControls: CGFloat = 78
  /// The bars at the bottom of all columns, so that their lines and text are level.
  static let footer: CGFloat = 41
}

extension EnvironmentValues {
  @Entry var toolbarGlyphWidth: CGFloat = ToolbarMetrics.button
}

struct ToolbarGlass<Content: View>: View {
  @ViewBuilder var content: () -> Content

  var body: some View {
    if #available(macOS 26, *) {
      GlassEffectContainer(spacing: 2) { content().foregroundStyle(Color(nsColor: .labelColor)) }
    } else {
      content()
    }
  }
}

/// The empty part of the toolbars. The content covers the window's own title bar, so a drag and a
/// double-click have to be passed to the window.
struct WindowHandle: NSViewRepresentable {
  func makeNSView(context: Context) -> NSView { Handle() }
  func updateNSView(_ view: NSView, context: Context) {}

  private final class Handle: NSView {
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
      if event.clickCount == 1 { window?.performDrag(with: event) }
    }

    override func mouseUp(with event: NSEvent) {
      guard event.clickCount == 2, let window, !window.styleMask.contains(.fullScreen) else {
        return
      }
      // The choice in System Settings > Desktop & Dock. It is missing until the user changes it.
      switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
      case "None": break
      case "Minimize": window.miniaturize(nil)
      default: window.zoom(nil)
      }
    }
  }
}

extension View {
  @ViewBuilder func toolbarGlass(interactive: Bool = true) -> some View {
    if #available(macOS 26, *) {
      glassEffect(.regular.interactive(interactive), in: Capsule())
    } else {
      background(.regularMaterial, in: Capsule())
        .overlay(
          Capsule().strokeBorder(.primary.opacity(0.11), lineWidth: 0.5).allowsHitTesting(false))
    }
  }

  /// Accepts clicks around a small control without moving anything in the layout.
  func hitTarget(_ margin: CGFloat) -> some View {
    padding(margin).contentShape(Rectangle()).padding(-margin)
  }

  @ViewBuilder func glassProminentButton() -> some View {
    if #available(macOS 26, *) {
      buttonStyle(.glassProminent).controlSize(.large)
    } else {
      buttonStyle(.borderedProminent).controlSize(.large)
    }
  }

  func toolbarCapsule() -> some View {
    padding(.horizontal, 4).frame(height: ToolbarMetrics.button).toolbarGlass(interactive: false)
  }
}

/// A choice between a few views, drawn like the toolbar's other glass controls.
struct GlassChoice: View {
  let label: String
  let options: [String]
  let tint: Color
  @Binding var selection: Int

  var body: some View {
    HStack(spacing: 2) {
      ForEach(options.indices, id: \.self) { index in
        let selected = selection == index
        Button {
          selection = index
        } label: {
          Text(options[index]).font(.system(size: 12, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? tint : Color.primary)
            .padding(.horizontal, 12).frame(height: 28)
            .background(tint.opacity(selected ? 0.17 : 0), in: Capsule())
            .frame(height: ToolbarMetrics.button).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
      }
    }.fixedSize().toolbarCapsule()
      .accessibilityElement(children: .contain).accessibilityLabel(label)
  }
}

struct ToolbarGlyph: View {
  let symbol: String
  @Environment(\.toolbarGlyphWidth) private var width
  @State private var hovering = false
  var body: some View {
    Image(systemName: symbol)
      .font(.system(size: width < 32 ? 15 : 17, weight: .regular))
      .offset(y: symbol == "square.and.pencil" ? -0.5 : 0)
      .frame(width: width, height: ToolbarMetrics.button)
      .contentShape(Rectangle())
      .background {
        // Stays clear of the edge of the glass, like the system's own toolbar buttons.
        Capsule().fill(.primary.opacity(hovering ? 0.075 : 0))
          .padding(.horizontal, 2).padding(.vertical, 4)
      }
      .onHover { hovering = $0 }
  }
}

struct ToolButton: View {
  let symbol: String
  let help: String
  let action: () -> Void
  init(_ symbol: String, _ help: String, action: @escaping () -> Void) {
    self.symbol = symbol
    self.help = help
    self.action = action
  }
  var body: some View {
    Button(action: action) { ToolbarGlyph(symbol: symbol) }
      .buttonStyle(.plain)
      .shortcutTip(help)
      .accessibilityLabel(help)
  }
}

struct NewFileMenu: View {
  let model: Workspace

  var body: some View {
    Menu {
      Button {
        model.perform(.newNote)
      } label: {
        Label(L("New Note (.md)"), systemImage: "square.and.pencil")
      }
      Button {
        model.perform(.newWorkbook)
      } label: {
        Label(L("New Spreadsheet (.xlsx)…"), systemImage: "tablecells")
      }
    } label: {
      HStack(spacing: 0) {
        ToolbarGlyph(symbol: "square.and.pencil")
        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
          .padding(.trailing, 10)
      }
      .contentShape(Capsule())
    }
    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
    .shortcutTip(L("New File"))
    .accessibilityLabel(L("New File"))
    .toolbarGlass()
  }
}

struct NoteSearchButton: View {
  let model: Workspace
  var body: some View {
    Button {
      model.perform(.quick)
    } label: {
      HStack(spacing: 7) {
        Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .medium))
        Text(L("Search")).font(.system(size: 13))
        Spacer(minLength: 0)
      }
      .foregroundStyle(Color(nsColor: .secondaryLabelColor))
      .padding(.horizontal, 11)
      .frame(height: ToolbarMetrics.button).contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .shortcutTip(model.preferences.help(.quick)).accessibilityLabel(model.preferences.help(.quick))
    .toolbarGlass()
  }
}
