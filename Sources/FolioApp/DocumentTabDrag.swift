import AppKit
import FolioStrings
import SwiftUI

enum TabDestination {
  case left, right, window

  var label: String {
    switch self {
    case .left: L("Move Tab to Left Pane")
    case .right: L("Move Tab to Right Pane")
    case .window: L("Move Tab to New Window")
    }
  }

  var symbol: String {
    switch self {
    case .left: "rectangle.lefthalf.inset.filled"
    case .right: "rectangle.righthalf.inset.filled"
    case .window: "macwindow.badge.plus"
    }
  }
}

struct TabDrag {
  let id: UUID
  let destination: TabDestination?

  @MainActor static func destination(at point: NSPoint, from model: Workspace, bar: NSRect)
    -> TabDestination?
  {
    guard let region = model.paneRegion else { return nil }
    let frame = region.convert(region.bounds, to: nil)
    if let other = model.libraryOwner ?? model.rightPane, let peer = other.paneRegion {
      if peer.convert(peer.bounds, to: nil).contains(point) {
        return model.libraryOwner == nil ? .right : .left
      }
    }
    if frame.contains(point) {
      guard point.y < bar.minY - 8 else { return nil }
      if !model.split {
        let reach = min(240, frame.width * 0.28)
        if point.x <= frame.minX + reach { return .left }
        if point.x >= frame.maxX - reach { return .right }
      }
    } else if bar.insetBy(dx: -10, dy: -10).contains(point) {
      return nil
    }
    return .window
  }
}

struct TabDragHint: View {
  let model: Workspace
  let destination: TabDestination

  var body: some View {
    let accent = model.preferences.tint
    let window = destination == .window
    let side = destination == .left ? Alignment.leading : .trailing
    GeometryReader { geometry in
      ZStack {
        if !window {
          RoundedRectangle(cornerRadius: 10)
            .fill(accent.opacity(0.12)).strokeBorder(accent.opacity(0.85), lineWidth: 2)
            .padding(6)
        }
        Label(destination.label, systemImage: destination.symbol)
          .interfaceFont(13, weight: .medium).multilineTextAlignment(.center)
          .padding(.horizontal, 14).padding(.vertical, 9)
          .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
          .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
          .padding(10)
      }
      .frame(
        width: !model.split && !window ? geometry.size.width / 2 : geometry.size.width,
        height: geometry.size.height
      )
      .frame(maxWidth: .infinity, alignment: side)
    }
    .allowsHitTesting(false)
  }
}

struct TabInput: NSViewRepresentable {
  let model: Workspace
  let id: UUID

  func makeNSView(context: Context) -> TabView {
    let view = TabView()
    view.setAccessibilityElement(false)
    return view
  }

  func updateNSView(_ view: TabView, context: Context) {
    if view.id != id || view.model !== model { view.cancelPress() }
    view.model = model
    view.id = id
  }

  static func dismantleNSView(_ view: TabView, coordinator: ()) { view.cancelPress() }

  final class TabView: NSView {
    weak var model: Workspace?
    var id: UUID?
    private var start: NSPoint?
    private var dragging = false

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
      if let event = NSApp.currentEvent,
        event.type == .rightMouseDown
          || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
      {
        return nil
      }
      return super.hitTest(point)
    }

    override func resetCursorRects() {
      super.resetCursorRects()
      addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
      cancelPress()
      guard model?.canChangeTabs == true else { return }
      start = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
      guard let start, let model, let id, model.canChangeTabs else { return }
      if dragging && model.library.draggingTab?.id != id { return }
      let point = event.locationInWindow
      guard dragging || hypot(point.x - start.x, point.y - start.y) >= 5 else { return }
      dragging = true
      let destination = TabDrag.destination(at: point, from: model, bar: convert(bounds, to: nil))
      if model.library.draggingTab?.id != id
        || model.library.draggingTab?.destination != destination
      {
        model.library.draggingTab = TabDrag(id: id, destination: destination)
      }
      NSCursor.closedHand.set()
    }

    override func mouseUp(with event: NSEvent) {
      defer { cancelPress() }
      guard start != nil, let model, let id, model.canChangeTabs else { return }
      let point = event.locationInWindow
      if dragging {
        guard model.library.draggingTab?.id == id,
          let destination = TabDrag.destination(
            at: point, from: model, bar: convert(bounds, to: nil))
        else { return }
        let screenPoint = window?.convertPoint(toScreen: point)
        Task { await model.moveTab(id, to: destination, at: screenPoint) }
      } else if bounds.contains(convert(point, from: nil)) {
        Task { await model.selectTab(id) }
      }
    }

    func cancelPress() {
      if dragging, let model, model.library.draggingTab?.id == id {
        model.library.draggingTab = nil
      }
      if dragging {
        NSCursor.arrow.set()
        window?.invalidateCursorRects(for: self)
      }
      dragging = false
      start = nil
    }
  }
}
