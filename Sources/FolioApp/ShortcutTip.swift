import SwiftUI

struct ShortcutHover: NSViewRepresentable {
  @Binding var hovering: Bool

  func makeNSView(context: Context) -> Tracker {
    let view = Tracker()
    view.setAccessibilityElement(false)
    return view
  }

  func updateNSView(_ view: Tracker, context: Context) {
    view.hover = { hovering = $0 }
  }

  final class Tracker: NSView {
    var hover: ((Bool) -> Void)?
    override init(frame: NSRect) {
      super.init(frame: frame)
      addTrackingArea(
        NSTrackingArea(
          rect: .zero, options: [.inVisibleRect, .mouseEnteredAndExited, .activeInKeyWindow],
          owner: self, userInfo: nil))
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func mouseEntered(with event: NSEvent) { hover?(true) }
    override func mouseExited(with event: NSEvent) { hover?(false) }
  }
}

private struct ShortcutTip: ViewModifier {
  let text: String
  @State private var hovering = false
  @State private var visible = false

  func body(content: Content) -> some View {
    content
      .background(ShortcutHover(hovering: $hovering))
      .task(id: hovering) {
        visible = false
        guard hovering else { return }
        do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
        guard !Task.isCancelled, hovering else { return }
        visible = true
      }
      .anchorPreference(key: TipAnchor.self, value: .bounds) { anchor in
        visible && hovering ? TipAnchor.Tip(text: text, anchor: anchor) : nil
      }
  }
}

private enum TipAnchor: PreferenceKey {
  struct Tip {
    let text: String
    let anchor: Anchor<CGRect>
  }
  static var defaultValue: Tip? { nil }
  static func reduce(value: inout Tip?, nextValue: () -> Tip?) {
    if let tip = nextValue() { value = tip }
  }
}

struct ShortcutTipLayout: Layout {
  let control: CGRect

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    proposal.replacingUnspecifiedDimensions()
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    guard let label = subviews.first else { return }
    let available = ProposedViewSize(width: bounds.width - 2 * ToolbarMetrics.spacing, height: nil)
    let size = label.sizeThatFits(available)
    let point = Self.origin(for: control, label: size, window: bounds.size)
    label.place(
      at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: available)
  }

  static func origin(for control: CGRect, label: CGSize, window: CGSize) -> CGPoint {
    let margin = ToolbarMetrics.spacing
    let x = max(margin, min(control.midX - label.width / 2, window.width - label.width - margin))
    let below = control.maxY + margin
    let y =
      below + label.height + margin <= window.height ? below : control.minY - label.height - margin
    return CGPoint(x: round(x), y: max(margin, round(y)))
  }
}

extension View {
  func shortcutTip(_ text: String) -> some View {
    modifier(ShortcutTip(text: text))
  }

  func shortcutTips() -> some View {
    overlayPreferenceValue(TipAnchor.self) { tip in
      if let tip {
        GeometryReader { proxy in
          ShortcutTipLayout(control: proxy[tip.anchor]) {
            Text(tip.text)
              .interfaceFont(.caption)
              .foregroundStyle(.primary)
              .fixedSize(horizontal: false, vertical: true)
              .padding(.horizontal, 8).padding(.vertical, 5)
              .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
              .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator, lineWidth: 0.5))
              .shadow(color: .black.opacity(0.10), radius: 3, y: 1)
          }
        }.allowsHitTesting(false).accessibilityHidden(true)
      }
    }
  }
}
