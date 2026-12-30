import AppKit
import SwiftUI

struct SplitLayout {
  static let dividerWidth: CGFloat = 12
  static let tabClearance: CGFloat = 8

  static func edgeWidth(for width: CGFloat) -> CGFloat { width * 0.35 }

  let available: CGFloat
  let minimum: CGFloat
  let left: CGFloat
  var right: CGFloat { available - left }

  init(width: CGFloat, proportion: CGFloat) {
    let paneWidth = max(0, width - Self.dividerWidth)
    let minimumWidth = min(290, paneWidth * 0.3)
    available = paneWidth
    minimum = minimumWidth
    left = min(paneWidth - minimumWidth, max(minimumWidth, paneWidth * proportion))
  }
}

struct SplitDivider: NSViewRepresentable {
  @Binding var proportion: CGFloat
  let layout: SplitLayout
  let accent: NSColor

  func makeNSView(context: Context) -> SplitDividerView {
    SplitDividerView()
  }

  func updateNSView(_ view: SplitDividerView, context: Context) {
    view.accent = accent
    view.onDrag = { delta, start in
      guard layout.available > 0 else { return }
      let left = min(layout.available - layout.minimum, max(layout.minimum, start + delta))
      proportion = left / layout.available
    }
    view.left = layout.left
  }
}

final class SplitDividerView: NSView {
  var accent = NSColor.controlAccentColor { didSet { needsDisplay = true } }
  var left: CGFloat = 0
  var onDrag: ((CGFloat, CGFloat) -> Void)?
  private var tracking: NSTrackingArea?
  private var hovered = false { didSet { needsDisplay = true } }
  private var dragStart: (x: CGFloat, left: CGFloat)?

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let tracking { removeTrackingArea(tracking) }
    let area = NSTrackingArea(
      rect: .zero,
      options: [.mouseEnteredAndExited, .cursorUpdate, .activeInActiveApp, .inVisibleRect],
      owner: self, userInfo: nil)
    addTrackingArea(area)
    tracking = area
  }

  override func resetCursorRects() {
    super.resetCursorRects()
    addCursorRect(bounds, cursor: .columnResize)
  }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func cursorUpdate(with event: NSEvent) { NSCursor.columnResize.set() }

  override func mouseEntered(with event: NSEvent) {
    hovered = true
    NSCursor.columnResize.set()
  }
  override func mouseExited(with event: NSEvent) { hovered = false }

  override func mouseDown(with event: NSEvent) {
    dragStart = (event.locationInWindow.x, left)
    needsDisplay = true
  }

  override func mouseDragged(with event: NSEvent) {
    guard let dragStart else { return }
    NSCursor.columnResize.set()
    onDrag?(event.locationInWindow.x - dragStart.x, dragStart.left)
  }

  override func mouseUp(with event: NSEvent) {
    dragStart = nil
    hovered = bounds.contains(convert(event.locationInWindow, from: nil))
    needsDisplay = true
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    let active = hovered || dragStart != nil
    (active ? accent.withAlphaComponent(0.16) : NSColor.clear).setFill()
    bounds.fill()
    (active ? accent : NSColor.separatorColor).setFill()
    NSRect(x: bounds.midX - 0.5, y: bounds.minY, width: 1, height: bounds.height).fill()
    let grabber = NSRect(x: bounds.midX - 1.5, y: bounds.midY - 14, width: 3, height: 28)
    NSBezierPath(roundedRect: grabber, xRadius: 1.5, yRadius: 1.5).fill()
  }
}
