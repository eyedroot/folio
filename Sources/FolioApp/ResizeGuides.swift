import FolioCore
import FolioStrings
import SwiftUI

struct ResizeGuides: Equatable {
  private let measure: NoteMeasure
  private let placement: MediaAlignment?
  private let minimum: CGFloat
  private let maximum: CGFloat
  let widths: [CGFloat]
  private(set) var snapped: CGFloat?
  private(set) var displayedWidth: CGFloat?

  init(
    measure: NoteMeasure, placement: MediaAlignment?, minimum: CGFloat, maximum: CGFloat,
    peers: [CGFloat]
  ) {
    self.measure = measure
    self.placement = placement
    self.minimum = minimum
    self.maximum = max(minimum, maximum)
    let visibleMaximum = min(self.maximum, measure.pane)
    let standard = [
      measure.column / 2, measure.column * 0.75, measure.column,
      (measure.column + measure.pane) / 2, measure.pane,
    ]
    func appendDistinct(_ candidate: CGFloat, to values: inout [CGFloat]) {
      guard candidate.isFinite, candidate >= minimum, candidate <= visibleMaximum,
        !values.contains(where: { abs($0 - candidate) < 1 })
      else { return }
      values.append(candidate)
    }
    var standardWidths: [CGFloat] = []
    for candidate in standard { appendDistinct(candidate, to: &standardWidths) }
    var selected: [CGFloat] = []
    for candidate in peers {
      guard selected.count < 7 - standardWidths.count else { break }
      if !standardWidths.contains(where: { abs($0 - candidate) < 1 }) {
        appendDistinct(candidate, to: &selected)
      }
    }
    selected.append(contentsOf: standardWidths)
    widths = selected
  }

  mutating func width(from start: CGFloat, drag: CGFloat, leading: Bool, bypass: Bool) -> CGFloat {
    let movement = leading ? -drag : drag
    let raw: CGFloat
    if (placement ?? .center) == .center {
      raw = start + movement * 2
    } else if start <= measure.column {
      let toColumn = measure.column - start
      raw =
        movement <= toColumn
        ? start + movement : measure.column + (movement - toColumn) * 2
    } else {
      let toColumn = (measure.column - start) / 2
      raw =
        movement >= toColumn
        ? start + movement * 2 : measure.column + movement - toColumn
    }
    let value = min(maximum, max(minimum, raw))
    defer { displayedWidth = snapped ?? value }
    if bypass {
      snapped = nil
      return value
    }
    func edgeDistance(_ target: CGFloat) -> CGFloat {
      abs(edgePosition(for: value) - edgePosition(for: target))
    }
    if let snapped, edgeDistance(snapped) <= 10 { return snapped }
    snapped = widths.filter { edgeDistance($0) <= 6 }.min {
      edgeDistance($0) < edgeDistance($1)
    }
    return snapped ?? value
  }

  private func edgePosition(for width: CGFloat) -> CGFloat {
    if (placement ?? .center) == .center || width > measure.column { return width / 2 }
    return width - measure.column / 2
  }

  func offsets(for width: CGFloat) -> [CGFloat] {
    if (placement ?? .center) == .center || width > measure.column {
      return [-width / 2, width / 2]
    }
    return placement == .right
      ? [measure.column / 2 - width] : [width - measure.column / 2]
  }
}

struct ResizeGuidePreference: PreferenceKey {
  static let defaultValue: ResizeGuides? = nil
  static func reduce(value: inout ResizeGuides?, nextValue: () -> ResizeGuides?) {
    if let next = nextValue() { value = next }
  }
}

struct ResizeGuideOverlay: View {
  let guides: ResizeGuides
  let tint: Color

  var body: some View {
    Canvas { context, size in
      for width in guides.widths {
        let active = width == guides.snapped
        for offset in guides.offsets(for: width) {
          let x = size.width / 2 + offset
          guard x >= 0 && x <= size.width else { continue }
          var path = Path()
          path.move(to: CGPoint(x: x, y: 0))
          path.addLine(to: CGPoint(x: x, y: size.height))
          context.stroke(
            path, with: .color(tint.opacity(active ? 0.7 : 0.28)),
            style: StrokeStyle(lineWidth: active ? 1.2 : 0.8, dash: active ? [] : [4, 4]))
        }
      }
    }
    .overlay(alignment: .topTrailing) {
      if let width = guides.displayedWidth {
        ResizeWidthLabel(width: width, snapped: guides.snapped != nil)
          .padding(12)
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

private struct ResizeWidthLabel: View {
  let width: CGFloat
  let snapped: Bool

  var body: some View {
    HStack(spacing: 5) {
      Image(systemName: "arrow.left.and.right")
      Text(Int(width.rounded()), format: .number.locale(Language.locale))
    }
    .font(.system(size: 11, weight: .semibold)).monospacedDigit()
    .foregroundStyle(snapped ? Color(nsColor: .textBackgroundColor) : Color.primary)
    .padding(.horizontal, 9).padding(.vertical, 4)
    .background {
      if snapped { Capsule().fill(.tint) } else { Capsule().fill(.regularMaterial) }
    }
    .fixedSize().allowsHitTesting(false).accessibilityHidden(true)
  }
}

// AppKit owns the drag until mouse-up, even when the content reflows under the pointer.
struct MediaResizeHandle: NSViewRepresentable {
  let changed: (CGSize) -> Void
  let ended: () -> Void

  func makeNSView(context: Context) -> Handle { Handle() }
  func updateNSView(_ view: Handle, context: Context) {
    view.callbacks = self
  }

  final class Handle: NSView {
    var callbacks: MediaResizeHandle?
    private var start: CGPoint?
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { start = event.locationInWindow }
    override func mouseDragged(with event: NSEvent) {
      guard let start else { return }
      let point = event.locationInWindow
      callbacks?.changed(CGSize(width: point.x - start.x, height: start.y - point.y))
    }
    override func mouseUp(with event: NSEvent) {
      guard start != nil else { return }
      start = nil
      callbacks?.ended()
    }
  }
}
