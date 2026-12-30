import FolioEditor
import FolioStrings
import SwiftUI

struct DocumentDropOverlay: View {
  let model: Workspace
  let layout: SplitLayout
  @Environment(\.interfaceFont) private var font
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var noteTargeted = false

  var body: some View {
    let note = model.draggingNote != nil
    let destination = note ? (noteTargeted ? .right : nil) : model.draggingTab?.destination
    GeometryReader { geometry in
      let edge = model.split ? layout.right : SplitLayout.edgeWidth(for: geometry.size.width)
      ZStack(alignment: .trailing) {
        if note {
          let top =
            model.showsTabs && !model.split
            ? DocumentTabBar.height(for: font) + SplitLayout.tabClearance : 0
          NoteSplitDrop(model: model, targeted: $noteTargeted)
            .frame(width: edge)
            .padding(.top, top)
            .onDisappear { noteTargeted = false }
        }
        ZStack {
          if let destination {
            preview(destination, width: geometry.size.width)
              .id(destination)
              .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: anchor(destination))))
          } else if note {
            hint(.right, active: false)
              .frame(width: layout.right)
              .frame(maxWidth: .infinity, alignment: .trailing)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: destination)
        .allowsHitTesting(false)
      }
    }
  }

  private func anchor(_ destination: TabDestination) -> UnitPoint {
    switch destination {
    case .left: .leading
    case .right: .trailing
    case .window: .center
    }
  }

  private func preview(_ destination: TabDestination, width: CGFloat) -> some View {
    let window = destination == .window
    let left =
      window
      ? model.draggingTab.map { drag in model.tabs.contains { $0.id == drag.id } } == true
      : destination == .left
    let paneWidth = left ? layout.left : layout.right
    return hint(destination, active: true)
      .frame(width: window && !model.split ? width : paneWidth)
      .frame(maxWidth: .infinity, alignment: left ? .leading : .trailing)
  }

  private func title(_ destination: TabDestination) -> String {
    if destination == .window { return destination.label }
    if model.split {
      return model.draggingNote != nil ? L("Open to the Right") : destination.label
    }
    return destination == .left ? L("Drop to Split Left") : L("Drop to Split Right")
  }

  private func hint(_ destination: TabDestination, active: Bool) -> some View {
    let accent = model.preferences.tint
    return ZStack {
      if destination != .window {
        RoundedRectangle(cornerRadius: 10)
          .fill(accent.opacity(active ? 0.12 : 0.06))
          .strokeBorder(accent.opacity(active ? 0.85 : 0.38), lineWidth: active ? 2 : 1)
          .padding(6)
      }
      Label(title(destination), systemImage: destination.symbol)
        .interfaceFont(13, weight: .medium).multilineTextAlignment(.center)
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
        .padding(10)
    }
  }
}
