import FolioCore
import FolioStrings
import SwiftUI

struct TableMovePreview: Equatable {
  let axis: TableFormat.Axis
  let source: Range<Int>
  let start: CGFloat
  let end: CGFloat
  var boundary: Int?
  var line: CGFloat?
}

struct TableMoveGuide: View {
  let preview: TableMovePreview
  let tint: Color

  var body: some View {
    GeometryReader { geometry in
      let row = preview.axis == .row
      let size = geometry.size
      let length = row ? size.height : size.width
      let lower = max(0, preview.start)
      let upper = min(length, preview.end)
      if upper > lower {
        RoundedRectangle(cornerRadius: 4)
          .fill(tint.opacity(0.12))
          .strokeBorder(tint.opacity(0.6), lineWidth: 1)
          .frame(width: row ? size.width : upper - lower, height: row ? upper - lower : size.height)
          .position(
            x: row ? size.width / 2 : (lower + upper) / 2,
            y: row ? (lower + upper) / 2 : size.height / 2)
      }
      if let line = preview.line {
        let position = max(0, min(length, line))
        Capsule().fill(tint)
          .frame(width: row ? size.width : 2, height: row ? 2 : size.height)
          .position(x: row ? size.width / 2 : position, y: row ? position : size.height / 2)
        ForEach([false, true], id: \.self) { end in
          Circle().fill(tint).frame(width: 6, height: 6)
            .position(
              x: row ? (end ? size.width : 0) : position,
              y: row ? position : (end ? size.height : 0))
        }
      }
    }.allowsHitTesting(false).accessibilityHidden(true)
  }
}

struct TableReorderRail: NSViewRepresentable {
  let axis: TableFormat.Axis
  let tracker: TableDragTracker
  let rowCount: Int
  let widths: [CGFloat]
  let format: TableFormat
  let viewport: CGSize
  let tint: NSColor
  let canStart: () -> Bool
  let preview: (TableMovePreview?) -> Void
  let drop: (TableMovePreview) -> Void
  let select: (Range<Int>) -> Void

  func makeNSView(context: Context) -> Rail { Rail() }
  func updateNSView(_ view: Rail, context: Context) {
    view.actions = self
    view.setAccessibilityLabel(axis == .row ? L("Move Row") : L("Move Column"))
  }
  static func dismantleNSView(_ view: Rail, coordinator: ()) {
    view.cancel()
    view.actions = nil
  }

  // Only the two gutters track the mouse. They don't take clicks or drags away from the text.
  final class Rail: NSView {
    var actions: TableReorderRail?
    private var tracking: NSTrackingArea?
    private var escapeMonitor: Any?
    private var hover: TableMovePreview?
    private var press: CGPoint?
    private var drag: TableMovePreview?
    private var dragLocation: CGPoint?
    private var scrollTask: Task<Void, Never>?
    private var isRow: Bool { actions?.axis == .row }
    private var length: CGFloat { isRow ? bounds.height : bounds.width }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() {
      addCursorRect(bounds, cursor: .openHand)
    }

    override func updateTrackingAreas() {
      super.updateTrackingAreas()
      if let tracking { removeTrackingArea(tracking) }
      let area = NSTrackingArea(
        rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect],
        owner: self, userInfo: nil)
      addTrackingArea(area)
      tracking = area
    }

    private func coordinate(_ point: CGPoint) -> CGFloat { isRow ? point.y : point.x }

    private func band(at offset: CGFloat) -> TableMovePreview? {
      guard let actions, let origin = actions.tracker.frame(of: TableCell(0, 0), in: self)
      else { return nil }
      let count = isRow ? actions.rowCount : actions.widths.count
      var index = 0
      var start = isRow ? origin.minY : origin.minX
      while index < count {
        let group = actions.format.movableRange(actions.axis, containing: index)
        guard group.upperBound > index, group.upperBound <= count else { return nil }
        let end: CGFloat
        if isRow {
          if group.upperBound == count {
            end = length
          } else {
            guard let next = actions.tracker.frame(of: TableCell(group.upperBound, 0), in: self)
            else { return nil }
            end = next.minY - 0.5
          }
        } else {
          end = start + actions.widths[group].reduce(0, +)
        }
        if offset < end || group.upperBound == count {
          return TableMovePreview(axis: actions.axis, source: group, start: start, end: end)
        }
        start = end
        index = group.upperBound
      }
      return nil
    }

    private func show(_ next: TableMovePreview?) {
      guard hover != next else { return }
      hover = next
      if let next {
        let number = (next.source.lowerBound + 1).formatted(.number.locale(Language.locale))
        toolTip = isRow ? L("Drag to move row \(number)") : L("Drag to move column \(number)")
      } else {
        toolTip = nil
      }
      needsDisplay = true
    }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseMoved(with event: NSEvent) {
      guard press == nil, actions?.canStart() == true else { return }
      let point = convert(event.locationInWindow, from: nil)
      show(bounds.contains(point) ? band(at: coordinate(point)) : nil)
    }
    override func mouseExited(with event: NSEvent) {
      if press == nil { show(nil) }
    }

    override func mouseDown(with event: NSEvent) {
      guard actions?.canStart() == true, !event.modifierFlags.contains(.control) else { return }
      let point = convert(event.locationInWindow, from: nil)
      guard let source = band(at: coordinate(point)) else { return }
      show(source)
      press = point
      escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] key in
        guard let self, key.window === self.window, key.keyCode == 53 else { return key }
        self.cancel()
        return nil
      }
    }

    override func mouseDragged(with event: NSEvent) {
      guard let press, hover != nil else { return }
      let point = convert(event.locationInWindow, from: nil)
      guard drag != nil || abs(coordinate(point) - coordinate(press)) >= 3 else { return }
      NSCursor.closedHand.set()
      dragLocation = event.locationInWindow
      updateDrag(at: point)
      if scrollTask == nil, scrollDelta(at: point) != 0 {
        scrollTask = Task { @MainActor [weak self] in
          try? await Task.sleep(for: .milliseconds(250))
          while !Task.isCancelled, self?.scrollAtEdge() == true {
            try? await Task.sleep(for: .milliseconds(32))
          }
          if !Task.isCancelled { self?.scrollTask = nil }
        }
      }
    }

    private var dropZone: CGRect {
      guard let actions else { return .null }
      let origin = CGPoint(x: isRow ? bounds.maxX : 0, y: isRow ? 0 : bounds.maxY)
      return CGRect(origin: origin, size: actions.viewport).union(bounds)
        .insetBy(dx: -18, dy: -18)
    }

    private func updateDrag(at point: CGPoint) {
      guard var next = hover, let actions else { return }
      let offset = coordinate(point)
      if dropZone.contains(point), let target = band(at: offset) {
        let after = offset >= (target.start + target.end) / 2
        let gap = after ? target.source.upperBound : target.source.lowerBound
        let line = after ? target.end : target.start
        if !(next.source.lowerBound...next.source.upperBound).contains(gap) {
          next.line = line
          next.boundary = gap
        }
      }
      if drag != next {
        drag = next
        needsDisplay = true
        actions.preview(next)
      }
    }

    private func scrollDelta(at point: CGPoint) -> CGFloat {
      guard dropZone.contains(point), let actions else { return 0 }
      let start: CGFloat
      let end: CGFloat
      let lower: CGFloat
      let upper: CGFloat
      if isRow {
        guard let clip = enclosingScrollView?.contentView else { return 0 }
        let page = convert(clip.bounds, from: clip)
        start = 0
        end = length
        lower = page.minY
        upper = page.maxY
      } else {
        guard let first = actions.tracker.frame(of: TableCell(0, 0), in: self) else { return 0 }
        start = first.minX
        end = start + actions.widths.reduce(0, +)
        lower = 0
        upper = length
      }
      let offset = coordinate(point)
      if offset < lower + 16, offset >= lower - 18 { return max(-12, min(0, start - lower)) }
      if offset > upper - 16, offset <= upper + 18 { return min(12, max(0, end - upper)) }
      return 0
    }

    private func scrollAtEdge() -> Bool {
      guard let dragLocation, let actions, let source = hover, actions.canStart(),
        let scroll = isRow ? enclosingScrollView : actions.tracker.horizontalScrollView
      else { return false }
      let delta = scrollDelta(at: convert(dragLocation, from: nil))
      guard abs(delta) > 0.5 else { return false }
      let clip = scroll.contentView
      let old = clip.bounds.origin
      var origin = old
      if isRow { origin.y += clip.isFlipped ? delta : -delta } else { origin.x += delta }
      clip.scroll(to: origin)
      scroll.reflectScrolledClipView(clip)
      guard clip.bounds.origin != old else { return false }
      if !isRow {
        let shift = old.x - clip.bounds.origin.x
        show(
          TableMovePreview(
            axis: source.axis, source: source.source,
            start: source.start + shift, end: source.end + shift))
      }
      updateDrag(at: convert(dragLocation, from: nil))
      return true
    }

    override func mouseUp(with event: NSEvent) {
      guard press != nil, let actions else { return }
      mouseDragged(with: event)
      let result = drag
      let clicked = hover
      cancel()
      guard actions.canStart() else { return }
      if let result {
        if result.boundary != nil { actions.drop(result) }
      } else if let clicked, bounds.contains(convert(event.locationInWindow, from: nil)) {
        actions.select(clicked.source)
      }
    }

    func cancel() {
      scrollTask?.cancel()
      scrollTask = nil
      dragLocation = nil
      if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
      escapeMonitor = nil
      press = nil
      if drag != nil {
        drag = nil
        actions?.preview(nil)
        NSCursor.arrow.set()
      }
      show(nil)
    }

    override func draw(_ dirtyRect: NSRect) {
      guard let hover, let actions, hover.end > 0, hover.start < length else { return }
      let mid = (max(0, hover.start) + min(length, hover.end)) / 2
      let size = isRow ? CGSize(width: 14, height: 24) : CGSize(width: 24, height: 14)
      let x = isRow ? bounds.midX : mid
      let y = isRow ? mid : bounds.midY
      let box = CGRect(
        x: x - size.width / 2, y: y - size.height / 2, width: size.width, height: size.height)
      let color = drag == nil ? NSColor.secondaryLabelColor : actions.tint
      color.withAlphaComponent(drag == nil ? 0.12 : 0.18).setFill()
      NSBezierPath(roundedRect: box, xRadius: 5, yRadius: 5).fill()
      color.setFill()
      for a: CGFloat in [-4, 0, 4] {
        for b: CGFloat in [-2, 2] {
          let point = CGPoint(x: x + (isRow ? b : a), y: y + (isRow ? a : b))
          NSBezierPath(ovalIn: CGRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2)).fill()
        }
      }
    }
  }
}
