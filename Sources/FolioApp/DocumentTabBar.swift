import AppKit
import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

struct DocumentTabBar: View {
  let model: Workspace
  @Environment(\.interfaceFont) private var font
  @State private var hovered: UUID?

  static func height(for font: InterfaceFont) -> CGFloat { max(34, font.scaled(34)) }

  var body: some View {
    let selected = model.currentTab.id
    HStack(spacing: 0) {
      ScrollViewReader { proxy in
        ScrollView(.horizontal) {
          HStack(spacing: 0) {
            ForEach(model.tabs) { tab in
              item(tab, selected: tab.id == selected)
            }
          }
        }
        .scrollIndicators(.hidden)
        .onChange(of: selected, initial: true) { _, id in proxy.scrollTo(id) }
      }
      Button {
        Task { await model.newTab() }
      } label: {
        Image(systemName: "plus").interfaceFont(13, weight: .medium)
          .frame(width: 32, height: 30).contentShape(Rectangle())
      }
      .buttonStyle(.plain).accessibilityLabel(L("New Tab")).help(model.preferences.help(.newTab))
      if model.libraryOwner != nil && model.tabs.count > 1 {
        Button {
          Task { await model.library.closeRightPane() }
        } label: {
          Image(systemName: "rectangle.split.2x1")
            .frame(width: 30, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(L("Close Split")).accessibilityLabel(L("Close Split"))
      }
    }
    .frame(height: Self.height(for: font))
    .background(Color(nsColor: .windowBackgroundColor))
    .overlay(alignment: .bottom) { Divider() }
    .disabled(model.switching || model.changingTabs)
  }

  private func item(_ tab: DocumentTab, selected: Bool) -> some View {
    let path = model.path(for: tab)
    let title =
      path.map { model.rows.all[$0]?.title ?? $0.noteStem }
      ?? (selected && model.session?.isOpen == true || tab.draftFolder != nil
        ? L("New Note") : L("New Tab"))
    let active = model.library.focusedPane === model
    let close = model.tabs.count > 1 ? L("Close Tab") : L("Close Split")
    return HStack(spacing: 0) {
      Button {
        Task { await model.selectTab(tab.id) }
      } label: {
        HStack(spacing: 6) {
          if selected && model.session?.dirty == true {
            Circle().fill(model.preferences.tint).frame(width: 6, height: 6)
              .accessibilityLabel(L("Not saved"))
          }
          Text(verbatim: title).interfaceFont(12, weight: selected ? .semibold : .regular)
            .lineLimit(1).truncationMode(.middle)
        }
        .frame(minWidth: 74, maxWidth: 156, maxHeight: .infinity)
        .padding(.leading, 12).padding(.trailing, 6).contentShape(Rectangle())
      }
      .buttonStyle(.plain).help(path ?? title)
      .overlay {
        if model.canMoveTab(tab) { TabInput(model: model, id: tab.id).accessibilityHidden(true) }
      }
      .opacity(model.library.draggingTab?.id == tab.id ? 0.45 : 1)
      .contextMenu {
        if model.canMoveTab(tab) {
          ForEach([TabDestination.window, .left, .right], id: \.self) { destination in
            if !model.split || destination == .window
              || (destination == .right) == (model.libraryOwner == nil)
            {
              Button(destination.label) { Task { await model.moveTab(tab.id, to: destination) } }
            }
          }
        }
      }
      .accessibilityAddTraits(selected ? .isSelected : [])
      if model.showsTabs {
        Button {
          Task { await model.closeTab(tab.id) }
        } label: {
          Image(systemName: "xmark").interfaceFont(10, weight: .medium)
            .foregroundStyle(.secondary).frame(width: 24, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(close).accessibilityLabel(close)
      }
    }
    .padding(.trailing, 4)
    .background(
      selected
        ? Color(nsColor: .textBackgroundColor) : Color.primary.opacity(hovered == tab.id ? 0.05 : 0)
    )
    .overlay(alignment: .trailing) { Divider().padding(.vertical, 7) }
    .overlay(alignment: .bottom) {
      if selected && active {
        Rectangle().fill(model.preferences.tint).frame(height: 2)
      }
    }
    .onHover { inside in hovered = inside ? tab.id : nil }
    .id(tab.id)
  }
}

struct PaneRegion: NSViewRepresentable {
  let model: Workspace
  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    model.paneRegion = view
    return view
  }
  func updateNSView(_ view: NSView, context: Context) { model.paneRegion = view }
}
