import AppKit
import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

@MainActor enum NoteSplitDropTarget {
  static func source(_ sender: NSDraggingInfo, model: Workspace) -> FolderDragSource? {
    guard !model.switching, !model.openingAuxiliary,
      model.mainWindow === sender.draggingDestinationWindow,
      let source = sender.draggingSource as? FolderDragSource,
      source.model === model, source.item === model.activeVault,
      source.files.count == 1, source.files[0].path == source.path,
      source.path.vaultFileKind == .markdown,
      model.draggingNote == source.path
    else { return nil }
    return source
  }

  static func perform(_ sender: NSDraggingInfo, model: Workspace) -> Bool {
    guard let source = source(sender, model: model) else { return false }
    let path = source.path
    let item = source.item
    Task {
      guard model.activeVault === item else { return }
      await model.openOnRight(path)
    }
    return true
  }
}

struct NoteSplitDrop: View {
  let model: Workspace

  var body: some View {
    GeometryReader { geometry in
      if model.draggingNote != nil {
        HStack(spacing: 0) {
          Spacer(minLength: 0)
          Target(model: model)
            .frame(width: min(geometry.size.width * 0.35, 240))
        }
      }
    }
    .allowsHitTesting(model.draggingNote != nil)
  }

  private struct Target: NSViewRepresentable {
    let model: Workspace

    func makeNSView(context: Context) -> DropView {
      let view = DropView()
      view.registerForDraggedTypes([FolderDragSource.pasteboardType])
      view.setAccessibilityElement(false)
      return view
    }

    func updateNSView(_ view: DropView, context: Context) {
      view.model = model
      view.needsDisplay = true
    }
  }

  final class DropView: NSView {
    weak var model: Workspace?
    private var highlighted = false

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
      draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
      let valid = model.map { NoteSplitDropTarget.source(sender, model: $0) != nil } ?? false
      highlighted = valid
      needsDisplay = true
      return valid ? .move : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
      highlighted = false
      needsDisplay = true
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
      highlighted = false
      needsDisplay = true
      guard let model else { return false }
      return NoteSplitDropTarget.perform(sender, model: model)
    }

    override func draw(_ dirtyRect: NSRect) {
      guard let model else { return }
      let tint = model.preferences.accent
      let rect = bounds.insetBy(dx: 8, dy: 8)
      let shape = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
      tint.withAlphaComponent(highlighted ? 0.15 : 0.07).setFill()
      shape.fill()
      tint.withAlphaComponent(highlighted ? 0.85 : 0.38).setStroke()
      shape.lineWidth = highlighted ? 2 : 1
      shape.stroke()

      let paragraph = NSMutableParagraphStyle()
      paragraph.alignment = .center
      let font = model.preferences.interfaceFont.font(13, weight: .medium)
      let attributes: [NSAttributedString.Key: Any] = [
        .font: font, .foregroundColor: tint, .paragraphStyle: paragraph,
      ]
      let label = L("Drop to Split Right") as NSString
      let labelRect = NSRect(
        x: rect.minX + 12, y: rect.midY - 24, width: max(0, rect.width - 24), height: 48)
      label.draw(
        with: labelRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
        attributes: attributes)
    }
  }
}
