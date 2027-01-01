import AppKit
import FolioAgent
import FolioCore
import FolioStrings
import PDFKit
import QuickLookUI
import SwiftUI
import WebKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let preferences: Preferences

  init(preferences: Preferences = Preferences()) {
    self.preferences = preferences
    super.init()
  }
  lazy var workspace = Workspace(preferences: preferences)
  var mainWindow: NSWindow?
  var settingsWindow: NSWindow?
  var eventMonitor: Any?
  private var terminating = false

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    guard sender === mainWindow else { return true }
    NSApp.terminate(nil)
    return false
  }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard !terminating else { return .terminateLater }
    terminating = true
    Task {
      let ready = await workspace.leaveAllDocuments()
      if ready {
        workspace.tearDown()
      } else if !workspace.noteWindows.contains(where: { $0.model.showComparison }) {
        mainWindow?.makeKeyAndOrderFront(nil)
      }
      terminating = false
      sender.reply(toApplicationShouldTerminate: ready)
    }
    return .terminateLater
  }

  func applicationDidBecomeActive(_ notification: Notification) { workspace.refreshOnActivation() }

  @objc private func didWake(_ notification: Notification) {
    workspace.refreshAfterWake()
  }
}

extension AppDelegate: NSMenuItemValidation {
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(didWake(_:)), name: NSWorkspace.didWakeNotification, object: nil)
    preferences.observeAppearance { NSApp.appearance = $0 }
    let size = NSSize(width: 1260, height: 820)
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: size),
      styleMask: [.closable, .titled, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    mainWindow = window
    workspace.mainWindow = window
    window.tabbingMode = .disallowed
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.title = "Folio"
    window.isMovableByWindowBackground = true
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.contentMinSize = NSSize(width: 840, height: 540)
    window.contentView = LibraryView.hostingView(for: workspace)
    window.center()
    let saved = UserDefaults.standard.string(forKey: "NSWindow Frame FolioMainWindow")
    window.setFrameAutosaveName("FolioMainWindow")
    if let saved, let frame = savedFrame(saved, screens: NSScreen.screens.map(\.visibleFrame)) {
      window.setFrame(frame, display: false)
    }
    preferences.shortcutsChanged = { [weak self] in self?.buildMenu() }
    preferences.languageChanged = { [weak self] in
      guard let self else { return }
      buildMenu()
      settingsWindow?.title = L("Folio Settings")
      workspace.refresh()
    }
    workspace.openSettings = { [weak self] in self?.openSettings() }
    workspace.updates.start()
    buildMenu()
    eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) {
      [weak self] event in
      guard let self else { return event }
      return self.monitor(event)
    }
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    Task { await workspace.restore() }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    mainWindow?.makeKeyAndOrderFront(nil)
    return true
  }

  private func openSettings() {
    if let settingsWindow {
      settingsWindow.makeKeyAndOrderFront(nil)
      return
    }
    let window = SettingsWindow(model: workspace)
    settingsWindow = window
    window.delegate = self
    window.makeKeyAndOrderFront(nil)
  }

  func windowWillClose(_ notification: Notification) {
    if let window = notification.object as? NSWindow, window === settingsWindow {
      preferences.recording = nil
      preferences.shortcutError = nil
      preferences.defaults.set(NSStringFromSize(window.frame.size), forKey: SettingsWindow.sizeKey)
      settingsWindow = nil
    }
  }

  private func activeEditor(in window: NSWindow?) -> Workspace? {
    guard let window else { return nil }
    if window === mainWindow { return workspace.focusedPane }
    return workspace.noteWindows.first { $0.window === window }?.model
  }

  private func target(for action: FolioAction, in window: NSWindow? = NSApp.keyWindow) -> Workspace
  {
    if action.editorAction != nil || action.tabIndex != nil
      || [
        .save, .history, .preview, .source, .pin, .newTab, .back, .forward,
        .absoluteReference, .cellFormat, .pdfZoomIn, .pdfZoomOut,
      ].contains(action)
    {
      return activeEditor(in: window) ?? workspace
    }
    return workspace
  }

  func monitor(_ event: NSEvent) -> NSEvent? {
    if event.type == .leftMouseDown {
      if event.window === mainWindow, let right = workspace.rightPane {
        for pane in [workspace, right] {
          if let region = pane.paneRegion,
            region.bounds.contains(region.convert(event.locationInWindow, from: nil))
          {
            pane.focusPane()
            break
          }
        }
      }
      return event
    }
    if event.window === mainWindow, workspace.draggingTab != nil {
      if event.keyCode == 53 { workspace.draggingTab = nil }
      return nil
    }
    if let settingsWindow, event.window === settingsWindow {
      if let action = preferences.recording {
        if event.keyCode == 53 {
          preferences.recording = nil
          preferences.shortcutError = nil
        } else if let key = Shortcut(event: event) {
          preferences.assign(key, to: action)
        } else {
          preferences.shortcutError = L(
            "Press a modifier key together with a letter, number or symbol.")
        }
        return nil
      }
      if event.keyCode == 53 {
        settingsWindow.close()
        return nil
      }
    }
    guard let active = activeEditor(in: event.window), event.window?.attachedSheet == nil,
      NSApp.modalWindow == nil
    else { return event }
    if !active.isNoteWindow, workspace.handleListCommand(event) { return nil }
    if let visual = active.visual, workspace.search == nil,
      event.keyCode == 6, event.modifierFlags.contains(.command),
      event.modifierFlags.intersection([.control, .option]).isEmpty,
      !visual.controller.isComposing, !visual.showLink
    {
      if event.modifierFlags.contains(.shift) { visual.undo.redo() } else { visual.undo.undo() }
      return nil
    }
    if active.gallery != nil {
      switch event.keyCode {
      case 53, 49: active.gallery = nil
      case 123: active.gallery?.move(-1)
      case 124: active.gallery?.move(1)
      default: return event.modifierFlags.contains(.command) ? event : nil
      }
      return nil
    }
    if !active.isNoteWindow, workspace.search != nil {
      if event.keyCode == 53, (event.window?.firstResponder as? NSTextView)?.hasMarkedText() != true
      {
        workspace.search = nil
        active.editor.focus()
        return nil
      }
      return event
    }
    if event.keyCode == 118,
      event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]),
      active.spreadsheet?.grid?.toggleReferenceLock() == true
    {
      return nil
    }
    if !active.isNoteWindow, event.keyCode == 53, workspace.exitFocusModeIfPossible() { return nil }
    if !active.isNoteWindow, let delta = listMove(event) {
      workspace.moveListSelection(delta, extending: event.modifierFlags.contains(.shift))
      return nil
    }
    guard let key = Shortcut(event: event),
      let action = preferences.action(
        for: key, formatting: selectsFormattable, spreadsheet: active.spreadsheet != nil,
        tabNavigation: active.usesTabShortcuts)
    else { return event }
    guard enabled(action, in: event.window) else {
      return action.tabIndex == nil ? event : nil
    }
    if [.pdfZoomIn, .pdfZoomOut].contains(action),
      (event.window?.firstResponder as? NSTextView)?.hasMarkedText() == true
    {
      return event
    }
    if !event.isARepeat { target(for: action, in: event.window).perform(action) }
    return nil
  }

  private var selectsFormattable: Bool {
    if let sheet = activeEditor(in: NSApp.keyWindow)?.spreadsheet {
      return sheet.supportsFormatting
    }
    guard let text = NSApp.keyWindow?.firstResponder as? NSTextView, text.isEditable else {
      return false
    }
    return text.selectedRange().length > 0
  }

  private func listMove(_ event: NSEvent) -> Int? {
    guard event.modifierFlags.isDisjoint(with: [.command, .option, .control]),
      !event.modifierFlags.contains(.shift) || workspace.listAcceptsCommands,
      event.keyCode == 125 || event.keyCode == 126, workspace.session != nil,
      !workspace.focusMode, leavesArrowsToList(mainWindow?.firstResponder)
    else { return nil }
    return event.keyCode == 125 ? 1 : -1
  }

  private func enabled(_ action: FolioAction, in window: NSWindow? = NSApp.keyWindow) -> Bool {
    if action == .preferences { return true }
    guard let active = activeEditor(in: window), active.gallery == nil,
      active.isNoteWindow || workspace.search == nil, window?.attachedSheet == nil
    else { return false }
    if active.isNoteWindow && action.editorAction == nil
      && ![.save, .history, .source, .pdfZoomIn, .pdfZoomOut, .cellFormat, .absoluteReference]
        .contains(action)
    {
      return false
    }
    if action == .back || action == .forward {
      return active.canNavigateHistory && (action == .back ? active.canGoBack : active.canGoForward)
    }
    if action == .newTab { return active.canChangeTabs }
    if let index = action.tabIndex {
      return active.usesTabShortcuts && active.tabs.indices.contains(index) && active.canChangeTabs
        && !active.library.openingAuxiliary
    }
    let workspace = target(for: action, in: window)
    if [.openNote, .openVault, .newVault, .newNote, .newWorkbook].contains(action) {
      return !workspace.switching
    }
    guard workspace.session != nil else { return false }
    if [.pdfZoomIn, .pdfZoomOut].contains(action) {
      return workspace.pdf?.canZoom == true && !workspace.switching
        && (window?.firstResponder as? NSTextView)?.hasMarkedText() != true
    }
    if action == .absoluteReference {
      return !workspace.switching && workspace.spreadsheet?.grid?.canToggleReferenceLock == true
    }
    if action == .cellFormat {
      return !workspace.switching && workspace.spreadsheet?.supportsFormatting == true
        && (window?.firstResponder as? NSTextView)?.hasMarkedText() != true
    }
    if action == .history {
      return workspace.current != nil && workspace.page == nil && workspace.preview == nil
        && !workspace.switching
    }
    if workspace.preview?.json != nil, [.find, .next, .previous].contains(action) {
      return !workspace.switching
    }
    if let reader = workspace.pdf, [.find, .next, .previous].contains(action) {
      return !reader.locked && !workspace.switching
    }
    if action == .trash { return workspace.canTrashSelection }
    if action == .pin { return workspace.current != nil }
    if let sheet = workspace.spreadsheet {
      if action == .save { return !workspace.switching }
      if action == .bold || action == .italic {
        return sheet.supportsFormatting && sheet.selectedDrawingID == nil
          && sheet.grid?.activeText?.hasMarkedText() != true
      }
    }
    if action.editorAction != nil || [.save, .preview, .source].contains(action) {
      return workspace.session?.isOpen == true
    }
    return true
  }

  @objc private func checkForUpdates() { workspace.updates.check() }

  @objc private func execute(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String, let action = FolioAction(rawValue: id)
    else { return }
    target(for: action).perform(action)
  }

  @objc private func closeDocument(_ sender: NSMenuItem) {
    if let pane = activeEditor(in: NSApp.keyWindow), pane.showsTabs {
      let id = pane.currentTab.id
      Task { await pane.closeTab(id) }
    } else {
      NSApp.keyWindow?.performClose(sender)
    }
  }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    if menuItem.action == #selector(closeDocument(_:)) {
      let pane = activeEditor(in: NSApp.keyWindow)
      menuItem.title = pane?.showsTabs == true ? L("Close Tab") : L("Close Window")
      return NSApp.keyWindow?.attachedSheet == nil
        && NSApp.keyWindow?.styleMask.contains(.closable) == true
    }
    if let id = menuItem.representedObject as? String, let action = FolioAction(rawValue: id) {
      let key = preferences.activeShortcut(
        action, tabNavigation: activeEditor(in: NSApp.keyWindow)?.usesTabShortcuts == true)
      let equivalent = key?.key ?? ""
      let modifiers = key?.modifiers ?? []
      if menuItem.keyEquivalent != equivalent || menuItem.keyEquivalentModifierMask != modifiers {
        menuItem.keyEquivalent = equivalent
        menuItem.keyEquivalentModifierMask = modifiers
      }
      if action == .pin, let path = target(for: action).current {
        menuItem.title = workspace.pinTitle(path)
      }
      if action == .trash {
        menuItem.title = workspace.trashTitle(count: workspace.listSelectionCount)
      }
      return enabled(action)
    }
    return true
  }

  private func buildMenu() {
    let bar = NSMenu()
    func menu(_ name: String) -> NSMenu {
      let item = bar.addItem(withTitle: name, action: nil, keyEquivalent: "")
      let submenu = NSMenu(title: name)
      item.submenu = submenu
      return submenu
    }
    func add(_ menu: NSMenu, _ actions: [FolioAction]) {
      for action in actions {
        let key = preferences.shortcut(action)
        let item = menu.addItem(
          withTitle: action.title, action: #selector(execute(_:)), keyEquivalent: key.key)
        item.keyEquivalentModifierMask = key.modifiers
        item.target = self
        item.representedObject = action.rawValue
      }
    }
    let app = menu("Folio")
    app.addItem(
      withTitle: L("About Folio"),
      action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
      keyEquivalent: "")
    if workspace.updates.isActive {
      app.addItem(
        withTitle: L("Check for Updates…"), action: #selector(checkForUpdates), keyEquivalent: ""
      ).target = self
    }
    app.addItem(.separator())
    add(app, [.preferences])
    app.addItem(.separator())
    app.addItem(
      withTitle: L("Hide Folio"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    app.addItem(
      withTitle: L("Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)),
      keyEquivalent: "h"
    )
    .keyEquivalentModifierMask = [.command, .option]
    app.addItem(
      withTitle: L("Show All"), action: #selector(NSApplication.unhideAllApplications(_:)),
      keyEquivalent: "")
    app.addItem(.separator())
    app.addItem(
      withTitle: L("Quit Folio"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
    )
    let file = menu(L("File"))
    add(
      file,
      [.newNote, .newTab, .newWorkbook, .newVault, .openVault, .openNote, .save, .history, .pin])
    file.addItem(.separator())
    add(file, [.trash])
    file.addItem(.separator())
    file.addItem(
      withTitle: L("Close Window"), action: #selector(closeDocument(_:)), keyEquivalent: "w"
    ).target = self
    let edit = menu(L("Edit"))
    edit.delegate = self
    edit.addItem(withTitle: L("Undo"), action: Selector(("undo:")), keyEquivalent: "z").tag = 1
    edit.addItem(withTitle: L("Redo"), action: Selector(("redo:")), keyEquivalent: "z")
      .keyEquivalentModifierMask = [.shift, .command]
    edit.addItem(.separator())
    edit.addItem(withTitle: L("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: L("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(
      withTitle: L("Paste and Match Style"), action: #selector(NSTextView.pasteAsPlainText(_:)),
      keyEquivalent: "v"
    )
    .keyEquivalentModifierMask = [.option, .shift, .command]
    edit.addItem(
      withTitle: L("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"
    ).tag = 2
    edit.addItem(.separator())
    add(edit, [.find, .next, .previous])
    let format = menu(L("Format"))
    add(format, [.bold, .italic, .strike, .highlight, .link, .checkbox, .indent, .outdent])
    format.addItem(.separator())
    add(format, [.paragraph, .h1, .h2, .h3, .h4, .h5, .h6])
    format.addItem(.separator())
    add(format, [.cellFormat, .absoluteReference])
    let view = menu(L("View"))
    add(
      view,
      [
        .back, .forward, .quick, .recent, .vaultSearch, .folderSearch, .folders, .focus, .preview,
        .source,
      ])
    let tabsItem = view.addItem(withTitle: L("Tabs"), action: nil, keyEquivalent: "")
    let tabsMenu = NSMenu(title: L("Tabs"))
    tabsItem.submenu = tabsMenu
    add(tabsMenu, FolioAction.numberedTabs)
    view.addItem(.separator())
    add(view, [.pdfZoomIn, .pdfZoomOut])
    view.addItem(.separator())
    view.addItem(
      withTitle: L("Full Screen"), action: #selector(NSWindow.toggleFullScreen(_:)),
      keyEquivalent: "f"
    )
    .keyEquivalentModifierMask = [.control, .command]
    let window = menu(L("Window"))
    window.addItem(
      withTitle: L("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)),
      keyEquivalent: "m")
    window.addItem(
      withTitle: L("Zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
    NSApp.windowsMenu = window
    NSApp.mainMenu = bar
  }
}

extension AppDelegate: NSMenuDelegate {
  func menuNeedsUpdate(_ menu: NSMenu) {
    let inList = NSApp.keyWindow === mainWindow && workspace.listAcceptsCommands
    if let undo = menu.item(withTag: 1) {
      let batch = inList ? workspace.activeVault?.latestUndo : nil
      undo.title = batch?.title ?? L("Undo")
      undo.action = batch == nil ? Selector(("undo:")) : #selector(undoDocuments)
      undo.target = batch == nil ? nil : self
    }
    if let select = menu.item(withTag: 2) {
      select.action = inList ? #selector(selectAllDocuments) : #selector(NSText.selectAll(_:))
      select.target = inList ? self : nil
    }
  }

  @objc private func selectAllDocuments() {
    if workspace.listAcceptsCommands { workspace.selectAllInList() }
  }

  @objc private func undoDocuments() {
    guard workspace.listAcceptsCommands, let item = workspace.activeVault,
      let batch = item.latestUndo
    else { return }
    Task { await workspace.undoMove(in: item, id: batch.id) }
  }
}

// Editors, the spreadsheet grid and web pages use the arrow keys themselves.
@MainActor func leavesArrowsToList(_ responder: NSResponder?) -> Bool {
  guard let view = responder as? NSView else { return true }
  if view is JSONTextView { return false }
  if let text = view as? NSTextView { return !text.isEditable }
  var ancestor: NSView? = view
  while let current = ancestor {
    if current is SheetGridContainer || current is WKWebView || current is PDFView
      || current is PDFThumbnailView || current is QLPreviewView || current is NSTableView
    {
      return false
    }
    ancestor = current.superview
  }
  return !(view is NSControl) || view is NSButton
}

// AppKit rescales a saved frame onto the main display even while its own display is connected.
func savedFrame(_ descriptor: String, screens: [NSRect]) -> NSRect? {
  let numbers = descriptor.split(separator: " ").prefix(4).compactMap { Double($0) }
  guard numbers.count == 4, numbers[2] > 0, numbers[3] > 0 else { return nil }
  let frame = NSRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
  return screens.contains { $0.insetBy(dx: -1, dy: -1).contains(frame) } ? frame : nil
}

/// Text is looked up while a view draws, so a new language draws the window again.
struct Localized<Content: View>: View {
  private let preferences: Preferences
  private let content: () -> Content

  init(_ preferences: Preferences, @ViewBuilder content: @escaping () -> Content) {
    self.preferences = preferences
    self.content = content
  }

  var body: some View {
    content().id(preferences.language).environment(\.locale, Language.locale)
      .interfaceFont(from: preferences.interfaceFont)
      .environment(\.noteTypography, preferences.typography)
  }
}

@MainActor final class SettingsWindow: NSWindow {
  static let sizeKey = "settingsSize"
  init(model: Workspace, installer: AgentInstaller = AgentInstaller()) {
    let saved = NSSizeFromString(model.preferences.defaults.string(forKey: Self.sizeKey) ?? "")
    let smallest = NSSize(width: 720, height: 500)
    let size =
      saved.width >= smallest.width && saved.height >= smallest.height
      ? saved : NSSize(width: 860, height: 660)
    let frame = NSRect(origin: .zero, size: size)
    super.init(
      contentRect: frame, styleMask: [.closable, .titled, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    title = L("Folio Settings")
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    isReleasedWhenClosed = false
    let hosting = NSHostingView(
      rootView: Localized(model.preferences) { SettingsView(model: model, installer: installer) })
    hosting.sizingOptions = []
    hosting.safeAreaRegions = []
    contentView = hosting
    contentMinSize = smallest
    setFrame(frame, display: false)
    if let owner = model.mainWindow, let area = owner.screen?.visibleFrame {
      let x = owner.frame.midX - frame.width / 2
      let y = owner.frame.midY - frame.height / 2
      setFrameOrigin(
        NSPoint(
          x: max(area.minX, min(x, area.maxX - frame.width)),
          y: max(area.minY, min(y, area.maxY - frame.height))))
    } else {
      center()
    }
  }
}
