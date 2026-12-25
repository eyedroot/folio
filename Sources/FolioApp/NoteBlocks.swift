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

/// The scrolling page that reading and visual editing share.
struct NotePage<Content: View>: View {
  /// Both modes end with this much room, so that a note is equally long in either of them.
  static var bottomMargin: CGFloat { 90 }
  let model: Workspace
  let session: NoteSession
  @ViewBuilder let content: Content
  @State private var position = ScrollPosition()

  var body: some View {
    GeometryReader { geometry in
      let inset = NoteTypography.horizontalInset
      let width = min(geometry.size.width, model.preferences.contentWidth.points)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          Text(
            session.modified,
            format: .dateTime.year().month(.wide).day().hour().minute().locale(
              Language.locale)
          )
          .font(.system(size: 14)).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity).padding(.top, 6.5).padding(.bottom, 11.5).id("note-start")
          content
        }
        .coordinateSpace(name: "readingContent")
        .environment(
          \.noteMeasure,
          NoteMeasure(column: width - inset * 2, pane: geometry.size.width - inset * 2)
        )
        .padding(.horizontal, inset)
        .frame(width: max(0, width))
        .frame(maxWidth: .infinity)
      }
      .scrollPosition($position)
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

/// The file name as the title of a note that has no title of its own. It is not part of the text.
struct FileTitle: View {
  let title: String

  /// Follows the title in the note list, which is the first level 1 heading or the file name.
  init?(path: String?, blocks: some Sequence<ReadingBlock>) {
    guard let path,
      !blocks.contains(where: { if case .heading(1, _) = $0 { true } else { false } })
    else { return nil }
    title = path.noteStem
  }

  var body: some View {
    Text(title).font(.system(size: NoteTypography.heading(1), weight: .bold))
      .foregroundStyle(Color(nsColor: NoteTypography.textColor))
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8).padding(.bottom, 20)
      .accessibilityAddTraits(.isHeader).accessibilityIdentifier("file-title")
  }
}

/// Places a heading, paragraph, list item or quote. All four are one view, so a paragraph that
/// becomes a heading while the user types keeps its text view and the caret.
struct TextBlockRow<Content: View>: View {
  let block: ReadingBlock
  let tint: Color
  var toggle: (() -> Void)?
  @ViewBuilder let content: Content

  var body: some View {
    let metrics = metrics
    HStack(alignment: .top, spacing: 8) {
      if case .list(let marker, let checked, _, let depth, _) = block {
        ListMarker(marker: marker, checked: checked, depth: depth, tint: tint, toggle: toggle)
      }
      content.frame(
        maxWidth: .infinity, minHeight: NoteTypography.lineHeight, alignment: .leading)
    }
    .padding(.leading, metrics.leading).padding(.vertical, metrics.inner)
    .overlay(alignment: .leading) {
      if case .quote = block { tint.frame(width: 3) }
    }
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
  let tint: Color
  let toggle: (() -> Void)?
  /// Letters stand about this far below the middle of a line. Hangul varies with the final
  /// consonant, and capitals lie between. The square of a checkbox is itself a little low.
  private static let drop: CGFloat = 1

  var body: some View {
    Group {
      if let checked {
        Button {
          toggle?()
        } label: {
          Image(systemName: checked ? "checkmark.square.fill" : "square")
            .font(.system(size: NoteTypography.body)).foregroundStyle(checked ? tint : .secondary)
            .hitTarget(7)
        }.buttonStyle(.plain).offset(y: Self.drop / 2).accessibilityLabel(
          checked ? L("Mark as not done") : L("Mark as done")
        ).disabled(toggle == nil)
      } else if marker == "•" {
        Group {
          switch depth % 3 {
          case 0: Circle().fill(tint).frame(width: 6, height: 6)
          case 1: Circle().strokeBorder(tint, lineWidth: 1.4).frame(width: 7, height: 7)
          default: RoundedRectangle(cornerRadius: 1).fill(tint).frame(width: 5, height: 5)
          }
        }.offset(y: Self.drop).accessibilityHidden(true)
      } else {
        Text(marker).font(.system(size: NoteTypography.body, weight: .medium)).monospacedDigit()
          .foregroundStyle(tint).fixedSize().offset(y: Self.drop)
      }
    }.frame(minWidth: 18).frame(height: NoteTypography.lineHeight)
  }
}

extension ReadingBlock {
  var isQuote: Bool { if case .quote = self { true } else { false } }
  var font: NSFont {
    switch self {
    case .heading(let level, _): .systemFont(ofSize: NoteTypography.heading(level), weight: .bold)
    default: .systemFont(ofSize: NoteTypography.body)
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
  var font = NSFont.systemFont(ofSize: NoteTypography.body)
  var color = NoteTypography.textColor
  var isStruck = false
  var alignment = NSTextAlignment.left
  let onLink: (String) -> Void

  var body: some View {
    RichTextBlock(
      id: 0, markdown: markdown, controller: nil, font: font, accent: preferences.accent,
      highlight: preferences.marker, color: color, isStruck: isStruck, isEditable: false,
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
        ScrollView(.horizontal) { field(width) }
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

/// Every row gives all its cells one width and the height of the tallest cell. A stack asks
/// flexible cells for their size at widths it does not use, and could keep a one line height.
struct TableRowLayout: Layout {
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 480, height: 0)).width
    guard width.isFinite, !subviews.isEmpty else { return CGSize(width: 480, height: 37) }
    return CGSize(width: width, height: height(of: subviews, width: width))
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    let width = bounds.width / CGFloat(max(1, subviews.count))
    for (index, view) in subviews.enumerated() {
      view.place(
        at: CGPoint(x: bounds.minX + CGFloat(index) * width, y: bounds.minY),
        proposal: ProposedViewSize(width: width, height: bounds.height))
    }
  }

  private func height(of subviews: Subviews, width: CGFloat) -> CGFloat {
    let column = ProposedViewSize(width: width / CGFloat(subviews.count), height: nil)
    return subviews.map { $0.sizeThatFits(column).height }.max() ?? 0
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
      Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold))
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
  @Binding var draft: CGFloat?
  let commit: (Int) -> Void
  @State private var start: CGFloat?

  static func width(
    from start: CGFloat, drag: CGFloat, leading: Bool, placement: MediaAlignment?,
    measure: NoteMeasure
  ) -> CGFloat {
    let growth = (leading ? -drag : drag) * ((placement ?? .center) == .center ? 2 : 1)
    let width = min(max(60, start + growth), max(60, measure.pane))
    return abs(width - measure.column) < 10 ? measure.column : width
  }

  var body: some View {
    HStack {
      if placement != .left { handle(leading: true) }
      Spacer(minLength: 0)
      if placement != .right { handle(leading: false) }
    }
    .overlay(alignment: .bottom) {
      if let draft {
        Text("\(Int(draft))").font(.system(size: 11, weight: .semibold)).monospacedDigit()
          .padding(.horizontal, 8).padding(.vertical, 3).background(.regularMaterial, in: Capsule())
          .padding(.bottom, 8)
      }
    }
  }

  private func handle(leading: Bool) -> some View {
    Capsule().fill(.white).frame(width: 5, height: 44)
      .overlay(Capsule().strokeBorder(.black.opacity(0.35), lineWidth: 0.7))
      .shadow(color: .black.opacity(0.25), radius: 1.5)
      .frame(width: 22).frame(maxHeight: .infinity).contentShape(Rectangle())
      .pointerStyle(.columnResize)
      .highPriorityGesture(
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
          .onChanged { value in
            let from = start ?? width
            start = from
            draft = Self.width(
              from: from, drag: value.translation.width, leading: leading, placement: placement,
              measure: measure)
          }
          .onEnded { _ in
            if let draft { commit(Int(draft.rounded())) }
            start = nil
            draft = nil
          }
      )
      .help(L("Drag to resize")).accessibilityLabel(
        leading ? L("Resize image from the left") : L("Resize image from the right"))
  }
}
