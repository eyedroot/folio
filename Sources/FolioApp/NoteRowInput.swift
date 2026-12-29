import AppKit
import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

struct NoteRowInput: NSViewRepresentable {
  let model: Workspace
  let path: String

  func makeNSView(context: Context) -> Row {
    let view = Row()
    view.setAccessibilityElement(false)
    return view
  }

  func updateNSView(_ row: Row, context: Context) {
    if row.path != path || row.vault !== model.activeVault { row.cancelPress() }
    row.model = model
    row.vault = model.activeVault
    row.path = path
  }

  final class Row: NSView {
    weak var model: Workspace?
    weak var vault: OpenVault?
    var path = ""
    private var press: NSEvent?
    private var dragSource: FolderDragSource?

    func cancelPress() { press = nil }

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

    override func mouseDown(with event: NSEvent) {
      press = event
    }

    override func mouseUp(with event: NSEvent) {
      guard let press else { return }
      self.press = nil
      guard let model, vault === model.activeVault,
        bounds.contains(convert(event.locationInWindow, from: nil))
      else { return }
      model.clickInList(path, modifiers: press.modifierFlags)
    }

    override func mouseDragged(with event: NSEvent) {
      guard let press, let vault, let model, !model.switching, model.activeVault === vault else {
        return
      }
      let point = event.locationInWindow
      guard hypot(point.x - press.locationInWindow.x, point.y - press.locationInWindow.y) >= 4
      else { return }
      self.press = nil
      let files = model.selectedDocuments(clicked: path)
      guard let first = files.first else { return }
      let source = FolderDragSource(model: model, item: vault, path: path, files: files)
      let splitPath =
        files.count == 1 && first.path == path
          && path.vaultFileKind == .markdown ? path : nil
      model.draggingNote = splitPath
      source.onEnd = { [weak self, weak model] in
        self?.dragSource = nil
        if model?.draggingNote == splitPath { model?.draggingNote = nil }
      }
      dragSource = source
      let payload = NSPasteboardItem()
      payload.setString(UUID().uuidString, forType: FolderDragSource.pasteboardType)
      let item = NSDraggingItem(pasteboardWriter: payload)
      let label =
        files.count == 1
        ? first.title : L("Selected: \(files.count.formatted(.number.locale(Language.locale)))")
      let image = Self.preview(
        label, symbol: files.count == 1 ? path.documentSymbol : "doc.on.doc",
        tint: model.preferences.accent,
        font: model.preferences.interfaceFont.font(13, weight: .medium))
      let center = convert(point, from: nil)
      item.setDraggingFrame(
        NSRect(
          x: center.x - 19, y: center.y - image.size.height / 2, width: image.size.width,
          height: image.size.height), contents: image)
      beginDraggingSession(with: [item], event: event, source: source)
    }

    private static func preview(
      _ title: String, symbol: String, tint: NSColor, font: NSFont
    ) -> NSImage {
      let paragraph = NSMutableParagraphStyle()
      paragraph.lineBreakMode = .byTruncatingMiddle
      let attributes: [NSAttributedString.Key: Any] = [
        .font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph,
      ]
      let textHeight = font.naturalLineHeight + 2
      let width = ceil((title as NSString).size(withAttributes: attributes).width)
      let image = NSImage(size: NSSize(width: min(248, width + 51), height: 34))
      image.lockFocus()
      defer { image.unlockFocus() }
      let rect = NSRect(origin: .zero, size: image.size)
      let plate = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 9, yRadius: 9)
      NSColor.windowBackgroundColor.setFill()
      plate.fill()
      tint.withAlphaComponent(0.4).setStroke()
      plate.stroke()
      let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium).applying(
        .init(paletteColors: [tint]))
      NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(
        config)?
        .draw(in: NSRect(x: 10, y: 9, width: 16, height: 16))
      (title as NSString).draw(
        in: NSRect(
          x: 34, y: (34 - textHeight) / 2, width: image.size.width - 45, height: textHeight),
        withAttributes: attributes)
      return image
    }
  }
}
