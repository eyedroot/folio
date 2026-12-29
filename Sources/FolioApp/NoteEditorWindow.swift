import AppKit
import FolioCore
import FolioStrings
import SwiftUI

@MainActor final class NoteEditorWindow: NSObject, NSWindowDelegate {
  let model: Workspace
  let window: NSWindow
  private weak var origin: Workspace?
  private let originTab: UUID?
  private var closing = false

  init(model: Workspace, origin: Workspace? = nil) {
    self.model = model
    self.origin = origin
    originTab = origin?.currentTab.id
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 780, height: 680),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    super.init()
    window.title = model.windowTitle
    window.isReleasedWhenClosed = false
    window.tabbingMode = .disallowed
    window.contentMinSize = NSSize(width: 460, height: 360)
    window.delegate = self
    model.mainWindow = window
    window.contentView = NSHostingView(
      rootView: Localized(model.preferences) {
        DocumentColumn(model: model, showsLibraryTools: false, windowInset: 0)
          .background(Color(nsColor: .textBackgroundColor))
          .tint(model.preferences.tint)
          .shortcutTips()
          .modifier(AuxiliaryPresentation(model: model))
          .onChange(of: model.windowTitle) { _, title in
            model.mainWindow?.title = title
          }
      })
    window.center()
    if let previous = model.libraryOwner?.noteWindows.last?.window {
      window.cascadeTopLeft(from: NSPoint(x: previous.frame.minX, y: previous.frame.maxY))
    }
  }

  private var libraryScreen: NSScreen? { model.libraryOwner?.mainWindow?.screen }

  func present(near point: NSPoint? = nil) {
    if model.isolated {
      if let screen = libraryScreen {
        window.setFrameOrigin(
          NSPoint(
            x: screen.visibleFrame.midX - window.frame.width / 2,
            y: screen.visibleFrame.midY - window.frame.height / 2))
      }
      window.orderBack(nil)
    } else {
      if let point, let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) {
        let area = screen.visibleFrame
        var frame = window.frame
        frame.size.width = min(area.width, frame.width)
        frame.size.height = min(area.height, frame.height)
        frame.origin.x = max(area.minX, min(point.x - 90, area.maxX - frame.width))
        frame.origin.y = max(area.minY, min(point.y + 16, area.maxY) - frame.height)
        window.setFrame(frame, display: false)
      }
      window.makeKeyAndOrderFront(nil)
    }
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    guard !closing, !model.switching, model.libraryOwner?.switching != true else { return false }
    closing = true
    Task {
      defer { closing = false }
      guard await model.leaveDocument(), model.session?.dirty != true else { return }
      let path = model.current
      let owner = model.libraryOwner
      let item = model.activeVault
      owner?.noteWindows.removeAll { $0 === self }
      finishClosing()
      if let origin, let path, origin.activeVault === item, origin.current == nil,
        origin.session?.isOpen == false, origin.currentTab.id == originTab
      {
        await origin.select(path, opening: .folio)
      }
    }
    return false
  }

  func finishClosing() {
    window.delegate = nil
    window.contentView = nil
    window.close()
    model.tearDown()
  }
}

extension Workspace {
  fileprivate var windowTitle: String {
    guard let current else { return L("New Note") }
    return rows.all[current]?.title ?? current.noteStem
  }

  var auxiliaryEditors: [Workspace] {
    [rightPane].compactMap { $0 } + noteWindows.map(\.model)
  }

  func blocksOpenEditor(_ paths: [String]) -> Bool {
    guard
      openingAuxiliary
        || auxiliaryEditors.contains(where: { pane in
          if pane.switching || pane.changingTabs { return true }
          guard let path = pane.current ?? pane.session?.folder else { return false }
          return paths.contains { path == $0 || path.hasPrefix($0 + "/") }
        })
    else { return false }
    notice = L("Close the note in the other window or pane first.")
    return true
  }

  func leaveAllDocuments() async -> Bool {
    guard !openingAuxiliary, !changingTabs else { return false }
    for pane in auxiliaryEditors {
      guard !pane.switching, !pane.changingTabs, await pane.leaveDocument() else {
        pane.focusPane()
        if !isolated { pane.mainWindow?.makeKeyAndOrderFront(nil) }
        return false
      }
    }
    guard await leaveDocument() else { return false }
    return readyToDetach
  }

  var hasPendingEdits: Bool {
    session?.dirty == true || session?.saving == true
      || spreadsheet?.dirty == true || spreadsheet?.saving == true
      || editor.isComposing || visual?.controller.isComposing == true
  }

  var readyToDetach: Bool {
    !hasPendingEdits && !auxiliaryEditors.contains(where: \.hasPendingEdits)
  }

  func openNoteWindow(_ path: String) async {
    guard libraryOwner == nil, let item = activeVault, !switching, !openingAuxiliary,
      !changingTabs, !openingListItem, path.vaultFileKind == .markdown
    else { return }
    if let existing = noteWindows.first(where: { $0.model.current == path }) {
      existing.present()
      return
    }
    openingAuxiliary = true
    defer { openingAuxiliary = false }
    let origin = [self, rightPane].compactMap { $0 }.first { $0.current == path }
    if let origin {
      guard origin.canChangeTabs, await origin.leaveDocument() else { return }
    }
    let target = origin?.current ?? path
    let pane = makeAuxiliary(item: item, window: true)
    await pane.select(target, opening: .folio)
    guard activeVault === item, pane.current == target else {
      notice = pane.notice ?? L("The note cannot be opened. Choose the file or folder again.")
      return
    }
    if let origin {
      guard origin.current == target, !origin.switching, origin.session?.dirty == false,
        origin.session?.saving == false, !origin.editor.isComposing,
        origin.visual?.controller.isComposing != true
      else { return }
      origin.clearDocument()
    }
    let window = NoteEditorWindow(model: pane, origin: origin)
    noteWindows.append(window)
    window.present()
  }

  func recoverAdditionalDrafts(in item: OpenVault) async {
    let directory = support.appending(path: "Recovery")
    do {
      let ids = try await Task.detached { [vault = item.vault] in
        try NoteSession.additionalDraftIDs(vault: vault, recoveryDirectory: directory)
      }.value
      for id in ids {
        guard activeVault === item else { return }
        let pane = makeAuxiliary(item: item, window: true, draftID: id)
        do {
          guard try await pane.session?.recoverIfNeeded() == true else { continue }
          pane.setMode(.source)
          let window = NoteEditorWindow(model: pane)
          noteWindows.append(window)
          window.present()
          pane.showComparison = true
        } catch { notice = message(for: error) }
      }
    } catch { notice = message(for: error) }
  }
}

struct AuxiliaryPresentation: ViewModifier {
  @Bindable var model: Workspace

  func body(content: Content) -> some View {
    content
      .overlay {
        if let gallery = model.gallery { ImageGalleryView(model: model, gallery: gallery) }
      }
      .overlay(alignment: .bottom) {
        SuccessToastView(toast: model.successToast, enabled: model.preferences.showSuccessMessages)
          .padding(.bottom, ToolbarMetrics.footer + 18)
      }
      .sheet(isPresented: $model.showComparison) { ComparisonView(model: model) }
      .sheet(item: $model.imageInsertion) { ImageInsertionSheet(model: model, insertion: $0) }
      .sheet(item: $model.historyRequest) { request in
        NoteHistoryView(
          model: model, session: request.session, path: request.path, documentID: request.id)
      }
      .alert(
        "Folio",
        isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })
      ) {
        Button(L("OK")) { model.notice = nil }
      } message: {
        Text(model.notice ?? "")
      }
  }
}
