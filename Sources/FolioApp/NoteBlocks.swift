import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

/// How wide the text is and how far an image may reach past it.
struct NoteMeasure: Equatable {
  var column: CGFloat
  var pane: CGFloat
}

extension EnvironmentValues {
  /// Nil inside callouts and embedded notes, where nothing leaves its box.
  @Entry var noteMeasure: NoteMeasure?
}

struct NoteEnd: PreferenceKey {
  static let defaultValue: Anchor<CGPoint>? = nil
  static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) {
    if let anchor = nextValue() { value = anchor }
  }
}

struct NoteLocationLine: View {
  let model: Workspace
  let session: NoteSession
  @State private var hoveredPath: String?

  var body: some View {
    let folders = session.folder.split(separator: "/").map(String.init)
    HStack(spacing: 7) {
      if model.isNoteWindow {
        Text(verbatim: session.folder.isEmpty ? model.name : session.folder)
          .truncationMode(.middle)
      } else if folders.isEmpty {
        folderButton(model.name, path: "")
      } else {
        ViewThatFits(in: .horizontal) {
          trail(folders, start: 0).fixedSize()
          if folders.count > 2 {
            trail(folders, start: folders.count - 2).fixedSize()
          }
          trail(folders, start: folders.count - 1)
        }
      }
      Text("·").accessibilityHidden(true)
      if model.split {
        Text(
          session.modified, format: .dateTime.year().month(.twoDigits).day().locale(Language.locale)
        )
        .layoutPriority(1)
      } else {
        Text(
          session.modified,
          format: .dateTime.year().month(.wide).day().hour().minute().locale(Language.locale)
        )
        .layoutPriority(1)
      }
    }
    .lineLimit(1).interfaceFont(14).foregroundStyle(.secondary)
    .frame(maxWidth: .infinity)
  }

  private func trail(_ folders: [String], start: Int) -> some View {
    HStack(spacing: 6) {
      if start > 0 {
        Menu {
          ForEach(0..<start, id: \.self) { index in
            let path = folders.prefix(index + 1).joined(separator: "/")
            Button {
              reveal(path)
            } label: {
              Text(verbatim: folders[index])
            }
          }
        } label: {
          Image(systemName: "ellipsis").frame(width: 18, height: 13)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().hitTarget(4)
        .help(session.folder).accessibilityLabel(L("Folders"))
      }
      ForEach(start..<folders.count, id: \.self) { index in
        if index > 0 {
          Image(systemName: "chevron.right").interfaceFont(9).accessibilityHidden(true)
        }
        folderButton(folders[index], path: folders.prefix(index + 1).joined(separator: "/"))
      }
    }
  }

  private func folderButton(_ title: String, path: String) -> some View {
    Button {
      reveal(path)
    } label: {
      Text(verbatim: title).truncationMode(.middle).hitTarget(4)
        .foregroundStyle(hoveredPath == path ? model.preferences.tint : Color.secondary)
    }
    .buttonStyle(.plain)
    .disabled(session.path == nil || model.switching)
    .onHover { inside in hoveredPath = inside ? path : nil }
    .help(path.isEmpty ? L("All Notes") : path)
    .accessibilityIdentifier("note-folder-link-" + path)
  }

  private func reveal(_ path: String) {
    let id = session.documentID
    Task {
      guard model.session === session, session.documentID == id, session.path != nil,
        !model.editor.isComposing, model.visual?.controller.isComposing != true
      else { return }
      await model.selectScope(path.isEmpty ? .all : .folder(path))
    }
  }
}

/// The scrolling page that reading and visual editing share.
struct NotePage<Content: View>: View {
  /// Both modes end with this much room, so that a note is equally long in either of them.
  static var bottomMargin: CGFloat { 90 }
  let model: Workspace
  let session: NoteSession
  var writeAtEnd: (() -> Void)? = nil
  var clickBlank: (() -> Void)? = nil
  @ViewBuilder let content: Content
  @State private var position = ScrollPosition()

  var body: some View {
    GeometryReader { geometry in
      let inset = NoteTypography.horizontalInset
      let width = min(geometry.size.width, model.preferences.contentWidth.points)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          NoteLocationLine(model: model, session: session)
            .padding(.top, 6.5).padding(.bottom, 11.5).id("note-start")
          content
        }
        .coordinateSpace(name: "readingContent")
        .environment(
          \.noteMeasure,
          NoteMeasure(column: width - inset * 2, pane: geometry.size.width - inset * 2)
        )
        .padding(.horizontal, inset)
        .frame(width: max(0, width))
        .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .top)
        .backgroundPreferenceValue(NoteEnd.self) { end in
          if let end, let writeAtEnd {
            GeometryReader { page in
              let boundary = min(page.size.height, max(0, page[end].y - 10))
              VStack(spacing: 0) {
                if let clickBlank {
                  Button(action: clickBlank) {
                    Color.clear.contentShape(Rectangle())
                  }
                  .buttonStyle(.plain)
                  .frame(height: boundary)
                  .accessibilityHidden(true)
                } else {
                  Color.clear.frame(height: boundary).allowsHitTesting(false)
                }
                Button(action: writeAtEnd) {
                  Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Add a paragraph at the end"))
                .pointerStyle(.horizontalText)
              }
            }
          }
        }
      }
      .scrollPosition($position)
      .overlayPreferenceValue(ResizeGuidePreference.self) { guides in
        if let guides { ResizeGuideOverlay(guides: guides, tint: model.preferences.tint) }
      }
      .onScrollGeometryChange(for: CGFloat.self) {
        $0.contentOffset.y + $0.contentInsets.top
      } action: { _, offset in
        model.pageOffset = offset
      }
      .onAppear {
        guard let offset = model.carriedOffset else { return }
        model.carriedOffset = nil
        position.scrollTo(y: offset)
      }
    }
  }
}

/// Places a heading, paragraph, list item or quote. All four are one view, so a paragraph that
/// becomes a heading while the user types keeps its text view and the caret.
struct TextBlockRow<Content: View>: View {
  let block: ReadingBlock
  let typography: NoteTypography
  let tint: Color
  var toggle: (() -> Void)?
  var fold: HeadingFold? = nil
  @ViewBuilder let content: Content
  @State private var hovered = false

  var body: some View {
    let metrics = metrics
    HStack(alignment: .top, spacing: 8) {
      if case .list(let marker, let checked, _, let depth, _) = block {
        ListMarker(
          marker: marker, checked: checked, depth: depth, typography: typography, tint: tint,
          toggle: toggle)
      }
      content.frame(
        maxWidth: .infinity, minHeight: typography.lineHeight, alignment: .leading)
    }
    .padding(.leading, metrics.leading).padding(.vertical, metrics.inner)
    .overlay(alignment: .leading) {
      if case .quote = block { tint.frame(width: 3) }
    }
    .overlay(alignment: .topLeading) {
      if let fold, case .heading(let level, _) = block {
        FoldButton(
          fold: fold, headingSize: typography.heading(level), isShown: hovered
        )
        .onHover { hovered = $0 }.offset(x: -FoldButton.width)
      }
    }
    .onHover { hovered = $0 && fold != nil }
    .padding(.top, metrics.top).padding(.bottom, metrics.bottom)
  }

  private var metrics: (leading: CGFloat, inner: CGFloat, top: CGFloat, bottom: CGFloat) {
    switch block {
    case .heading(1, _): (0, 0, 8, 20)
    case .heading: (0, 0, 30, 10)
    case .list(_, _, _, let depth, _): (CGFloat(depth) * 24 + 2, 0, 4, 4)
    case .quote: (15, 4, 10, 10)
    default: (0, 0, 8, 8)
    }
  }
}

private struct ListMarker: View {
  let marker: String
  let checked: Bool?
  let depth: Int
  let typography: NoteTypography
  let tint: Color
  let toggle: (() -> Void)?

  var body: some View {
    let font = typography.bodyFont
    let baseline = typography.lineHeight + font.descender.rounded()
    // System Hangul sits slightly lower than Latin capitals.
    let opticalBaseline = typography.family == nil ? font.ascender + 0.5 : baseline
    let markerOffset = opticalBaseline - font.capHeight / 2 - typography.lineHeight / 2
    Group {
      if let checked {
        Button {
          toggle?()
        } label: {
          Image(systemName: checked ? "checkmark.square.fill" : "square")
            .font(.system(size: typography.body)).foregroundStyle(checked ? tint : .secondary)
            .hitTarget(7)
        }.buttonStyle(.plain).offset(y: markerOffset - 0.25).accessibilityLabel(
          checked ? L("Mark as not done") : L("Mark as done")
        ).disabled(toggle == nil)
      } else if marker == "•" {
        Group {
          switch depth % 3 {
          case 0: Circle().fill(tint).frame(width: 6, height: 6)
          case 1: Circle().strokeBorder(tint, lineWidth: 1.4).frame(width: 7, height: 7)
          default: RoundedRectangle(cornerRadius: 1).fill(tint).frame(width: 5, height: 5)
          }
        }.offset(y: markerOffset).accessibilityHidden(true)
      } else {
        Text(marker).font(Font(typography.font(weight: .medium))).monospacedDigit()
          .foregroundStyle(tint).fixedSize()
          .frame(height: typography.lineHeight)
          .alignmentGuide(.top) { dimensions in dimensions[.firstTextBaseline] - baseline }
      }
    }.frame(minWidth: max(18, 18 * typography.body / NoteTypography.standardBody))
      .frame(height: typography.lineHeight)
  }
}

extension ReadingBlock {
  var isQuote: Bool { if case .quote = self { true } else { false } }
  func font(_ typography: NoteTypography) -> NSFont {
    switch self {
    case .heading(let level, _): typography.headingFont(level)
    default: typography.bodyFont
    }
  }
  var isDone: Bool {
    if case .list(_, true, _, _, _) = self { return true }
    return false
  }
  var textColor: NSColor { isDone ? .secondaryLabelColor : NoteTypography.textColor }
}

/// Text that can be selected but not edited, drawn by the same view as visual editing.
struct NoteText: View {
  let markdown: String
  let preferences: Preferences
  var font: NSFont? = nil
  var color = NoteTypography.textColor
  var isStruck = false
  var alignment = NSTextAlignment.left
  let onLink: (String) -> Void

  var body: some View {
    RichTextBlock(
      id: 0, markdown: markdown, controller: nil,
      font: font ?? preferences.typography.bodyFont, typography: preferences.typography,
      accent: preferences.accent,
      highlight: preferences.marker, linkColor: preferences.linkColor, color: color,
      isStruck: isStruck, isEditable: false,
      alignment: alignment, onChange: { _ in }, onLink: onLink)
  }
}

/// Code with line numbers beside it. Long lines either wrap or scroll sideways.
struct CodeText<Field: View>: View {
  let wraps: Bool
  @ViewBuilder let field: (_ minimumWidth: CGFloat) -> Field
  @State private var width: CGFloat = 0

  var body: some View {
    Group {
      if wraps {
        field(0).frame(maxWidth: .infinity, alignment: .leading)
      } else {
        ScrollView(.horizontal) { field(max(1, width)) }
          .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
          .onGeometryChange(for: CGFloat.self) {
            $0.size.width
          } action: {
            width = $0
          }
      }
    }
  }
}

struct PlacementPicker: View {
  let title: String
  let choice: MediaAlignment?
  let select: @MainActor (MediaAlignment?) -> Void
  var body: some View {
    Picker(title, selection: Binding(get: { choice }, set: { select($0) })) {
      Text(L("Default")).tag(MediaAlignment?.none)
      ForEach(MediaAlignment.allCases, id: \.self) { value in
        Label(value.name, systemImage: value.symbol).tag(MediaAlignment?.some(value))
      }
    }
  }
}

/// The button beside a table or on an image. It takes no room in the text.
struct BlockMenu<Items: View>: View {
  let title: String
  @ViewBuilder let items: Items
  var body: some View {
    Menu {
      items
    } label: {
      Image(systemName: "ellipsis").interfaceFont(12, weight: .semibold)
        .frame(width: 24, height: 22).contentShape(Rectangle())
    }
    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    .foregroundStyle(.secondary).help(title).accessibilityLabel(title)
  }
}

/// Drags the free edges of an image. The width is written to the note when the drag ends.
struct ImageResizeHandles: View {
  let placement: MediaAlignment?
  let width: CGFloat
  let measure: NoteMeasure
  let hovered: Bool
  @Binding var draft: CGFloat?
  let peerWidths: () -> [CGFloat]
  let commit: (Int) -> Void
  @State private var start: CGFloat?
  @State private var guides: ResizeGuides?

  var body: some View {
    HStack(spacing: 0) {
      if placement != .left { handle(leading: true) }
      Spacer(minLength: 0)
      if placement != .right { handle(leading: false) }
    }
    .preference(key: ResizeGuidePreference.self, value: guides)
  }

  private func handle(leading: Bool) -> some View {
    MediaResizeHandle { delta in
      guard width > 0 else { return }
      let from = start ?? width
      start = from
      var active =
        guides
        ?? ResizeGuides(
          measure: measure, placement: placement, minimum: 60,
          maximum: min(4000, measure.pane), peers: peerWidths())
      draft = active.width(
        from: from, drag: delta.width, leading: leading,
        bypass: NSEvent.modifierFlags.contains(.option))
      guides = active
    } ended: {
      if let draft { commit(Int(draft.rounded())) }
      start = nil
      draft = nil
      guides = nil
    }
    .frame(width: 22).frame(maxHeight: .infinity)
    .background {
      if hovered || draft != nil {
        Capsule().fill(.white).frame(width: 5, height: 44)
          .overlay(Capsule().strokeBorder(.black.opacity(0.35), lineWidth: 0.7))
          .shadow(color: .black.opacity(0.25), radius: 1.5)
      }
    }
    .pointerStyle(.columnResize)
    .help(L("Drag to resize")).accessibilityLabel(
      leading ? L("Resize image from the left") : L("Resize image from the right"))
  }
}
