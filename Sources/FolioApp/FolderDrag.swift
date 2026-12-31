import AppKit
import FolioCore
import SwiftUI

@MainActor final class FolderDragSource: NSObject, NSDraggingSource {
  static let pasteboardType = NSPasteboard.PasteboardType("app.folio.folder-drag")
  let model: Workspace
  let item: OpenVault
  let path: String
  let files: [NoteSummary]
  var onEnd: (() -> Void)?

  init(model: Workspace, item: OpenVault, path: String, files: [NoteSummary] = []) {
    self.files = files
    self.model = model
    self.item = item
    self.path = path
  }

  func draggingSession(
    _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
  ) {
    onEnd?()
  }

  func draggingSession(
    _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    context == .withinApplication ? .move : []
  }
}

@MainActor enum FolderDrop {
  enum Placement { case before, inside, after }

  static func reorder(
    _ source: FolderDragSource, relativeTo target: String, placement: Placement
  ) -> Bool {
    let item = source.item
    let model = source.model
    let parent = (target as NSString).deletingLastPathComponent
    guard model.pendingFolder == nil, source.files.isEmpty, placement != .inside,
      source.path != target, (source.path as NSString).deletingLastPathComponent == parent
    else { return false }
    var siblings = model.folderTreeRows.compactMap { row -> String? in
      guard row.vaultID == item.id, !row.path.isEmpty,
        (row.path as NSString).deletingLastPathComponent == parent
      else { return nil }
      return row.path
    }
    guard let start = siblings.firstIndex(of: source.path) else { return false }
    let path = siblings.remove(at: start)
    guard let index = siblings.firstIndex(of: target) else { return false }
    let insertion = placement == .before ? index : index + 1
    guard insertion != start else { return true }
    siblings.insert(path, at: insertion)
    item.settings.folderOrder[parent] = siblings
    item.persist(in: model.preferences.defaults)
    return true
  }

  static func acceptsEdge(source: String, target: String) -> Bool {
    let source = source.precomposedStringWithCanonicalMapping
    let target = target.precomposedStringWithCanonicalMapping
    let parent = (target as NSString).deletingLastPathComponent
    guard !source.isEmpty, source != target, !target.hasPrefix(source + "/") else { return false }
    return (source as NSString).deletingLastPathComponent == parent
      || accepts(source: source, destination: parent)
  }

  static func dropEdge(
    _ source: FolderDragSource, relativeTo target: String, placement: Placement
  ) -> Bool {
    guard source.files.isEmpty, placement != .inside,
      acceptsEdge(source: source.path, target: target)
    else { return false }
    let parent = (target as NSString).deletingLastPathComponent
    if (source.path as NSString).deletingLastPathComponent == parent {
      return reorder(source, relativeTo: target, placement: placement)
    }
    let name = (source.path as NSString).lastPathComponent
    let destination = parent.isEmpty ? name : parent + "/" + name
    Task {
      await source.model.relocate(
        in: source.item, source: source.path, destination: destination,
        relativeTo: target, placement: placement)
    }
    return true
  }

  static func accepts(source: String, destination: String) -> Bool {
    let source = source.precomposedStringWithCanonicalMapping
    let destination = destination.precomposedStringWithCanonicalMapping
    guard !source.isEmpty, source != destination, !destination.hasPrefix(source + "/") else {
      return false
    }
    return (source as NSString).deletingLastPathComponent != destination
  }

  static func source(
    _ sender: NSDraggingInfo, model: Workspace, item: OpenVault, destination: String
  ) -> FolderDragSource? {
    guard let source = dragSource(sender, model: model, item: item) else { return nil }
    if source.files.isEmpty {
      return accepts(source: source.path, destination: destination) ? source : nil
    }
    guard item === model.activeVault,
      source.files.contains(where: { $0.folder != destination })
    else { return nil }
    return source
  }

  static func dragSource(
    _ sender: NSDraggingInfo, model: Workspace, item: OpenVault
  ) -> FolderDragSource? {
    guard !model.switching, model.pendingFolder == nil,
      let source = sender.draggingSource as? FolderDragSource,
      source.model === model, source.item === item
    else { return nil }
    return source
  }

  static func perform(
    _ sender: NSDraggingInfo, model: Workspace, item: OpenVault, destination: String
  ) -> Bool {
    guard let source = source(sender, model: model, item: item, destination: destination) else {
      return false
    }
    let path = source.path
    let files = source.files
    Task {
      if files.isEmpty {
        await model.moveItem(in: item, path: path, toFolder: destination)
      } else {
        await model.changeDocuments(files, in: item, movingTo: destination)
      }
    }
    return true
  }
}

private struct FolderDropTarget<Content: View>: NSViewRepresentable {
  let content: Content
  let model: Workspace
  let item: OpenVault
  let path: String
  let rootHighlight: Binding<Bool>?

  func makeNSView(context: Context) -> FolderDropHostingView<Content> {
    FolderDropHostingView(rootView: content)
  }

  func updateNSView(_ view: FolderDropHostingView<Content>, context: Context) {
    view.rootView = content
    view.model = model
    view.item = item
    view.path = path
    view.rootHighlight = rootHighlight
  }
}

private final class FolderDropHostingView<Content: View>: NSHostingView<Content> {
  weak var model: Workspace?
  weak var item: OpenVault?
  var path = ""
  var rootHighlight: Binding<Bool>?
  private var dropHighlighted = false {
    didSet {
      if oldValue != dropHighlighted { rootHighlight?.wrappedValue = dropHighlighted }
    }
  }

  required init(rootView: Content) {
    super.init(rootView: rootView)
    registerForDraggedTypes([FolderDragSource.pasteboardType])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    draggingUpdated(sender)
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    let source =
      model.flatMap { model in
        item.flatMap { FolderDrop.source(sender, model: model, item: $0, destination: path) }
      }
    let valid = source != nil && (rootHighlight == nil || source?.files.isEmpty == true)
    dropHighlighted = valid
    needsDisplay = true
    return valid ? .move : []
  }

  override func draggingExited(_ sender: NSDraggingInfo?) {
    dropHighlighted = false
    needsDisplay = true
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    dropHighlighted = false
    needsDisplay = true
    guard let model, let item,
      rootHighlight == nil || (sender.draggingSource as? FolderDragSource)?.files.isEmpty == true
    else { return false }
    return FolderDrop.perform(sender, model: model, item: item, destination: path)
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    if dropHighlighted, rootHighlight == nil {
      (model?.preferences.accent ?? .controlAccentColor).setStroke()
      NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8).stroke()
    }
  }
}

extension View {
  func folderDropTarget(
    model: Workspace, item: OpenVault, path: String, rootHighlight: Binding<Bool>? = nil
  ) -> some View {
    FolderDropTarget(
      content: interfaceFont(from: model.preferences.interfaceFont), model: model, item: item,
      path: path, rootHighlight: rootHighlight)
  }
}
