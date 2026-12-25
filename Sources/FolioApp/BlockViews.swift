import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

extension MediaAlignment {
  var name: String {
    switch self {
    case .left: L("Left")
    case .center: L("Center")
    case .right: L("Right")
    }
  }
  var alignment: Alignment {
    switch self {
    case .left: .leading
    case .center: .center
    case .right: .trailing
    }
  }
  var text: NSTextAlignment {
    switch self {
    case .left: .left
    case .center: .center
    case .right: .right
    }
  }
  var symbol: String {
    switch self {
    case .left: "text.alignleft"
    case .center: "text.aligncenter"
    case .right: "text.alignright"
    }
  }
}

extension ObsidianCallout.Kind {
  var symbol: String {
    switch self {
    case .abstract: "list.bullet.rectangle"
    case .note: "pencil"
    case .notice: "bell"
    case .info: "info.circle"
    case .todo: "checkmark.circle"
    case .tip: "lightbulb"
    case .success: "checkmark.circle.fill"
    case .question: "questionmark.circle"
    case .warning: "exclamationmark.triangle"
    case .failure: "xmark.circle"
    case .danger: "bolt.trianglebadge.exclamationmark"
    case .bug: "ladybug"
    case .example: "list.bullet"
    case .quote: "quote.opening"
    }
  }
  /// Used by the icon and the title, so both follow the appearance.
  var color: NSColor {
    let (light, dark) =
      switch self {
      case .abstract, .tip, .success:
        (
          NSColor(srgbRed: 0.23, green: 0.41, blue: 0.38, alpha: 1),
          NSColor(srgbRed: 0.57, green: 0.78, blue: 0.72, alpha: 1)
        )
      case .warning, .question:
        (
          NSColor(srgbRed: 0.52, green: 0.37, blue: 0.20, alpha: 1),
          NSColor(srgbRed: 0.85, green: 0.72, blue: 0.53, alpha: 1)
        )
      case .danger, .failure, .bug:
        (
          NSColor(srgbRed: 0.56, green: 0.29, blue: 0.27, alpha: 1),
          NSColor(srgbRed: 0.87, green: 0.66, blue: 0.63, alpha: 1)
        )
      case .note, .notice, .info, .todo, .example, .quote:
        (
          NSColor(srgbRed: 0.30, green: 0.39, blue: 0.48, alpha: 1),
          NSColor(srgbRed: 0.64, green: 0.74, blue: 0.84, alpha: 1)
        )
      }
    return NSColor(name: NSColor.Name("callout-" + rawValue)) {
      $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
    }
  }
}

enum CalloutStyle {
  static var font: NSFont { .systemFont(ofSize: NoteTypography.body, weight: .semibold) }
}
enum CodeStyle {
  static var font: NSFont { .monospacedSystemFont(ofSize: NoteTypography.code, weight: .regular) }
}
enum TableStyle {
  static func font(row: Int) -> NSFont {
    .systemFont(ofSize: NoteTypography.body, weight: row == 0 ? .semibold : .regular)
  }
}

struct CalloutBox<Title: View, Content: View>: View {
  let callout: ObsidianCallout
  var editing = false
  @ViewBuilder var title: () -> Title
  @ViewBuilder var content: () -> Content
  @State private var folded: Bool?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var scheme
  private var expanded: Bool { !(folded ?? (!editing && callout.expanded == false)) }

  var body: some View {
    let tint = Color(nsColor: callout.kind.color)
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .center, spacing: 8) {
        Image(systemName: callout.kind.symbol).font(.system(size: 15, weight: .medium))
          .frame(width: 18)
        title().frame(maxWidth: .infinity, alignment: .leading)
        if callout.expanded != nil {
          Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) { folded = expanded }
          } label: {
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
              .foregroundStyle(Color.secondary)
              .rotationEffect(.degrees(expanded ? 90 : 0)).frame(width: 24, height: 20)
              .hitTarget(8)
          }.buttonStyle(.plain).accessibilityLabel(
            expanded ? L("Collapse callout") : L("Expand callout"))
        }
      }.foregroundStyle(tint)
      if expanded { content() }
    }.padding(.horizontal, 17).padding(.vertical, 14)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        .primary.opacity(scheme == .dark ? 0.052 : 0.027), in: RoundedRectangle(cornerRadius: 10)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.075), lineWidth: 0.7)
      }
      .padding(.vertical, 10)
  }
}

struct CodePanel<Content: View>: View {
  let language: String?
  let code: String
  let preferences: Preferences
  /// Shows a diagram's text above the picture while it is being edited.
  var editsDiagram = false
  var changeLanguage: ((String) -> Void)? = nil
  @ViewBuilder var content: () -> Content
  @State private var copied = false
  @State private var showingSource = false
  @State private var choosing = false
  private var languageLabel: some View {
    Text(isDiagram ? "Mermaid" : language?.isEmpty == false ? (language ?? "") : L("Code"))
      .font(.system(size: 12, weight: .medium, design: .monospaced))
  }
  private var isDiagram: Bool { language?.lowercased() == "mermaid" }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        if let changeLanguage {
          Menu {
            Button(L("Automatic")) { changeLanguage("") }
            ForEach(
              [
                "swift", "rust", "python", "javascript", "typescript", "go", "java", "kotlin",
                "php", "bash", "sql", "json", "yaml", "html", "css", "mermaid", "text",
              ], id: \.self
            ) { name in
              Button(name) { changeLanguage(name) }
            }
          } label: {
            HStack(spacing: 5) {
              languageLabel
              Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                .opacity(choosing ? 1 : 0)
            }.contentShape(Rectangle())
          }
          .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
          .help(L("Code Language")).onHover { choosing = $0 }
        } else {
          languageLabel
        }
        Spacer()
        if isDiagram && !editsDiagram {
          Button {
            showingSource.toggle()
          } label: {
            Text(showingSource ? L("Diagram") : L("Source")).hitTarget(8)
          }
          .buttonStyle(.plain).font(.system(size: 12, weight: .medium))
          .help(showingSource ? L("Show Mermaid diagram") : L("Show Mermaid source"))
        }
        if !isDiagram || showingSource || editsDiagram {
          Button {
            preferences.wrapsCode.toggle()
          } label: {
            Image(
              systemName: preferences.wrapsCode ? "arrow.turn.down.left" : "arrow.right.to.line"
            )
            .frame(width: 24, height: 22).hitTarget(6)
          }.buttonStyle(.plain).help(
            preferences.wrapsCode ? L("Keep long lines on one line") : L("Wrap long lines")
          )
          .accessibilityLabel(L("Wrap long lines"))
          .accessibilityValue(preferences.wrapsCode ? L("On") : L("Off"))
        }
        Button {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(code, forType: .string)
          copied = true
          Task {
            try? await Task.sleep(for: .seconds(1.2))
            copied = false
          }
        } label: {
          Image(systemName: copied ? "checkmark" : "doc.on.doc").frame(width: 24, height: 22)
            .hitTarget(6)
        }.buttonStyle(.plain).help(L("Copy code"))
      }.frame(height: 22).padding(.horizontal, 14).padding(.vertical, 6)
        .foregroundStyle(.secondary)
      Divider()
      if isDiagram && !showingSource {
        if editsDiagram {
          content().padding(.horizontal, 15).padding(.vertical, 14)
          Divider()
        }
        MermaidPreview(source: code, editing: editsDiagram)
          .padding(.horizontal, 15).padding(.vertical, 14)
      } else {
        content().padding(.horizontal, 15).padding(.vertical, 14)
      }
    }
    .onChange(of: code) { showingSource = false }
    .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).stroke(.primary.opacity(0.10)))
    .padding(.vertical, 10)
  }
}

struct NoteImage: View {
  let target: String
  let model: Workspace
  let session: NoteSession
  let placement: MediaAlignment?
  var sourcePath: String? = nil
  var embeddingDepth = 0
  var resize: ((Int?) -> Void)? = nil
  var menu: AnyView? = nil
  @Environment(\.noteMeasure) private var measure
  @State private var draft: CGFloat?
  @State private var shown: CGFloat = 0
  @State private var hovered = false

  var body: some View {
    let name = NoteResolver.split(target).path
    let source = sourcePath ?? session.path ?? ""
    let ext = (name as NSString).pathExtension.lowercased()
    Group {
      if ext != "md", let url = model.attachmentURL(name: name, from: source, vault: session.vault)
      {
        if Workspace.imageTypes.contains(url.pathExtension.lowercased()) {
          picture(url, source: source)
        } else if name.isWebPagePath {
          WebPageCard(
            title: EmbeddedNoteLoader.title(target, fallback: name.noteStem), path: name,
            tint: model.preferences.tint
          ) {
            model.follow(EmbeddedNoteLoader.link(target, from: source, notes: model.snapshot.notes))
          }
        } else {
          Button {
            model.follow(EmbeddedNoteLoader.link(target, from: source, notes: model.snapshot.notes))
          } label: {
            Label(name, systemImage: "doc")
          }.buttonStyle(.plain).foregroundStyle(model.preferences.tint)
            .help(L("Open attachment"))
        }
      } else if Workspace.imageTypes.contains(ext) {
        Label(name, systemImage: "photo").font(.callout).foregroundStyle(.secondary)
          .padding(14).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
      } else if embeddingDepth == 0 {
        EmbeddedNoteView(target: target, source: source, model: model, session: session)
      } else {
        Button {
          model.follow(EmbeddedNoteLoader.link(target, from: source, notes: model.snapshot.notes))
        } label: {
          Label(name.isEmpty ? L("Open note") : name, systemImage: "doc.richtext")
        }.buttonStyle(.plain).foregroundStyle(model.preferences.tint)
          .help(L("Open the embedded note"))
      }
    }.frame(maxWidth: .infinity, alignment: (placement ?? .center).alignment)
      .padding(.horizontal, -outreach)
      .padding(.vertical, 10)
  }

  /// How far a wide image goes past the text on each side.
  private var outreach: CGFloat {
    guard let measure, let width = draft ?? explicitWidth else { return 0 }
    return max(0, (min(width, measure.pane) - measure.column) / 2)
  }

  private func picture(_ url: URL, source: String) -> some View {
    let width = draft ?? explicitWidth
    return Button {
      model.showImage(url, in: source)
    } label: {
      AttachmentImage(url: url, maxPixels: 2200)
        .frame(
          maxWidth: width ?? (placement == nil ? 720 : 470), maxHeight: width == nil ? 320 : nil
        )
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }.buttonStyle(.plain).help(url.lastPathComponent)
      .onGeometryChange(for: CGFloat.self) {
        $0.size.width
      } action: {
        shown = $0
      }
      .overlay {
        if let resize, let measure, hovered || draft != nil {
          ImageResizeHandles(
            placement: placement, width: shown, measure: measure, draft: $draft,
            commit: { resize($0) })
        }
      }
      .overlay(alignment: .topTrailing) {
        if hovered, draft == nil, let menu { menu.padding(8) }
      }
      .onHover { hovered = $0 }
  }

  private var explicitWidth: CGFloat? {
    let size = target.split(separator: "|").dropFirst().last?.split(separator: "x").first
    return size.flatMap { Int($0) }.flatMap { $0 > 0 ? CGFloat(min($0, 4000)) : nil }
  }
}

struct NoteTable<Cell: View>: View {
  let rowCount: Int
  let columnCount: Int
  let placement: MediaAlignment?
  let align: (Int) -> MediaAlignment?
  @ViewBuilder let cell: (Int, Int) -> Cell

  var body: some View {
    Group {
      if columnCount > 5 {
        ScrollView(.horizontal) { grid.frame(width: CGFloat(columnCount) * 165) }
      } else {
        grid
      }
    }
    .padding(.leading, placement == .right ? 66 : placement == .center ? 33 : 0)
    .padding(.trailing, placement == .left ? 66 : placement == .center ? 33 : 0)
    .padding(.vertical, 10)
  }

  private var grid: some View {
    VStack(spacing: 0) {
      ForEach(0..<rowCount, id: \.self) { row in
        TableRowLayout {
          ForEach(0..<columnCount, id: \.self) { column in
            let alignment = align(column) ?? .left
            cell(row, column)
              .padding(.horizontal, 11).padding(.vertical, 9)
              .frame(
                minWidth: 0, maxWidth: .infinity, minHeight: 37, maxHeight: .infinity,
                alignment: alignment.alignment
              )
              .overlay(alignment: .trailing) {
                if column + 1 < columnCount {
                  Rectangle().fill(.primary.opacity(0.14)).frame(width: 1)
                }
              }
          }
        }
        .background(.primary.opacity(row == 0 ? 0.052 : 0))
        if row + 1 < rowCount { Divider() }
      }
    }.clipShape(RoundedRectangle(cornerRadius: 7))
      .overlay(RoundedRectangle(cornerRadius: 7).stroke(.primary.opacity(0.16)))
  }
}
