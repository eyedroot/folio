import AppKit
import FolioEditor
import FolioStrings
import SwiftUI

struct SheetTabs: View {
  let session: SpreadsheetSession
  let tint: Color
  @State private var renameTarget: String?
  @State private var proposedName = ""
  @State private var deleteTarget: String?

  var body: some View {
    HStack(spacing: 6) {
      ScrollViewReader { proxy in
        ScrollView(.horizontal) {
          HStack(spacing: 4) {
            ForEach(Array(session.sheetNames.enumerated()), id: \.element) { index, name in
              SheetTab(session: session, index: index, name: name, tint: NSColor(tint)) {
                renameTarget = name
                proposedName = name
              } delete: {
                deleteTarget = name
              }
              .fixedSize().id(name)
            }
          }
        }
        .scrollIndicators(.never)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: session.activeSheet) { _, index in
          if session.sheetNames.indices.contains(index) {
            proxy.scrollTo(session.sheetNames[index])
          }
        }
      }
      Button {
        session.addSheet()
      } label: {
        Image(systemName: "plus").interfaceFont(12, weight: .medium)
          .frame(width: 26, height: 24).hitTarget(5)
      }
      .buttonStyle(.plain).foregroundStyle(.secondary)
      .disabled(!session.supportsSheetStructure || session.sheetNames.count >= 256)
      .help(
        session.supportsSheetStructure
          ? L("Add worksheet") : L("Worksheets cannot be added to this file.")
      )
      .accessibilityLabel(L("Add worksheet"))
    }
    .padding(.horizontal, 12).frame(height: 34)
    .alert(
      L("Rename"),
      isPresented: Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } }),
      presenting: renameTarget
    ) { target in
      TextField(L("Worksheet"), text: $proposedName)
      Button(L("Cancel"), role: .cancel) { renameTarget = nil }
      Button(L("Rename")) {
        if let index = session.sheetNames.firstIndex(of: target),
          !session.renameSheet(index, to: proposedName)
        {
          session.notice = L("This part of the Excel file cannot be changed safely.")
        }
        renameTarget = nil
      }
      .disabled(
        session.sheetNames.firstIndex(of: target)
          .map { !session.canRenameSheet($0, to: proposedName) } ?? true)
    } message: { target in
      if let index = session.sheetNames.firstIndex(of: target),
        !session.canRenameSheet(index, to: proposedName)
      {
        Text(L("Enter a valid name."))
      }
    }
    .alert(
      L("Delete"),
      isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }),
      presenting: deleteTarget
    ) { target in
      Button(L("Cancel"), role: .cancel) {}
      Button(L("Delete"), role: .destructive) {
        if let index = session.sheetNames.firstIndex(of: target) { session.deleteSheet(index) }
      }
    } message: { target in
      Text(L("Worksheet \(target)"))
    }
  }
}

private struct SheetTab: NSViewRepresentable {
  let session: SpreadsheetSession
  let index: Int
  let name: String
  let tint: NSColor
  let rename: () -> Void
  let delete: () -> Void

  func makeNSView(context: Context) -> SheetTabControl { SheetTabControl() }

  func updateNSView(_ control: SheetTabControl, context: Context) {
    control.session = session
    control.sheetName = name
    control.tint = tint
    control.interface = context.environment.interfaceFont
    control.selected = index == session.activeSheet
    control.rename = rename
    control.requestDelete = delete
    control.title = name
    control.setAccessibilityLabel(L("Worksheet \(name)"))
    control.toolTip = L("Worksheet \(name)")
    control.invalidateIntrinsicContentSize()
    control.needsDisplay = true
  }
}

@MainActor final class SheetTabControl: NSButton, NSDraggingSource {
  private static let dragType = NSPasteboard.PasteboardType("app.folio.worksheet")
  weak var session: SpreadsheetSession?
  var sheetName = ""
  var tint = NSColor.controlAccentColor
  var selected = false
  var interface = InterfaceFont()
  var rename: (() -> Void)?
  var requestDelete: (() -> Void)?
  private var dropBefore: Bool?

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    isBordered = false
    target = self
    action = #selector(selectSheet)
    registerForDraggedTypes([Self.dragType])
  }

  required init?(coder: NSCoder) { nil }

  override var intrinsicContentSize: NSSize {
    let text = (title as NSString).size(withAttributes: [.font: interface.font(12)])
    return NSSize(width: max(42, ceil(text.width) + 24), height: 24)
  }

  override func draw(_ dirtyRect: NSRect) {
    if selected {
      tint.withAlphaComponent(0.15).setFill()
      NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
    }
    let textFont = interface.font(12, weight: selected ? .semibold : .regular)
    let color = selected ? tint : NSColor.secondaryLabelColor
    let text = NSAttributedString(
      string: title, attributes: [.font: textFont, .foregroundColor: color])
    let textSize = text.size()
    text.draw(
      at: NSPoint(x: (bounds.width - textSize.width) / 2, y: (bounds.height - textSize.height) / 2))
    if let dropBefore {
      tint.setFill()
      NSBezierPath(
        rect: NSRect(
          x: dropBefore ? 0 : bounds.width - 2, y: 2, width: 2, height: bounds.height - 4)
      ).fill()
    }
  }

  override func mouseDown(with event: NSEvent) {
    if event.clickCount > 1 {
      if session?.supportsSheetStructure == true { rename?() }
      return
    }
    guard let window else { return }
    let start = event.locationInWindow
    while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
      if next.type == .leftMouseUp {
        selectSheet()
        return
      }
      guard session?.supportsSheetStructure == true,
        hypot(next.locationInWindow.x - start.x, next.locationInWindow.y - start.y) >= 4
      else { continue }
      let item = NSPasteboardItem()
      item.setString(sheetName, forType: Self.dragType)
      let drag = NSDraggingItem(pasteboardWriter: item)
      let image = NSImage(size: bounds.size)
      if let bitmap = bitmapImageRepForCachingDisplay(in: bounds) {
        cacheDisplay(in: bounds, to: bitmap)
        image.addRepresentation(bitmap)
      }
      drag.setDraggingFrame(bounds, contents: image)
      beginDraggingSession(with: [drag], event: next, source: self)
      return
    }
  }

  @objc private func selectSheet() {
    guard let session, let index = session.sheetNames.firstIndex(of: sheetName) else { return }
    session.useSheet(index)
  }

  override func menu(for event: NSEvent) -> NSMenu? {
    guard let session, let index = session.sheetNames.firstIndex(of: sheetName) else { return nil }
    let menu = NSMenu()
    menu.autoenablesItems = false
    let renameItem = SheetTabMenuItem(L("Rename")) { [weak self] in self?.rename?() }
    renameItem.isEnabled = session.supportsSheetStructure
    menu.addItem(renameItem)
    let left = SheetTabMenuItem(L("Move Left")) { [weak self] in self?.move(by: -1) }
    left.isEnabled = session.supportsSheetStructure && index > 0
    menu.addItem(left)
    let right = SheetTabMenuItem(L("Move Right")) { [weak self] in self?.move(by: 1) }
    right.isEnabled = session.supportsSheetStructure && index + 1 < session.sheetNames.count
    menu.addItem(right)
    menu.addItem(.separator())
    let duplicate = SheetTabMenuItem(L("Duplicate")) { [weak self] in
      guard let self, let session = self.session,
        let index = session.sheetNames.firstIndex(of: sheetName)
      else { return }
      session.duplicateSheet(index)
    }
    duplicate.isEnabled = session.supportsSheetStructure && session.sheetNames.count < 256
    menu.addItem(duplicate)
    let delete = SheetTabMenuItem(L("Delete")) { [weak self] in self?.requestDelete?() }
    delete.isEnabled = session.supportsSheetStructure && session.sheetNames.count > 1
    menu.addItem(delete)
    return menu
  }

  private func move(by offset: Int) {
    guard let session, let index = session.sheetNames.firstIndex(of: sheetName) else { return }
    if !session.moveSheet(from: index, to: index + offset) {
      session.notice = L("This part of the Excel file cannot be changed safely.")
    }
  }

  func draggingSession(
    _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation { context == .withinApplication ? .move : [] }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    draggingUpdated(sender)
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard let source = sender.draggingSource as? SheetTabControl, let session,
      source.session === session, session.supportsSheetStructure,
      session.sheetNames.contains(source.sheetName), session.sheetNames.contains(sheetName)
    else { return [] }
    let before = convert(sender.draggingLocation, from: nil).x < bounds.midX
    dropBefore = before
    needsDisplay = true
    if let event = window?.currentEvent { autoscroll(with: event) }
    return .move
  }

  override func draggingExited(_ sender: NSDraggingInfo?) {
    dropBefore = nil
    needsDisplay = true
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    defer {
      dropBefore = nil
      needsDisplay = true
    }
    guard let source = sender.draggingSource as? SheetTabControl, let session,
      source.session === session, let before = dropBefore,
      let sourceIndex = session.sheetNames.firstIndex(of: source.sheetName),
      let targetIndex = session.sheetNames.firstIndex(of: sheetName)
    else { return false }
    guard
      let destination = Self.destination(
        source: sourceIndex, target: targetIndex, before: before, count: session.sheetNames.count)
    else { return false }
    guard session.moveSheet(from: sourceIndex, to: destination) else {
      session.notice = L("This part of the Excel file cannot be changed safely.")
      return false
    }
    return true
  }

  static func destination(source: Int, target: Int, before: Bool, count: Int) -> Int? {
    guard (0..<count).contains(source), (0..<count).contains(target) else { return nil }
    let gap = target + (before ? 0 : 1)
    return gap > source ? gap - 1 : gap
  }
}

@MainActor private final class SheetTabMenuItem: NSMenuItem {
  private let handler: () -> Void
  init(_ title: String, action: @escaping () -> Void) {
    handler = action
    super.init(title: title, action: #selector(invoke), keyEquivalent: "")
    target = self
  }
  required init(coder: NSCoder) { fatalError() }
  @objc private func invoke() { if isEnabled { handler() } }
}
