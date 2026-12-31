import AppKit
import FolioEditor
import FolioStrings
import SwiftUI

struct FolderButton: NSViewRepresentable {
  let path: String
  let count: Int
  let selected: Bool
  let tint: NSColor
  var symbol: String = "folder"
  let model: Workspace
  let item: OpenVault
  let select: () -> Void

  func makeNSView(context: Context) -> Row {
    let row = Row()
    row.setButtonType(.momentaryChange)
    row.isBordered = false
    row.target = row
    row.action = #selector(Row.choose)
    row.setContentHuggingPriority(.defaultLow, for: .horizontal)
    row.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    row.registerForDraggedTypes([FolderDragSource.pasteboardType])
    return row
  }

  func updateNSView(_ row: Row, context: Context) {
    row.select = select
    row.model = model
    row.item = item
    row.path = path
    let name = (path as NSString).lastPathComponent
    row.title = name
    row.toolTip = path
    row.total = count.formatted(.number.locale(Language.locale))
    row.current = selected
    row.interface = model.preferences.interfaceFont
    row.setAccessibilityLabel("\(name), \(row.total)")
    row.setAccessibilitySelected(selected)
    if row.tint != tint || row.symbol != symbol {
      row.tint = tint
      row.symbol = symbol
      let style = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        .applying(.init(paletteColors: [tint]))
      row.icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(style)
    }
    row.needsDisplay = true
  }

  final class Row: NSButton {
    var current = false
    var total = ""
    var interface = InterfaceFont()
    var tint: NSColor?
    var icon: NSImage?
    var symbol: String?
    var select: (() -> Void)?
    weak var model: Workspace?
    weak var item: OpenVault?
    var path = ""
    private var dragSource: FolderDragSource?
    private var placement: FolderDrop.Placement? {
      didSet { if oldValue != placement { needsDisplay = true } }
    }

    override func mouseDown(with event: NSEvent) {
      guard let window else { return }
      let start = event.locationInWindow
      while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
        if next.type == .leftMouseUp {
          if bounds.contains(convert(next.locationInWindow, from: nil)) { performClick(nil) }
          return
        }
        let point = next.locationInWindow
        guard hypot(point.x - start.x, point.y - start.y) >= 4 else { continue }
        guard let model, let item else { return }
        let source = FolderDragSource(model: model, item: item, path: path)
        source.onEnd = { [weak self] in self?.dragSource = nil }
        dragSource = source
        let pasteboard = NSPasteboardItem()
        pasteboard.setString(UUID().uuidString, forType: FolderDragSource.pasteboardType)
        let dragItem = NSDraggingItem(pasteboardWriter: pasteboard)
        guard let image = icon ?? NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        else { return }
        let local = convert(point, from: nil)
        dragItem.setDraggingFrame(NSRect(origin: local, size: image.size), contents: image)
        beginDraggingSession(with: [dragItem], event: next, source: source)
        return
      }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
      draggingUpdated(sender)
    }

    private func dropPlacement(_ sender: NSDraggingInfo, source: FolderDragSource)
      -> FolderDrop.Placement
    {
      guard source.files.isEmpty else { return .inside }
      let y = convert(sender.draggingLocation, from: nil).y
      let fromTop = isFlipped ? y - bounds.minY : bounds.maxY - y
      if fromTop < bounds.height / 4 { return .before }
      if fromTop > bounds.height * 0.75 { return .after }
      return .inside
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
      guard let model, let item,
        let source = FolderDrop.dragSource(sender, model: model, item: item)
      else {
        placement = nil
        return []
      }
      let position = dropPlacement(sender, source: source)
      let valid =
        position == .inside
        ? FolderDrop.source(sender, model: model, item: item, destination: path) != nil
        : FolderDrop.acceptsEdge(source: source.path, target: path)
      placement = valid ? position : nil
      return valid ? .move : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
      placement = nil
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
      placement = nil
      guard let model, let item,
        let source = FolderDrop.dragSource(sender, model: model, item: item)
      else { return false }
      let position = dropPlacement(sender, source: source)
      if position != .inside {
        return FolderDrop.dropEdge(source, relativeTo: path, placement: position)
      }
      return FolderDrop.perform(sender, model: model, item: item, destination: path)
    }

    @objc func choose() { select?() }

    override func draw(_ dirtyRect: NSRect) {
      if current || isHighlighted {
        NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.13 : 0.085).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
      }
      if let placement {
        let accent = model?.preferences.accent ?? .controlAccentColor
        if placement == .inside {
          accent.setStroke()
          NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8).stroke()
        } else {
          accent.setFill()
          let y = (placement == .before) == isFlipped ? bounds.minY : bounds.maxY - 2
          NSRect(x: bounds.minX, y: y, width: bounds.width, height: 2).fill()
        }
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
        .font: interface.digits(13, weight: .medium),
        .foregroundColor: NSColor.secondaryLabelColor,
      ]
      let size = (total as NSString).size(withAttributes: digits)
      let right = bounds.width - 9 - ceil(size.width)
      (total as NSString).draw(
        at: NSPoint(x: right, y: floor(bounds.midY - size.height / 2)), withAttributes: digits)
      let font = interface.font(13, weight: current ? .semibold : .regular)
      let height = ceil(font.ascender - font.descender + font.leading)
      let nameRect = NSRect(
        x: 30, y: floor(bounds.midY - height / 2), width: max(0, right - 32), height: height)
      (title as NSString).draw(
        with: nameRect, options: [.truncatesLastVisibleLine, .usesLineFragmentOrigin],
        attributes: [.font: font, .foregroundColor: NSColor.labelColor])
    }
  }
}
