import AppKit
import FolioStrings
import SwiftUI

struct FolderButton: NSViewRepresentable {
  let path: String
  let count: Int
  let selected: Bool
  let tint: NSColor
  let select: () -> Void

  func makeNSView(context: Context) -> Row {
    let row = Row()
    row.setButtonType(.momentaryChange)
    row.isBordered = false
    row.target = row
    row.action = #selector(Row.choose)
    row.setContentHuggingPriority(.defaultLow, for: .horizontal)
    row.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return row
  }

  func updateNSView(_ row: Row, context: Context) {
    row.select = select
    let name = (path as NSString).lastPathComponent
    row.title = name
    row.toolTip = path
    row.total = count.formatted(.number.locale(Language.locale))
    row.current = selected
    row.setAccessibilityLabel("\(name), \(row.total)")
    row.setAccessibilitySelected(selected)
    if row.tint != tint {
      row.tint = tint
      let style = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        .applying(.init(paletteColors: [tint]))
      row.icon = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)?
        .withSymbolConfiguration(style)
    }
    row.needsDisplay = true
  }

  final class Row: NSButton {
    var current = false
    var total = ""
    var tint: NSColor?
    var icon: NSImage?
    var select: (() -> Void)?

    @objc func choose() { select?() }

    override func draw(_ dirtyRect: NSRect) {
      if current || isHighlighted {
        NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.13 : 0.085).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
      }
      if let icon {
        let size = icon.size
        icon.draw(
          in: NSRect(
            x: 14.5 - size.width / 2, y: bounds.midY - size.height / 2,
            width: size.width, height: size.height),
          from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      }
      let digits: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium),
        .foregroundColor: NSColor.secondaryLabelColor,
      ]
      let size = (total as NSString).size(withAttributes: digits)
      let right = bounds.width - 9 - ceil(size.width)
      (total as NSString).draw(
        at: NSPoint(x: right, y: floor(bounds.midY - size.height / 2)), withAttributes: digits)
      let font = NSFont.systemFont(ofSize: 13, weight: current ? .semibold : .regular)
      let height = ceil(font.ascender - font.descender + font.leading)
      let nameRect = NSRect(
        x: 30, y: floor(bounds.midY - height / 2), width: max(0, right - 32), height: height)
      (title as NSString).draw(
        with: nameRect, options: [.truncatesLastVisibleLine, .usesLineFragmentOrigin],
        attributes: [.font: font, .foregroundColor: NSColor.labelColor])
    }
  }
}
