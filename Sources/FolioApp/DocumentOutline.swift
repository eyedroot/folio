import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

struct OutlineEntry: Identifiable, Sendable {
  struct ID: Hashable { let target: Int }
  var id: ID { ID(target: target) }
  let target: Int
  let level: Int
  let title: String

  static func source(_ text: String) -> [Self] {
    let lines = NoteLines(text)
    return NoteOutline(text).headings.compactMap { heading in
      guard !heading.title.isEmpty, (1...lines.count).contains(heading.line) else { return nil }
      let start = lines.ranges[heading.line - 1].lowerBound
      return Self(
        target: start.utf16Offset(in: lines.text), level: heading.level, title: heading.title)
    }
  }
}

struct SourceOutline: ViewModifier {
  let model: Workspace
  let session: NoteSession
  @State private var entries: [OutlineEntry] = []
  @State private var revision: Int?

  func body(content: Content) -> some View {
    let enabled = model.preferences.outlinePosition != .off
    content.modifier(
      DocumentOutline(model: model, entries: entries) { offset in
        guard revision == session.revision else { return }
        model.editor.revealHeading(at: offset)
      }
    )
    .task(id: enabled ? session.revision : nil) {
      guard enabled else {
        entries = []
        return
      }
      let current = session.revision
      let text = session.text
      do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
      let result = await Task.detached { OutlineEntry.source(text) }.value
      guard !Task.isCancelled, current == session.revision else { return }
      entries = result
      revision = current
    }
    .onChange(of: session.documentID) { entries = [] }
  }
}

struct DocumentOutline: ViewModifier {
  let model: Workspace
  let entries: [OutlineEntry]
  let jump: (Int) -> Void
  @State private var hovered: OutlineEntry.ID?
  @Environment(\.interfaceFont) private var font

  func body(content: Content) -> some View {
    let position = model.preferences.outlinePosition
    GeometryReader { geometry in
      HStack(alignment: .top, spacing: 0) {
        if position == .left { outline(width: geometry.size.width) }
        content.frame(maxWidth: .infinity, maxHeight: .infinity)
        if position == .right { outline(width: geometry.size.width) }
      }
    }
  }

  @ViewBuilder private func outline(width: CGFloat) -> some View {
    if entries.count > 1 || (entries.first?.level ?? 1) > 1 {
      let title = L("Table of Contents")
      let panel = min(220, font.scaled(176))
      Group {
        if width < 510 + panel {
          Menu {
            ForEach(entries) { entry in
              Button(entry.title) { jump(entry.target) }
            }
          } label: {
            Image(systemName: "list.bullet").hitTarget(6)
          }
          .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          .help(title).accessibilityLabel(title).padding(.top, 6).frame(width: 34)
        } else {
          VStack(alignment: .leading, spacing: 8) {
            Text(title).interfaceFont(12, weight: .semibold).foregroundStyle(.secondary)
              .padding(.horizontal, 8)
            ScrollView {
              LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(entries) { entry in
                  Button {
                    jump(entry.target)
                  } label: {
                    Text(verbatim: entry.title).lineLimit(2).multilineTextAlignment(.leading)
                      .interfaceFont(13, weight: entry.level == 1 ? .semibold : .regular)
                      .padding(.leading, CGFloat(entry.level - 1) * 10)
                      .frame(maxWidth: .infinity, alignment: .leading)
                      .padding(.horizontal, 8).padding(.vertical, 5)
                      .contentShape(Rectangle())
                  }
                  .buttonStyle(.plain).help(entry.title)
                  .background(
                    hovered == entry.id ? model.preferences.tint.opacity(0.12) : .clear,
                    in: RoundedRectangle(cornerRadius: 6)
                  )
                  .onHover { inside in hovered = inside ? entry.id : nil }
                }
              }
            }
          }
          .padding(10).frame(width: panel)
          .overlay(alignment: model.preferences.outlinePosition == .left ? .trailing : .leading) {
            Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 1)
          }
        }
      }
      .disabled(model.switching)
    }
  }
}
