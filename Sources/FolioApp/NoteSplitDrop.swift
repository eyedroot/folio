import AppKit
import FolioCore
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

struct NoteSplitDrop: NSViewRepresentable {
  let model: Workspace
  @Binding var targeted: Bool

  func makeNSView(context: Context) -> DropView {
    let view = DropView()
    view.registerForDraggedTypes([FolderDragSource.pasteboardType])
    view.setAccessibilityElement(false)
    return view
  }

  func updateNSView(_ view: DropView, context: Context) {
    view.model = model
    view.targeted = $targeted
  }

  final class DropView: NSView {
    weak var model: Workspace?
    var targeted: Binding<Bool> = .constant(false)

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
      draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
      let valid = model.map { NoteSplitDropTarget.source(sender, model: $0) != nil } ?? false
      if targeted.wrappedValue != valid { targeted.wrappedValue = valid }
      return valid ? .move : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
      targeted.wrappedValue = false
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
      targeted.wrappedValue = false
      guard let model else { return false }
      return NoteSplitDropTarget.perform(sender, model: model)
    }
  }
}
