import AppKit
import FolioAgent
import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI
import WebKit
import XCTest

@testable import FolioApp

/// Takes clicks while it stays behind the user's own windows.
private final class BackgroundWindow: NSWindow {
  override var isKeyWindow: Bool { true }
}
private final class ClickableHost<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor final class InteractionTests: XCTestCase {
  private var model: Workspace!
  private var window: NSWindow!
  private var base: URL!
  private var domain = ""

  override func setUp() async throws {
    _ = NSApplication.shared
    domain = "FolioInteraction." + UUID().uuidString
    base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    window = BackgroundWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.titlebarAppearsTransparent = true
  }

  override func tearDown() async throws {
    window.contentView = nil
    window.orderOut(nil)
    model.tearDown()
    UserDefaults(suiteName: domain)?.removePersistentDomain(forName: domain)
    try? FileManager.default.removeItem(at: base)
  }

  private func open(_ files: [(String, Data)], first: String) async throws {
    let root = base.appending(path: "보관함")
    for (index, (path, data)) in files.enumerated() {
      let url = root.appending(path: path)
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(to: url)
      try FileManager.default.setAttributes(
        [.modificationDate: Date().addingTimeInterval(Double(-60 * index))],
        ofItemAtPath: url.path)
    }
    model.mainWindow = window
    let host = ClickableHost(rootView: LibraryView(model: model))
    host.safeAreaRegions = []
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    await model.connect(root, preferred: first)
    for _ in 0..<200 where model.current != first || model.indexing {
      try await Task.sleep(for: .milliseconds(20))
    }
    try await Task.sleep(for: .milliseconds(400))
  }

  private func settle(on path: String) async throws {
    for _ in 0..<150 where model.current != path || model.switching {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertEqual(model.current, path)
  }

  /// Points count from the top left corner of the window.
  private func mouse(
    _ type: NSEvent.EventType, _ x: Double, _ y: Double, count: Int = 1,
    modifiers: NSEvent.ModifierFlags = []
  ) throws {
    let event = try XCTUnwrap(
      NSEvent.mouseEvent(
        with: type, location: NSPoint(x: x, y: window.frame.height - y), modifierFlags: modifiers,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, eventNumber: 0, clickCount: count, pressure: type == .leftMouseUp ? 0 : 1))
    window.sendEvent(event)
  }

  private func click(_ x: Double, _ y: Double) async throws {
    try mouse(.leftMouseDown, x, y)
    try await Task.sleep(for: .milliseconds(40))
    try mouse(.leftMouseUp, x, y)
    try await Task.sleep(for: .milliseconds(250))
  }

  func testCodeScrollEndsAtTheLastCharacterAndShrinksAfterEditing() async throws {
    model.preferences.wrapsCode = false
    model.preferences.showFolders = true
    let repeated = String(repeating: #"{"item":"product","value":3550},"#, count: 7)
    let end = #"{"item":"END","value":34093833}"#
    let long = repeated + end
    let source = "# 코드 너비\n\n```json\n\n" + long + "\n\n" + end + "\n\n```\n"
    try await open([("코드 너비.md", Data(source.utf8))], first: "코드 너비.md")
    let host = try XCTUnwrap(window.contentView)
    func code(_ token: String) throws -> RichNativeView {
      try XCTUnwrap(textViews(host).first { $0.string.contains(token) })
    }
    func checkEnd() throws {
      let field = try code(long)
      let scroll = try XCTUnwrap(field.enclosingScrollView)
      let clip = scroll.contentView
      let target = NSRect(origin: NSPoint(x: 1_000_000, y: 0), size: clip.bounds.size)
      clip.scroll(to: clip.constrainBoundsRect(target).origin)
      scroll.reflectScrolledClipView(clip)
      XCTAssertGreaterThan(clip.bounds.minX, 500)
      let range = (field.string as NSString).range(of: long)
      let visible = field.visibleRect
      let layout = try XCTUnwrap(field.layoutManager)
      let glyph = layout.glyphIndexForCharacter(at: NSMaxRange(range) - 1)
      let box = layout.boundingRect(
        forGlyphRange: NSRange(location: glyph, length: 1),
        in: try XCTUnwrap(field.textContainer))
      let right = box.maxX + field.textContainerOrigin.x
      XCTAssertEqual(visible.maxX, right, accuracy: 5)
    }
    try checkEnd()
    try await capture("CodeBlock-Reading")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(350))
    try checkEnd()
    try await capture("CodeBlock-Editing")
    let field = try code(long)
    XCTAssertTrue(window.makeFirstResponder(field))
    field.insertText(
      "짧은 코드", replacementRange: NSRange(location: 0, length: (field.string as NSString).length))
    try await Task.sleep(for: .milliseconds(450))
    let scroll = try XCTUnwrap(try code("짧은 코드").enclosingScrollView)
    XCTAssertEqual(scroll.contentView.bounds.minX, 0, accuracy: 1)
    XCTAssertEqual(
      try XCTUnwrap(scroll.documentView).bounds.width, scroll.contentView.bounds.width, accuracy: 1)
    try await capture("CodeBlock-Short")
    model.visual?.undo.undo()
    try await Task.sleep(for: .milliseconds(180))
    XCTAssertEqual(model.visual?.document.markdown, source)
    try checkEnd()
  }

  func testToolbarShortcutAppearsAfterHoverAndDisappearsOnExit() async throws {
    model.preferences.showFolders = true
    model.preferences.assign(Shortcut("j", [.command, .shift]), to: .newNote)
    window.acceptsMouseMovedEvents = true
    window.appearance = NSAppearance(named: .aqua)
    try await open([("회의.md", Data("# 회의\n\n준비".utf8))], first: "회의.md")
    let x =
      model.preferences.folderWidth + model.preferences.listWidth
      + ToolbarMetrics.spacing + ToolbarMetrics.button / 2
    func tipInk() throws -> Int {
      let page = try bitmap()
      let scale = CGFloat(page.pixelsWide) / window.frame.width
      var pixels = 0
      for row in Int(53 * scale)..<Int(85 * scale) {
        for col in Int((x - 54) * scale)..<Int((x + 54) * scale) {
          if let color = page.colorAt(x: col, y: row)?.usingColorSpace(.sRGB),
            color.greenComponent < 0.55, color.alphaComponent > 0.5
          {
            pixels += 1
          }
        }
      }
      return pixels
    }
    let host = try XCTUnwrap(window.contentView)
    let point = NSPoint(x: x, y: window.frame.height - ToolbarMetrics.height / 2)
    func trackingView(in view: NSView) -> ShortcutHover.Tracker? {
      if let tracker = view as? ShortcutHover.Tracker,
        tracker.bounds.contains(tracker.convert(point, from: nil))
      {
        return tracker
      }
      for child in view.subviews {
        if let tracker = trackingView(in: child) { return tracker }
      }
      return nil
    }
    let tracker = try XCTUnwrap(trackingView(in: host))
    XCTAssertFalse(host.hitTest(point) === tracker)
    let event = try XCTUnwrap(
      NSEvent.mouseEvent(
        with: .mouseMoved, location: point, modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)
    )
    let before = try tipInk()
    tracker.mouseEntered(with: event)
    try await Task.sleep(for: .milliseconds(150))
    XCTAssertEqual(try tipInk(), before)
    try await Task.sleep(for: .milliseconds(800))
    XCTAssertGreaterThan(try tipInk(), before + 10)
    try await capture("Shortcut-Hover")
    tracker.mouseExited(with: event)
    try await Task.sleep(for: .milliseconds(150))
    XCTAssertEqual(try tipInk(), before)
    XCTAssertEqual(model.current, "회의.md")
  }

  func testToolbarDoubleClickZoomsTheWindowAndAnUntitledNoteShowsItsFileName() async throws {
    let body = "> [!info] 개요\n> 티켓을 모았습니다.\n\n## 한눈에 보기\n\n"
    let long = body + (1...80).map { "문단 \($0)\n\n" }.joined()
    try await open(
      [
        ("2026-09-28 요청 티켓.md", Data(long.utf8)),
        ("제목 있음.md", Data("# 본문 제목\n\n글\n".utf8)),
      ], first: "2026-09-28 요청 티켓.md")
    let screen = try XCTUnwrap(window.screen).visibleFrame
    let small = NSRect(x: screen.minX + 40, y: screen.minY + 40, width: 1260, height: 700)
    window.setFrame(small, display: true)
    model.perform(.folders)
    try await Task.sleep(for: .milliseconds(300))
    try await capture("FileTitle-Reading")
    XCTAssertEqual(model.readingHeader?.title, "2026-09-28 요청 티켓")
    // The folder toolbar, the title of the list, and the space in the document toolbar.
    for x in [110.0, 265, 730] {
      for expected in [screen, small] {
        for count in 1...2 {
          try mouse(.leftMouseDown, x, 22, count: count)
          try mouse(.leftMouseUp, x, 22, count: count)
        }
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(window.frame.width, expected.width, accuracy: 2, "x \(x)")
      }
    }
    model.setMode(.visual)
    try await capture("FileTitle-Visual")
    model.setMode(.reading)
    XCTAssertEqual(model.session?.text, long)
    // The title moves to the toolbar once it has scrolled away, and takes a double-click there.
    try await Task.sleep(for: .milliseconds(400))
    let page = try page()
    page.contentView.scroll(to: NSPoint(x: 0, y: 400))
    page.reflectScrolledClipView(page.contentView)
    try await capture("FileTitle-Scrolled")
    for count in 1...2 {
      try mouse(.leftMouseDown, 875, 22, count: count)
      try mouse(.leftMouseUp, 875, 22, count: count)
    }
    try await Task.sleep(for: .milliseconds(500))
    XCTAssertEqual(window.frame.width, screen.width, accuracy: 2)
    await model.select("제목 있음.md")
    try await settle(on: "제목 있음.md")
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(model.readingHeader?.title, "본문 제목")
    try await capture("FileTitle-Heading")
  }

  private func capture(_ name: String, of window: NSWindow? = nil) async throws {
    try await Task.sleep(for: .milliseconds(500))
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    let view = try XCTUnwrap((window ?? self.window).contentView?.superview)
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
      .write(to: URL(fileURLWithPath: output).appending(path: name + ".png"))
  }

  private func picture(_ color: NSColor) throws -> Data {
    let image = NSImage(size: NSSize(width: 600, height: 400), flipped: false) {
      color.setFill()
      $0.fill()
      return true
    }
    let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
    return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
  }

  func testArrowsWalkTheListAndLeaveEditorsAlone() async throws {
    try await open(
      [("하나.md", Data("# 하나".utf8)), ("둘.html", Data("<p>둘".utf8)), ("셋.md", Data("# 셋".utf8))],
      first: "하나.md")
    model.moveListSelection(1)
    try await settle(on: "둘.html")
    model.moveListSelection(1)
    try await settle(on: "셋.md")
    model.moveListSelection(1)
    try await settle(on: "셋.md")
    model.moveListSelection(-1)
    model.moveListSelection(-1)
    try await settle(on: "하나.md")

    let editor = NSTextView()
    XCTAssertFalse(leavesArrowsToList(editor))
    editor.isEditable = false
    XCTAssertTrue(leavesArrowsToList(editor))
    XCTAssertFalse(leavesArrowsToList(NSTextField()))
    XCTAssertFalse(leavesArrowsToList(WKWebView()))
    XCTAssertTrue(leavesArrowsToList(window))
  }

  func testFirstFindCommandInPDFIsReadyForTyping() async throws {
    try await open([("교토.pdf", try PDFReaderTests.samplePDF())], first: "교토.pdf")
    let reader = try XCTUnwrap(model.pdf)
    for term in ["교토", "여행"] {
      model.perform(.find)
      try await Task.sleep(for: .milliseconds(240))
      let field = try XCTUnwrap(window.firstResponder as? NSTextView)
      XCTAssertTrue(field.isFieldEditor)
      field.insertText(term, replacementRange: field.selectedRange())
      for _ in 0..<100 where reader.matchCount == 0 {
        try await Task.sleep(for: .milliseconds(20))
      }
      XCTAssertEqual(reader.query, term)
      XCTAssertGreaterThan(reader.matchCount, 0)
      reader.closeFind()
      try await Task.sleep(for: .milliseconds(160))
      XCTAssertFalse(reader.showsFind)
    }
  }

  func testCreatingAWorkbookRevealsTheNewRowInAScrolledList() async throws {
    let notes = (0..<40).map { ("note-\($0).md", Data("# Note \($0)".utf8)) }
    try await open(notes, first: "note-0.md")
    let host = try XCTUnwrap(window.contentView)
    func row(_ view: NSView, path: String) -> NoteRowInput.Row? {
      if let item = view as? NoteRowInput.Row, item.path == path,
        item.visibleRect.height > item.bounds.height * 0.8
      {
        return item
      }
      for child in view.subviews {
        if let item = row(child, path: path) { return item }
      }
      return nil
    }
    let scroll = try XCTUnwrap(row(host, path: "note-0.md")?.enclosingScrollView)
    scroll.contentView.scroll(to: NSPoint(x: 0, y: 2200))
    scroll.reflectScrolledClipView(scroll.contentView)
    try await Task.sleep(for: .milliseconds(180))
    XCTAssertNil(row(host, path: "note-0.md"))
    await model.createWorkbook(named: "교통비")
    let path = "교통비.xlsx"
    XCTAssertEqual(model.current, path)
    XCTAssertEqual(model.rows.all[path]?.title, "교통비")
    XCTAssertTrue(model.snapshot.otherFiles.contains { $0.path == path })
    for _ in 0..<80 where row(host, path: path) == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertNotNil(row(host, path: path))
    XCTAssertEqual(model.listOrder.filter { $0 == path }.count, 1)
    let session = try XCTUnwrap(model.spreadsheet)
    for _ in 0..<50 where session.grid == nil || window.firstResponder !== session.grid {
      try await Task.sleep(for: .milliseconds(10))
    }
    let grid = try XCTUnwrap(session.grid)
    XCTAssertTrue(window.firstResponder === grid)
    XCTAssertFalse(leavesArrowsToList(window.firstResponder))
  }

  func testWorkbookOpenedFromTheListDoesNotTakeTheArrows() async throws {
    try await open([("메모.md", Data("# 메모".utf8))], first: "메모.md")
    await model.createWorkbook(named: "예산")
    try await Task.sleep(for: .milliseconds(400))
    XCTAssertFalse(leavesArrowsToList(window.firstResponder), "a new workbook is ready to type in")
    model.selectFromList("메모.md")
    try await settle(on: "메모.md")
    model.selectFromList("예산.xlsx")
    try await settle(on: "예산.xlsx")
    try await Task.sleep(for: .milliseconds(400))
    XCTAssertTrue(leavesArrowsToList(window.firstResponder))
  }

  func testColumnEdgesDragFromBothSidesAndDisclosureHasRoom() async throws {
    try await open(
      [("여행/교토/일정.md", Data("# 일정".utf8)), ("메모.md", Data("# 메모".utf8))], first: "메모.md")
    let prefs = model.preferences
    prefs.showFolders = true
    for right in [false, true] {
      prefs.sidebarOnRight = right
      try await Task.sleep(for: .milliseconds(300))
      for side in [-6.0, 6] {
        for list in [false, true] {
          let before = list ? prefs.listWidth : prefs.folderWidth
          let offset = prefs.folderWidth + (list ? prefs.listWidth : 0)
          let x = (right ? window.frame.width - offset : offset) + side
          let delta = right ? -5.0 : 5.0
          try mouse(.leftMouseDown, x, 500)
          for step in 1...4 {
            try await Task.sleep(for: .milliseconds(20))
            try mouse(.leftMouseDragged, x + Double(step) * delta, 500)
          }
          try mouse(.leftMouseUp, x + 4 * delta, 500)
          try await Task.sleep(for: .milliseconds(150))
          XCTAssertEqual(
            list ? prefs.listWidth : prefs.folderWidth, before + 20, accuracy: 1,
            "right \(right) side \(side) list \(list)")
        }
      }
      // The chevron is 10 points wide in the middle of a 24 point target.
      let origin = right ? window.frame.width - prefs.folderWidth : 0
      for (x, expanded) in [(12.0, true), (32, false)] {
        try await click(origin + x, 150)
        XCTAssertEqual(model.state.expandedFolders.contains("여행"), expanded, "x \(x)")
      }
    }
  }

  func testMovingSidebarKeepsEditorAndAdaptsToWindowWidthAndFocusMode() async throws {
    model.preferences.outlinePosition = .off
    window.appearance = NSAppearance(named: .aqua)
    let prefs = model.preferences
    prefs.showFolders = true
    let path = "여행/교토.md"
    let body = "# 교토 여행\n\n기차는 오전 9시에 출발합니다.\n\n## 준비\n\n- 기차 예약 확인\n- 숙소 주소 저장"
    try await open(
      [(path, Data(body.utf8)), ("기록/예산.md", Data("# 예산\n\nJPY 12,500".utf8))], first: path)
    let host = try XCTUnwrap(window.contentView)
    func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
      if let result = view as? T { return [result] }
      return view.subviews.flatMap { find(type, in: $0) }
    }
    func check(folders: Bool, list: Bool, right: Bool, line: UInt = #line) throws {
      let rows = find(NoteRowInput.Row.self, in: host)
      let tree = find(FolderButton.Row.self, in: host)
      let width = host.bounds.width
      let column = folders ? prefs.folderWidth : 0
      let navigation = column + (list ? prefs.listWidth : 0)
      let scroll = try page()
      let frame = scroll.convert(scroll.bounds, to: host)
      XCTAssertEqual(frame.minX, right ? 0 : navigation, accuracy: 1, line: line)
      XCTAssertEqual(frame.width, width - navigation, accuracy: 1, line: line)
      XCTAssertEqual(!tree.isEmpty, folders, line: line)
      XCTAssertEqual(!rows.isEmpty, list, line: line)
      if right && list {
        let buttons = find(ShortcutHover.Tracker.self, in: host)
          .map { $0.convert($0.bounds, to: host) }
          .filter { $0.midY < ToolbarMetrics.height && $0.midX < frame.maxX }
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(buttons.map(\.minX).min()), 78, line: line)
        XCTAssertLessThanOrEqual(
          try XCTUnwrap(buttons.map(\.maxX).max()), frame.maxX - 8, "Window width \(width)",
          line: line)
      }
      if let folder = tree.first {
        let x = folder.convert(folder.bounds, to: host).midX
        XCTAssertTrue(right ? x > width - column : x < column, line: line)
      }
      if list {
        let row = try XCTUnwrap(rows.first { $0.path == path })
        let x = row.convert(row.bounds, to: host).midX
        XCTAssertEqual(
          x, right ? width - column - prefs.listWidth / 2 : column + prefs.listWidth / 2,
          accuracy: 2, line: line)
      }
      XCTAssertEqual(model.current, path, line: line)
    }
    model.setMode(.visual)
    try await capture("Sidebar-Left")
    try check(folders: true, list: true, right: false)
    let field = try XCTUnwrap(textViews(host).first { $0.string.hasPrefix("기차는") })
    XCTAssertTrue(window.makeFirstResponder(field))
    field.setMarkedText(
      "열차", selectedRange: NSRange(location: 2, length: 0),
      replacementRange: NSRange(location: 0, length: 2))
    let range = field.selectedRange()
    prefs.sidebarOnRight = true
    try await Task.sleep(for: .milliseconds(250))
    try check(folders: true, list: true, right: true)
    XCTAssertIdentical(window.firstResponder, field)
    XCTAssertTrue(field.hasMarkedText())
    XCTAssertEqual(field.selectedRange(), range)
    field.unmarkText()
    try await capture("Sidebar-Right")
    let breakpoint = prefs.folderWidth + prefs.listWidth + 510
    for width in [1211, 1101, breakpoint, breakpoint - 1, 840] {
      window.setContentSize(NSSize(width: width, height: 540))
      if width == 840 { window.appearance = NSAppearance(named: .darkAqua) }
      try await capture("Sidebar-Right-\(Int(width))")
      XCTAssertEqual(host.bounds.size, NSSize(width: width, height: 540))
      try check(folders: width >= breakpoint, list: true, right: true)
    }
    model.perform(.focus)
    try await capture("Sidebar-Focus")
    try check(folders: false, list: false, right: true)
    XCTAssertTrue(model.exitFocusModeIfPossible())
    window.setContentSize(NSSize(width: 1260, height: 820))
    try await capture("Sidebar-Restored")
    try check(folders: true, list: true, right: true)
    model.perform(.folders)
    try await Task.sleep(for: .milliseconds(200))
    try check(folders: false, list: true, right: true)
    prefs.sidebarOnRight = false
    try await Task.sleep(for: .milliseconds(200))
    try check(folders: false, list: true, right: false)
    XCTAssertIdentical(window.firstResponder, field)
    XCTAssertTrue(field.string.hasPrefix("열차는"))
    model.setMode(.reading)
    model.perform(.folders)
    prefs.sidebarOnRight = true
    window.setContentSize(NSSize(width: 1201, height: 740))
    try await capture("Sidebar-Right-Reading")
    try check(folders: true, list: true, right: true)
  }

  func testGalleryShowsTheNotesImagesAndClosesOnTheBackground() async throws {
    try await open(
      [
        ("사진.md", Data("# 사진\n\n![[a.png]]\n\n![[b.png]]\n\n![[c.png]]".utf8)),
        ("a.png", picture(.systemTeal)), ("b.png", picture(.systemOrange)),
        ("c.png", picture(.systemPink)),
      ], first: "사진.md")
    let second = try XCTUnwrap(
      model.attachmentURL(name: "b.png", from: "사진.md", vault: XCTUnwrap(model.vault)))
    model.showImage(second)
    XCTAssertEqual(model.gallery?.urls.map(\.lastPathComponent), ["a.png", "b.png", "c.png"])
    XCTAssertEqual(model.gallery?.index, 1)
    model.gallery?.move(1)
    model.gallery?.move(1)
    XCTAssertEqual(model.gallery?.index, 2)
    try await capture("Gallery")
    try await click(630, 380)
    XCTAssertNotNil(model.gallery, "a click on the image keeps it open")
    try await click(120, 600)
    XCTAssertNil(model.gallery)
  }

  func testServerCheckTalksToTheBundledServer() throws {
    guard let helper = ProcessInfo.processInfo.environment["FOLIO_TEST_CLI"] else {
      throw XCTSkip("Set FOLIO_TEST_CLI to the bundled helper")
    }
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    for (writes, count) in [(false, 13), (true, 25)] {
      let result = try ServerCheck.run(
        AgentInstallation(
          agent: .codex, executableURL: URL(fileURLWithPath: helper), vaultURL: base,
          allowWrite: writes))
      XCTAssertEqual(result.tools.count, count)
      XCTAssertFalse(result.version.isEmpty)
      XCTAssertTrue(result.tools.allSatisfy { toolSummary($0) != nil })
    }
  }

  private func textViews(_ view: NSView) -> [RichNativeView] {
    ((view as? RichNativeView).map { [$0] } ?? []) + view.subviews.flatMap(textViews)
  }

  func testEmptySpaceBelowTableStartsOneParagraphInVisualEditingOnly() async throws {
    window.setContentSize(NSSize(width: 1720, height: 860))
    let source =
      "# 기록\r\n\r\n<!-- folio-table: {\"width\":1080} -->\r\n| 날짜 | 장소 |\r\n| --- | --- |\r\n| 월요일 | 서울 |\r\n"
    try await open([("기록.md", Data(source.utf8))], first: "기록.md")
    model.preferences.showFolders = true
    try await Task.sleep(for: .milliseconds(180))
    let point = CGPoint(x: window.frame.width - 72, y: window.frame.height - 145)
    try await click(point.x, point.y)
    XCTAssertEqual(model.mode, .reading)
    XCTAssertEqual(model.session?.text, source)
    XCTAssertNil(model.visual)
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(280))
    let editor = try XCTUnwrap(model.visual)
    try await click(point.x, point.y)
    let paragraph = try XCTUnwrap(window.firstResponder as? RichNativeView)
    XCTAssertEqual(paragraph.string, "")
    XCTAssertEqual(editor.controller.currentID, editor.document.blocks.last?.id)
    XCTAssertEqual(editor.document.blocks.count, 3)
    XCTAssertEqual(editor.document.markdown, source)
    XCTAssertFalse(try XCTUnwrap(model.session).dirty)
    XCTAssertFalse(editor.undo.canUndo)
    try await click(point.x - 180, point.y - 60)
    XCTAssertTrue(window.firstResponder === paragraph)
    XCTAssertEqual(editor.document.blocks.count, 3)
    paragraph.insertText("다음 일정", replacementRange: paragraph.selectedRange())
    try await capture("Table-Following-Paragraph")
    XCTAssertEqual(editor.document.markdown, source + "\r\n다음 일정\r\n")
    let saved = await model.flush()
    XCTAssertTrue(saved)
    XCTAssertEqual(try model.vault?.read("기록.md").text, source + "\r\n다음 일정\r\n")
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testBottomEdgeAndKeyboardAfterTheLastTablePreserveTheTable() async throws {
    let source = "| 다음 | 예정 |\n| --- | --- |\n| 기차 | 점심 |"
    try await open([("메모.md", Data(source.utf8))], first: "메모.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(320))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    let end = try XCTUnwrap(textViews(host).first { $0.string == "점심" })
    let frame = end.convert(end.bounds, to: nil)
    try await click(frame.midX, window.frame.height - frame.minY + 12)
    let line = try XCTUnwrap(window.firstResponder as? RichNativeView)
    XCTAssertTrue(line.string.isEmpty)
    XCTAssertEqual(editor.document.markdown, source)
    XCTAssertFalse(editor.undo.canUndo)
    line.deleteBackward(nil)
    try await Task.sleep(for: .milliseconds(160))
    XCTAssertEqual(editor.document.blocks.last?.table?.cell(1, 1), "점심")
    XCTAssertTrue(window.firstResponder === end)
    end.insertTab(nil)
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertEqual(editor.controller.displayText, "")
    XCTAssertEqual(editor.document.markdown, source)
    XCTAssertTrue(window.makeFirstResponder(end))
    end.insertNewline(nil)
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertEqual(editor.controller.displayText, "")
    XCTAssertEqual(editor.document.blocks.count, 3)
    editor.controller.insert("마침")
    XCTAssertEqual(editor.document.markdown, source + "\n\n마침")
  }

  func testCellAlignmentDrawsInReadingAndEditingAndResetsToColumnStyle() async throws {
    let source = "# 정렬\n\n| 품목 | 수량 | 지역 |\n| --- | ---: | --- |\n| 의자 | 둘 | 경기 |\n| 책상 | 하나 | 서울 |"
    try await open([("계획.md", Data(source.utf8))], first: "계획.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(280))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    func view(_ title: String) throws -> RichNativeView {
      try XCTUnwrap(textViews(host).first { $0.string == title }, title)
    }
    func alignment(_ title: String) throws -> NSTextAlignment {
      let field = try view(title)
      let style = try XCTUnwrap(
        field.textStorage?.attribute(.paragraphStyle, at: 0, effectiveRange: nil)
          as? NSParagraphStyle)
      return style.alignment
    }
    func apply(_ name: String, to title: String) async throws {
      let menu = try XCTUnwrap(
        tableMenu(on: view(title))?.item(withTitle: L("Cell alignment"))?.submenu)
      let item = try XCTUnwrap(menu.item(withTitle: name))
      menu.performActionForItem(at: menu.index(of: item))
      try await Task.sleep(for: .milliseconds(200))
    }
    let single = try view("둘")
    XCTAssertTrue(window.makeFirstResponder(single))
    single.setSelectedRange(NSRange(location: 1, length: 0))
    try await apply(L("Center"), to: "둘")
    XCTAssertEqual(try alignment("둘"), .center)
    XCTAssertEqual(try alignment("하나"), .right)
    XCTAssertTrue(window.firstResponder === single)
    XCTAssertEqual(single.selectedRange(), NSRange(location: 1, length: 0))
    model.setMode(.reading)
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(try alignment("둘"), .center)
    XCTAssertEqual(try alignment("하나"), .right)
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    try await apply(L("Default"), to: "둘")
    XCTAssertEqual(try alignment("둘"), .right)
    XCTAssertEqual(try view("둘").selectedRange().length, 0)
    let nextEditor = try XCTUnwrap(model.visual)
    XCTAssertEqual(nextEditor.document.markdown, source)
    let a = try view("의자")
    let b = try view("하나")
    let start = a.convert(a.bounds, to: nil)
    let end = b.convert(b.bounds, to: nil)
    try mouse(.leftMouseDown, start.minX + 3, window.frame.height - start.midY)
    try mouse(.leftMouseDragged, end.midX, window.frame.height - end.midY)
    try mouse(.leftMouseUp, end.midX, window.frame.height - end.midY)
    try await Task.sleep(for: .milliseconds(180))
    let header = try view("품목")
    let centerX = (start.midX + end.midX) / 2 + 39
    let toolbarY = window.frame.height - header.convert(header.bounds, to: nil).maxY - 31
    try await click(centerX, toolbarY)
    for title in ["의자", "둘", "책상", "하나"] { XCTAssertEqual(try alignment(title), .center) }
    XCTAssertEqual(try alignment("수량"), .right)
    XCTAssertEqual(try alignment("서울"), .left)
    try await capture("Table-Cell-Alignment")
    try await click(centerX, toolbarY)
    XCTAssertEqual(nextEditor.document.markdown, source)
    XCTAssertEqual(try alignment("둘"), .right)
    XCTAssertEqual(try alignment("의자"), .left)
    nextEditor.undo.undo()
    XCTAssertEqual(
      nextEditor.document.blocks.last?.tableFormat.alignment(at: TableCell(1, 0)), .center)
    nextEditor.undo.undo()
    XCTAssertEqual(nextEditor.document.markdown, source)
    XCTAssertTrue(editor.document.markdown.contains("<!-- folio-table:"))
  }

  func testTableBorderColorsAndWidthsInBothModesAndUndoAsOneEdit() async throws {
    let source =
      "# 하루 예산\r\n\r\n| 구분 | 첫째 날 | 둘째 날 | 합계 |\r\n| --- | ---: | ---: | ---: |\r\n| 교통 | 1200 | 1400 | 2600 |\r\n| 식사 | 2400 | 2100 | 4500 |\r\n| 입장료 | 800 | 500 | 1300 |\r\n\r\n단위는 일본 엔이다."
    window.appearance = NSAppearance(named: .aqua)
    model.preferences.showFolders = true
    try await open([("여행/예산.md", Data(source.utf8))], first: "여행/예산.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let host = try XCTUnwrap(window.contentView)
    let editor = try XCTUnwrap(model.visual)
    let block = try XCTUnwrap(editor.document.blocks.first { $0.table != nil })
    func field(_ name: String) throws -> RichNativeView {
      try XCTUnwrap(textViews(host).first { $0.string == name }, name)
    }
    func box(_ name: String) throws -> CGRect {
      let view = try field(name)
      return view.convert(view.bounds, to: host)
    }
    let original = try box("1200")
    let focus = try field("1200")
    XCTAssertTrue(window.makeFirstResponder(focus))
    focus.setSelectedRange(NSRange(location: 2, length: 0))
    let area = TableSpan(origin: TableCell(1, 1), rows: 1, columns: 1)
    let target = TableSelection(area: area, format: block.tableFormat, rowCount: 4, columnCount: 4)
    let draft = TableBorderEdit(target, scope: .table)
    draft.setColor(.rgb(0x54806B))
    draft.setWidth(1)
    draft.scope = .outside
    draft.setColor(.rgb(0x224CD3))
    draft.setWidth(3)
    draft.scope = .cells
    draft.setColor(.rgb(0xDB321F))
    draft.setWidth(4)
    XCTAssertEqual(editor.document.markdown, source)
    editor.edit(block.id, title: L("Borders")) { XCTAssertTrue(draft.apply(to: &$0)) }
    try await Task.sleep(for: .milliseconds(220))
    XCTAssertIdentical(window.firstResponder, focus)
    XCTAssertEqual(focus.selectedRange(), NSRange(location: 2, length: 0))
    XCTAssertEqual(try box("1200"), original)
    func verifyColors() throws {
      let image = try bitmap()
      let scale = Double(image.pixelsWide) / host.bounds.width
      let transport = try box("교통")
      let cell = try box("1200")
      let meal = try box("2400")
      func stroke(at x: CGFloat, y: CGFloat, color: (NSColor) -> Bool) -> CGFloat {
        let center = Int((x * scale).rounded())
        let radius = Int(8 * scale)
        let pixels = ((center - radius)...(center + radius)).filter { index in
          guard let sample = image.colorAt(x: index, y: Int(y * scale))?.usingColorSpace(.sRGB)
          else { return false }
          return color(sample)
        }
        return CGFloat(pixels.count) / scale
      }
      let left = transport.minX - 11
      let blue = stroke(at: left, y: transport.midY) { $0.blueComponent - $0.redComponent > 0.35 }
      let red = stroke(at: cell.minX - 11, y: cell.midY) {
        $0.redComponent - $0.greenComponent > 0.4
      }
      let green = stroke(at: meal.minX - 11, y: meal.midY) {
        $0.greenComponent - $0.redComponent > 0.08
      }
      XCTAssertEqual(blue, 3, accuracy: 0.5)
      XCTAssertEqual(red, 4, accuracy: 0.5)
      XCTAssertEqual(green, 1, accuracy: 0.5)
    }
    try await capture("Borders-Editing")
    try verifyColors()
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
    editor.undo.redo()
    XCTAssertEqual(editor.document.blocks.first { $0.id == block.id }?.tableFormat, draft.format)
    let saved = await model.flush()
    XCTAssertTrue(saved)
    let markdown = try XCTUnwrap(model.vault?.read("여행/예산.md").text)
    XCTAssertEqual(
      try XCTUnwrap(ReadingDocument(markdown).records.first { $0.tableFormat.hasCustomBorders })
        .tableFormat, draft.format)
    model.setMode(.reading)
    try await capture("Borders-Reading")
    try verifyColors()
    XCTAssertNil(try tableMenu(on: field("1200"))?.item(withTitle: L("Cell Borders…")))
    window.appearance = NSAppearance(named: .darkAqua)
    model.preferences.sidebarOnRight = true
    window.setContentSize(NSSize(width: 840, height: 540))
    try await capture("Borders-Dark")
    try verifyColors()
  }

  func testTableEdgeHandlesMoveRowsAndColumnsOnlyOnDrop() async throws {
    let source =
      "# 출시 일정\n\n| 작업 | 담당 | 날짜 |\n| --- | :---: | ---: |\n| 기획 | 하늘 | 4월 3일 |\n| 디자인 | 여름 | 5월 7일 |\n| 배포 | 가을 | 6월 1일 |\n\n변경 사항"
    try await open([("일정.md", Data(source.utf8))], first: "일정.md")
    model.preferences.showFolders = true
    try await Task.sleep(for: .milliseconds(200))
    let host = try XCTUnwrap(window.contentView)
    func rect(_ text: String) throws -> CGRect {
      let field = try XCTUnwrap(textViews(host).first { $0.string == text }, text)
      let bounds = field.convert(field.bounds, to: nil)
      return CGRect(
        x: bounds.minX, y: window.frame.height - bounds.maxY, width: bounds.width,
        height: bounds.height)
    }
    func startDrag(_ start: CGPoint, _ end: CGPoint) async throws {
      try mouse(.leftMouseDown, start.x, start.y)
      for step in 1...4 {
        let amount = CGFloat(step) / 4
        try mouse(
          .leftMouseDragged, start.x + amount * (end.x - start.x),
          start.y + amount * (end.y - start.y))
        try await Task.sleep(for: .milliseconds(25))
      }
    }
    func release(_ end: CGPoint) async throws {
      try mouse(.leftMouseUp, end.x, end.y)
      try await Task.sleep(for: .milliseconds(200))
    }
    let original = try rect("기획")
    let readingStart = CGPoint(x: original.minX - 22, y: original.midY)
    let readingEnd = CGPoint(x: original.minX + 60, y: try rect("배포").maxY + 8)
    try await startDrag(readingStart, readingEnd)
    try await release(readingEnd)
    XCTAssertEqual(model.mode, .reading)
    XCTAssertEqual(model.session?.text, source)
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let editor = try XCTUnwrap(model.visual)
    func table() throws -> MarkdownTable {
      try XCTUnwrap(editor.document.blocks.first(where: { $0.table != nil })?.table)
    }
    let first = try rect("기획")
    let start = CGPoint(x: first.minX - 22, y: first.midY)
    let end = CGPoint(x: first.minX + 35, y: try rect("배포").maxY + 6)
    try await startDrag(start, end)
    try await capture("Reorder-Row")
    XCTAssertEqual(editor.document.markdown, source)
    XCTAssertFalse(editor.undo.canUndo)
    try await release(end)
    XCTAssertEqual(try (1...3).map { try table().cell($0, 0) }, ["디자인", "배포", "기획"])
    XCTAssertEqual(try table().cell(3, 1), "하늘")
    XCTAssertEqual(editor.controller.displayText, "기획")
    let moved = editor.document.markdown
    XCTAssertTrue(moved.hasSuffix("\n\n변경 사항"))
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
    editor.undo.redo()
    XCTAssertEqual(editor.document.markdown, moved)
    try await Task.sleep(for: .milliseconds(220))
    window.appearance = NSAppearance(named: .darkAqua)
    window.setContentSize(NSSize(width: 840, height: 640))
    try await Task.sleep(for: .milliseconds(250))
    let date = try rect("날짜")
    let left = try rect("작업")
    let topStart = CGPoint(x: date.midX, y: date.minY - 18)
    let topEnd = CGPoint(x: left.minX - 6, y: left.midY)
    try await startDrag(topStart, topEnd)
    try await capture("Reorder-Column")
    XCTAssertEqual(editor.document.markdown, moved)
    try await release(topEnd)
    XCTAssertEqual(try (0...2).map { try table().cell(0, $0) }, ["날짜", "작업", "담당"])
    XCTAssertEqual(try table().alignment(0), .right)
    XCTAssertEqual(try table().cell(3, 0), "4월 3일")
    XCTAssertEqual(try table().cell(1, 1), "디자인")
    let saved = await model.flush()
    XCTAssertTrue(saved)
    XCTAssertEqual(try model.vault?.read("일정.md").text, editor.document.markdown)
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, moved)
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testReorderHandlesHoverSelectAndCancelWhenDroppedOutside() async throws {
    let source =
      "# 목록\n\n| 분류 | 상품 | 금액 |\n| --- | --- | ---: |\n| 가구 | 책상 | 120 |\n| 조명 | 전등 | 60 |\n| 도구 | 연필 | 1 |"
    try await open([("목록.md", Data(source.utf8))], first: "목록.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    func view(_ title: String) throws -> RichNativeView {
      try XCTUnwrap(textViews(host).first { $0.string == title }, title)
    }
    let row = try view("가구")
    let header = try view("상품")
    let first = row.convert(row.bounds, to: nil)
    let top = header.convert(header.bounds, to: nil)
    let rowGrip = CGPoint(x: first.minX - 22, y: first.midY)
    let columnGrip = CGPoint(x: top.midX, y: top.maxY + 18)
    for (point, name) in [(columnGrip, "Column"), (rowGrip, "Row")] {
      let hit = try XCTUnwrap(host.hitTest(host.superview?.convert(point, from: nil) ?? point))
      let event = try XCTUnwrap(
        NSEvent.mouseEvent(
          with: .mouseMoved, location: point, modifierFlags: [], timestamp: 0,
          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0,
          pressure: 0))
      hit.mouseEntered(with: event)
      XCTAssertNotNil(hit.toolTip)
      try await capture("Reorder-Hover-" + name)
      hit.mouseExited(with: event)
    }
    let last = try view("도구")
    let end = last.convert(last.bounds, to: nil)
    let targetY = window.frame.height - end.minY
    try mouse(.leftMouseDown, rowGrip.x, window.frame.height - rowGrip.y)
    try mouse(.leftMouseDragged, first.midX, targetY)
    let escape = try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: "\u{1b}",
        charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
    NSApp.sendEvent(escape)
    try mouse(.leftMouseUp, first.midX, targetY)
    try await Task.sleep(for: .milliseconds(140))
    XCTAssertEqual(editor.document.markdown, source)
    XCTAssertFalse(editor.undo.canUndo)
    try mouse(.leftMouseDown, rowGrip.x, window.frame.height - rowGrip.y)
    try mouse(.leftMouseDragged, 110, window.frame.height - end.minY)
    try mouse(.leftMouseUp, 110, window.frame.height - end.minY)
    try await Task.sleep(for: .milliseconds(170))
    XCTAssertEqual(editor.document.markdown, source)
    XCTAssertFalse(editor.undo.canUndo)
    try await click(columnGrip.x, window.frame.height - columnGrip.y)
    let menu = try XCTUnwrap(tableMenu(on: view("전등")))
    XCTAssertNotNil(menu.item(withTitle: L("Delete Rows (\(4))")))
    let alignment = try XCTUnwrap(menu.item(withTitle: L("Cell alignment"))?.submenu)
    let center = try XCTUnwrap(alignment.item(withTitle: L("Center")))
    alignment.performActionForItem(at: alignment.index(of: center))
    try await Task.sleep(for: .milliseconds(130))
    let style = try XCTUnwrap(editor.document.blocks.last?.tableFormat)
    for i in 0..<4 {
      XCTAssertEqual(style.alignment(at: TableCell(i, 1)), .center)
      XCTAssertNil(style.alignment(at: TableCell(i, 2)))
    }
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testReorderingKeepsTallMergedRowsAndTheirAlignmentTogether() async throws {
    window.setContentSize(NSSize(width: 840, height: 650))
    var document = VisualDocument(
      "# 작업\n\n| 제품 | 기록 | 용도 |\n| --- | --- | --- |\n| 연필 | 여러 줄로 이어지는 긴 설명을 적어 행 높이가 달라집니다 | 쓰기 |\n| 지우개 | 정리 | 지우기 |\n| 종이 | 마지막 | 접기 |"
    )
    var format = TableFormat()
    let merged = TableSpan(origin: TableCell(1, 0), rows: 2, columns: 1)
    format.merge(merged)
    format.setAlignment(.right, at: merged.origin)
    format.setFill(.green, at: TableCell(2, 1))
    document.update(1) { $0.setTableFormat(format) }
    let source = document.markdown
    try await open([("작업.md", Data(source.utf8))], first: "작업.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    func rect(_ name: String) throws -> CGRect {
      let field = try XCTUnwrap(textViews(host).first { $0.string == name })
      return field.convert(field.bounds, to: nil)
    }
    let first = try rect("연필")
    let second = try rect("정리")
    let last = try rect("종이")
    try mouse(.leftMouseDown, first.minX - 22, window.frame.height - second.midY)
    try mouse(.leftMouseDragged, last.midX, window.frame.height - last.minY + 4)
    try await capture("Reorder-Merged")
    try mouse(.leftMouseUp, last.midX, window.frame.height - last.minY + 4)
    try await Task.sleep(for: .milliseconds(220))
    let block = try XCTUnwrap(VisualDocument(editor.document.markdown).blocks.last)
    XCTAssertEqual(block.table?.cell(1, 0), "종이")
    XCTAssertEqual(block.table?.cell(2, 0), "연필")
    XCTAssertEqual(block.table?.cell(3, 0), "지우개")
    XCTAssertEqual(block.tableFormat.span(at: TableCell(3, 0)).origin, TableCell(2, 0))
    XCTAssertEqual(block.tableFormat.alignment(at: TableCell(2, 0)), .right)
    XCTAssertEqual(block.tableFormat.fill(at: TableCell(3, 1)), .green)
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testMergedBorderAndHiddenEdgeAfterScrollingInBothDirections() async throws {
    window.setContentSize(NSSize(width: 840, height: 540))
    window.appearance = NSAppearance(named: .darkAqua)
    let rows = (1...24).map { row in
      "| " + (0..<7).map { "\(row)-\($0)" }.joined(separator: " | ") + " |"
    }
    var doc = VisualDocument(
      "# 자료\n\n| 월 | 화 | 수 | 목 | 금 | 토 | 일 |\n| --- | --- | --- | --- | --- | --- | --- |\n"
        + rows.joined(separator: "\n"))
    let id = try XCTUnwrap(doc.blocks.first { $0.table != nil }?.id)
    var style = TableFormat()
    style.innerBorder = TableBorder(color: .rgb(0x2070FF), width: 2)
    style.merge(TableSpan(origin: TableCell(10, 3), rows: 2, columns: 2))
    style.setBorder(TableBorder(color: .rgb(0xFF4930), width: 4), at: TableCell(10, 3))
    style.setBorder(TableBorder(width: 0), at: TableCell(9, 3))
    doc.update(id) { XCTAssertTrue($0.setTableFormat(style)) }
    try await open([("자료.md", Data(doc.markdown.utf8))], first: "자료.md")
    let host = try XCTUnwrap(window.contentView)
    func view(_ name: String) throws -> RichNativeView {
      try XCTUnwrap(textViews(host).first { $0.string == name }, name)
    }
    func frame(_ name: String) throws -> CGRect {
      let field = try view(name)
      return field.convert(field.bounds, to: host)
    }
    var parent = try view("10-3").enclosingScrollView
    while let scroll = parent, (scroll.documentView?.frame.width ?? 0) < 900 {
      parent = scroll.superview?.enclosingScrollView
    }
    let scroll = try XCTUnwrap(parent)
    scroll.contentView.scroll(to: CGPoint(x: 380, y: 0))
    scroll.reflectScrolledClipView(scroll.contentView)
    try await scrollPage(to: 310)
    try await capture("Borders-Scrolled")
    let image = try bitmap()
    let scale = CGFloat(image.pixelsWide) / host.bounds.width
    func sample(_ x: CGFloat, _ y: CGFloat) throws -> NSColor {
      try XCTUnwrap(image.colorAt(x: Int(x * scale), y: Int(y * scale))?.usingColorSpace(.sRGB))
    }
    let start = try frame("10-3")
    let above = try frame("9-3")
    let adjacent = try frame("9-4")
    let viewport = scroll.convert(scroll.bounds, to: host)
    XCTAssertGreaterThan(start.minX - 11, viewport.minX)
    XCTAssertLessThan(adjacent.maxX + 11, viewport.maxX)
    XCTAssertGreaterThan(above.minY, 50)
    XCTAssertGreaterThan(try sample(start.minX - 11, start.midY).redComponent, 0.8)
    XCTAssertLessThan(try sample(above.minX - 11, above.midY).blueComponent, 0.4)
    XCTAssertLessThan(try sample(adjacent.minX - 11, start.midY).blueComponent, 0.4)
    XCTAssertGreaterThan(try sample(adjacent.maxX + 11, adjacent.midY).blueComponent, 0.8)
  }

  func testTableInspectorFitsTheScreenInACompactDarkWindow() async throws {
    window.setContentSize(NSSize(width: 840, height: 540))
    window.appearance = NSAppearance(named: .darkAqua)
    model.preferences.sidebarOnRight = true
    let source = "# 여행 경비\n\n| 구분 | 첫째 날 | 둘째 날 |\n| --- | ---: | ---: |\n| 교통 | 1200 | 1400 |"
    try await open([("경비.md", Data(source.utf8))], first: "경비.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let host = try XCTUnwrap(window.contentView)
    let cell = try XCTUnwrap(textViews(host).first { $0.string == "1200" })
    let menu = try XCTUnwrap(tableMenu(on: cell))
    let item = try XCTUnwrap(menu.item(withTitle: L("Edit table")))
    let existing = NSApp.windows.filter(\.isVisible)
    func panel() -> NSWindow? {
      NSApp.windows.first { $0.isVisible && !existing.contains($0) && $0.frame.width >= 370 }
    }
    menu.performActionForItem(at: menu.index(of: item))
    for _ in 0..<40 where panel() == nil { try await Task.sleep(for: .milliseconds(35)) }
    let inspector = try XCTUnwrap(panel())
    try await capture("Table-Inspector-Popover", of: inspector)
    let screen = try XCTUnwrap(window.screen)
    XCTAssertTrue(screen.visibleFrame.contains(inspector.frame))
    XCTAssertLessThan(inspector.frame.height, 500)
    XCTAssertEqual(model.visual?.document.markdown, source)
    XCTAssertIdentical(window.firstResponder, cell)
  }

  func testBorderPanelForAScrolledTable() async throws {
    window.setContentSize(NSSize(width: 840, height: 640))
    let source =
      "# 일정\n\n| 월 | 화 | 수 | 목 | 금 | 토 | 일 |\n| --- | --- | --- | --- | --- | --- | --- |\n| 1 | 2 | 3 | 4 | 5 | 6 | 7 |"
    try await open([("표.md", Data(source.utf8))], first: "표.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let host = try XCTUnwrap(window.contentView)
    let monday = try XCTUnwrap(textViews(host).first { $0.string == "월" })
    var parent = monday.enclosingScrollView
    while let scroll = parent, (scroll.documentView?.frame.width ?? 0) <= scroll.bounds.width + 200
    {
      parent = scroll.superview?.enclosingScrollView
    }
    let scroll = try XCTUnwrap(parent)
    let menu = try XCTUnwrap(tableMenu(on: monday))
    let item = try XCTUnwrap(menu.item(withTitle: L("Table Borders…")))
    try await Task.sleep(for: .milliseconds(200))
    scroll.contentView.scroll(to: CGPoint(x: 330, y: 0))
    scroll.reflectScrolledClipView(scroll.contentView)
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertEqual(scroll.contentView.bounds.minX, 330, accuracy: 1)
    XCTAssertLessThan(monday.convert(monday.bounds, to: scroll).maxX, scroll.bounds.minX)
    func hasPicker(_ view: NSView) -> Bool {
      view is NSColorWell || view.subviews.contains { hasPicker($0) }
    }
    func panel() -> NSWindow? {
      NSApp.windows.first { $0.isVisible && $0.contentView.map(hasPicker) == true }
    }
    XCTAssertNil(panel())
    menu.performActionForItem(at: menu.index(of: item))
    for _ in 0..<30 where panel() == nil { try await Task.sleep(for: .milliseconds(40)) }
    let borderWindow = try XCTUnwrap(panel())
    XCTAssertTrue(borderWindow.screen?.visibleFrame.intersects(borderWindow.frame) == true)
    XCTAssertEqual(scroll.contentView.bounds.minX, 330, accuracy: 1)
    XCTAssertEqual(model.visual?.document.markdown, source)
  }

  func testReorderingColumnsInAScrolledWideTable() async throws {
    window.setContentSize(NSSize(width: 840, height: 640))
    let source =
      "# 일정\n\n| 월 | 화 | 수 | 목 | 금 | 토 | 일 |\n| --- | --- | --- | --- | --- | --- | --- |\n| 1 | 2 | 3 | 4 | 5 | 6 | 7 |"
    try await open([("일정.md", Data(source.utf8))], first: "일정.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    func rect(_ title: String) throws -> CGRect {
      let field = try XCTUnwrap(textViews(host).first { $0.string == title })
      return field.convert(field.bounds, to: nil)
    }
    let monday = try XCTUnwrap(textViews(host).first { $0.string == "월" })
    var parent = monday.enclosingScrollView
    while let scroll = parent, (scroll.documentView?.frame.width ?? 0) <= scroll.bounds.width + 200
    {
      parent = scroll.superview?.enclosingScrollView
    }
    let scroll = try XCTUnwrap(parent)
    scroll.contentView.scroll(to: CGPoint(x: 330, y: 0))
    scroll.reflectScrolledClipView(scroll.contentView)
    try await Task.sleep(for: .milliseconds(180))
    let from = try rect("목")
    let to = try rect("수")
    XCTAssertGreaterThan(to.midX, 290)
    XCTAssertLessThan(try rect("월").midX, 290)
    try mouse(.leftMouseDown, from.midX, window.frame.height - from.maxY - 18)
    try mouse(.leftMouseDragged, to.minX + 20, window.frame.height - to.midY)
    try await capture("Reorder-Scrolled")
    try mouse(.leftMouseUp, to.minX + 20, window.frame.height - to.midY)
    try await Task.sleep(for: .milliseconds(200))
    let table = try XCTUnwrap(editor.document.blocks.last?.table)
    XCTAssertEqual((0..<7).map { table.cell(0, $0) }, ["월", "화", "목", "수", "금", "토", "일"])
    XCTAssertEqual(table.cell(1, 2), "4")
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
    try await Task.sleep(for: .milliseconds(140))
    let edge = scroll.convert(scroll.bounds, to: nil).maxX - 5
    let grip = try rect("목")
    try mouse(.leftMouseDown, grip.midX, window.frame.height - grip.maxY - 18)
    try mouse(.leftMouseDragged, edge, window.frame.height - grip.midY)
    for _ in 0..<80 where try rect("일").maxX > edge {
      try await Task.sleep(for: .milliseconds(35))
    }
    XCTAssertLessThan(try rect("일").maxX, edge)
    XCTAssertEqual(editor.document.markdown, source)
    try mouse(.leftMouseUp, edge, window.frame.height - grip.midY)
    try await Task.sleep(for: .milliseconds(180))
    let after = try XCTUnwrap(editor.document.blocks.last?.table)
    XCTAssertEqual((0..<7).map { after.cell(0, $0) }, ["월", "화", "수", "금", "토", "일", "목"])
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testReorderingAtTheBottomOfThePageScrollsToRowsOutOfView() async throws {
    window.setContentSize(NSSize(width: 840, height: 540))
    let source =
      "# 계획\n\n| 순서 | 시간 |\n| --- | --- |\n"
      + (1...18).map { "| 일정 \($0) | 오전 |" }.joined(separator: "\n")
    try await open([("계획.md", Data(source.utf8))], first: "계획.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    let first = try XCTUnwrap(textViews(host).first { $0.string == "일정 1" })
    let last = try XCTUnwrap(textViews(host).first { $0.string == "일정 18" })
    let scroll = try XCTUnwrap(first.enclosingScrollView)
    let start = first.convert(first.bounds, to: nil)
    let bottom = scroll.convert(scroll.bounds, to: nil).minY + 6
    XCTAssertLessThan(last.convert(last.bounds, to: nil).maxY, bottom)
    try mouse(.leftMouseDown, start.minX - 22, window.frame.height - start.midY)
    try mouse(.leftMouseDragged, start.midX, window.frame.height - bottom)
    for _ in 0..<90 where last.convert(last.bounds, to: nil).minY < bottom {
      try await Task.sleep(for: .milliseconds(35))
    }
    XCTAssertGreaterThanOrEqual(last.convert(last.bounds, to: nil).minY, bottom)
    XCTAssertEqual(editor.document.markdown, source)
    try mouse(.leftMouseUp, start.midX, window.frame.height - bottom)
    try await Task.sleep(for: .milliseconds(180))
    XCTAssertEqual(editor.document.blocks.last?.table?.cell(18, 0), "일정 1")
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testHeadingClickAndBackspaceAboveAWideTable() async throws {
    window.setContentSize(NSSize(width: 1760, height: 850))
    let text =
      "# 새롭게\r\n\r\n<!-- folio-table: {\"width\":1176} -->\r\n| 항목 | 내용 |\r\n| --- | --- |\r\n|  |  |"
    try await open([("새롭게.md", Data(text.utf8))], first: "새롭게.md")
    model.setMode(.visual)
    let editor = try XCTUnwrap(model.visual)
    try await Task.sleep(for: .milliseconds(220))
    let host = try XCTUnwrap(window.contentView)
    let title = try XCTUnwrap(textViews(host).first { $0.string == "새롭게" })
    XCTAssertTrue(window.makeFirstResponder(title))
    title.setSelectedRange(NSRange(location: 3, length: 0))
    title.insertNewline(nil)
    try await Task.sleep(for: .milliseconds(180))
    let paragraph = try XCTUnwrap(window.firstResponder as? RichNativeView)
    XCTAssertEqual(paragraph.string, "")
    XCTAssertFalse(paragraph === title)
    let point = title.convert(CGPoint(x: 14, y: title.bounds.midY), to: nil)
    let hit = host.hitTest(host.superview?.convert(point, from: nil) ?? point)
    XCTAssertTrue(hit === title, String(describing: hit))
    paragraph.deleteBackward(nil)
    try await Task.sleep(for: .milliseconds(180))
    XCTAssertEqual(editor.document.markdown, text)
    XCTAssertTrue(window.firstResponder === title)
    XCTAssertEqual(title.selectedRange(), NSRange(location: 3, length: 0))
    editor.controller.insert(" 수정")
    XCTAssertEqual(editor.document.markdown, text.replacingOccurrences(of: "새롭게", with: "새롭게 수정"))
  }

  func testTableToolbarReusesTheEmptyParagraphAfterTheTitle() async throws {
    try await open([("시작.md", Data("시작".utf8))], first: "시작.md")
    await model.newNote()
    try await Task.sleep(for: .milliseconds(300))
    let editor = try XCTUnwrap(model.visual)
    let title = try XCTUnwrap(window.firstResponder as? RichNativeView)
    title.insertText("새롭게", replacementRange: title.selectedRange())
    title.insertNewline(nil)
    try await Task.sleep(for: .milliseconds(200))
    editor.insertTable()
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertEqual(editor.document.blocks.count, 2)
    let table = try XCTUnwrap(editor.document.blocks.last)
    XCTAssertEqual(editor.controller.currentID, editor.fieldID(table.id, row: 0, column: 0))
    XCTAssertEqual((window.firstResponder as? NSTextView)?.string, L("Item"))
    XCTAssertTrue(editor.document.markdown.hasPrefix("# 새롭게\n\n| "))
    XCTAssertTrue(window.makeFirstResponder(title))
    title.setSelectedRange(NSRange(location: 3, length: 0))
    editor.controller.insert(" 수정")
    XCTAssertTrue(editor.document.markdown.hasPrefix("# 새롭게 수정\n\n| "))
  }

  func testTableWithoutInitialFocusKeepsLineEndingsAndFocusesFirstCell() async throws {
    let source = "본문\r\n\r\n내용"
    try await open([("본문.md", Data(source.utf8))], first: "본문.md")
    model.setMode(.visual)
    let editor = try XCTUnwrap(model.visual)
    XCTAssertNil(editor.activeBlock)
    editor.insertTable()
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(
      editor.document.markdown,
      source + "\r\n\r\n| \(L("Item")) | \(L("Details")) |\r\n| --- | --- |\r\n|  |  |")
    XCTAssertEqual((window.firstResponder as? NSTextView)?.string, L("Item"))
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testFilenameTitleIsEditableWithoutWritingOnFocus() async throws {
    let front = "---\r\ntags: [시험]\r\n---\r\n"
    let body = "<!-- folio-table: {\"width\":1176} -->\r\n| 항목 | 내용 |\r\n| --- | --- |\r\n|  |  |"
    let text = front + body
    try await open([("새롭게.md", Data(text.utf8))], first: "새롭게.md")
    let host = try XCTUnwrap(window.contentView)
    func tableTop() throws -> CGFloat {
      let header = try XCTUnwrap(textViews(host).first { $0.string == "항목" })
      return header.convert(header.bounds, to: nil).maxY
    }
    let readingTop = try tableTop()
    model.setMode(.visual)
    let editor = try XCTUnwrap(model.visual)
    try await Task.sleep(for: .milliseconds(230))
    XCTAssertEqual(try tableTop(), readingTop, accuracy: 0.25)
    let title = try XCTUnwrap(textViews(host).first { $0.string == "새롭게" })
    XCTAssertTrue(title.isEditable)
    XCTAssertTrue(window.makeFirstResponder(title))
    title.setSelectedRange(NSRange(location: 3, length: 0))
    XCTAssertEqual(editor.document.markdown, text)
    XCTAssertFalse(try XCTUnwrap(model.session).dirty)
    title.insertNewline(nil)
    try await Task.sleep(for: .milliseconds(180))
    let blank = try XCTUnwrap(window.firstResponder as? RichNativeView)
    XCTAssertFalse(blank === title)
    XCTAssertEqual(blank.string, "")
    blank.deleteBackward(nil)
    try await Task.sleep(for: .milliseconds(180))
    XCTAssertTrue(window.firstResponder === title)
    XCTAssertEqual(title.selectedRange(), NSRange(location: 3, length: 0))
    XCTAssertEqual(editor.document.markdown, text)
    editor.controller.insert(" 수정")
    try await Task.sleep(for: .milliseconds(140))
    XCTAssertEqual(editor.document.markdown, front + "# 새롭게 수정\r\n\r\n" + body)
    XCTAssertTrue(window.firstResponder === title)
    XCTAssertEqual(model.current, "새롭게.md")
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, text)
  }

  private func tableMenu(on view: NSView, point: CGPoint? = nil) throws -> NSMenu? {
    let location = point ?? view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
    let event = try XCTUnwrap(
      NSEvent.mouseEvent(
        with: .rightMouseDown, location: location, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    return view.menu(for: event)
  }

  func testClickingOutsideTableClearsCellFocusWithoutEditing() async throws {
    window.setContentSize(NSSize(width: 1720, height: 860))
    let source = "# 일정\n\n| 팀 | 월 |\n| --- | --- |\n| 개발 | 구현 |\n\n다음 문단"
    try await open([("일정.md", Data(source.utf8))], first: "일정.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(320))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    let cell = try XCTUnwrap(textViews(host).first { $0.string == "구현" })
    let other = try XCTUnwrap(textViews(host).first { $0.string == "개발" })
    let frame = cell.convert(cell.bounds, to: nil)
    let otherFrame = other.convert(other.bounds, to: nil)
    let blankX = (frame.maxX + window.frame.width - 30) / 2
    XCTAssertGreaterThan(blankX - frame.maxX, 50)
    let hitPoint = host.convert(NSPoint(x: blankX, y: frame.midY), from: nil)
    let hit = try XCTUnwrap(host.hitTest(hitPoint))
    XCTAssertFalse(hit === cell || hit.isDescendant(of: cell))
    func blankClick() async throws {
      try await click(blankX, window.frame.height - frame.midY)
      XCTAssertFalse(window.firstResponder === cell)
      XCTAssertNil(editor.activeBlock)
      XCTAssertNil(editor.controller.currentID)
      XCTAssertEqual(editor.document.markdown, source)
      XCTAssertFalse(editor.undo.canUndo)
    }
    try await click(frame.midX, window.frame.height - frame.midY)
    XCTAssertTrue(window.firstResponder === cell)
    XCTAssertNotNil(editor.activeBlock)
    try await capture("Table-Outside-Before")
    try await blankClick()
    try await capture("Table-Outside-After")

    try mouse(.leftMouseDown, otherFrame.midX, window.frame.height - otherFrame.midY)
    try mouse(.leftMouseDragged, frame.midX, window.frame.height - frame.midY)
    try mouse(.leftMouseUp, frame.midX, window.frame.height - frame.midY)
    try await Task.sleep(for: .milliseconds(200))
    let menu = try XCTUnwrap(tableMenu(on: cell))
    XCTAssertTrue(try XCTUnwrap(menu.item(withTitle: L("Merge Cells"))).isEnabled)
    try await blankClick()
  }

  func testOutsideTableClickKeepsMarkedText() async throws {
    window.setContentSize(NSSize(width: 1720, height: 860))
    let source = "# 일정\n\n| 팀 | 월 |\n| --- | --- |\n| 개발 | 구현 |\n\n다음 문단"
    try await open([("일정.md", Data(source.utf8))], first: "일정.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(320))
    let host = try XCTUnwrap(window.contentView)
    let cell = try XCTUnwrap(textViews(host).first { $0.string == "구현" })
    let frame = cell.convert(cell.bounds, to: nil)
    try await click(frame.midX, window.frame.height - frame.midY)
    cell.setMarkedText(
      "한", selectedRange: NSRange(location: 1, length: 0), replacementRange: cell.selectedRange())
    XCTAssertTrue(cell.hasMarkedText())
    let blankX = (frame.maxX + window.frame.width - 30) / 2
    try await click(blankX, window.frame.height - frame.midY)
    XCTAssertTrue(cell.hasMarkedText())
    XCTAssertTrue(window.firstResponder === cell)
  }

  func testTableDragFromTextShowsMergeAndUnmergeWithoutLosingContent() async throws {
    let source = "# 일정\n\n| 팀 | 월 | 화 |\n| --- | --- | --- |\n| 개발 | 구현 계획 | 검토 |\n| 운영 | 공지 | 배포 |"
    try await open([("일정.md", Data(source.utf8))], first: "일정.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(320))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    func frame(_ value: String) throws -> CGRect {
      let field = try XCTUnwrap(textViews(host).first { $0.string == value }, value)
      return field.convert(field.bounds, to: nil)
    }
    func drag(from start: CGPoint, to end: CGPoint) async throws {
      try mouse(.leftMouseDown, start.x, window.frame.height - start.y)
      for step in 1...4 {
        let fraction = CGFloat(step) / 4
        try mouse(
          .leftMouseDragged, start.x + (end.x - start.x) * fraction,
          window.frame.height - start.y - (end.y - start.y) * fraction)
        try await Task.sleep(for: .milliseconds(20))
      }
      try mouse(.leftMouseUp, end.x, window.frame.height - end.y)
      try await Task.sleep(for: .milliseconds(180))
    }
    let start = try frame("구현 계획")
    let end = try frame("배포")
    let first = CGPoint(x: start.minX + 1, y: start.midY)
    try await drag(from: first, to: CGPoint(x: first.x + 28, y: first.y))
    XCTAssertFalse(editor.controller.selectedText.isEmpty)
    XCTAssertEqual(editor.document.markdown, source)
    try await drag(from: first, to: CGPoint(x: end.minX + 6, y: end.midY))
    try await capture("Table-Range")
    let cell = try XCTUnwrap(textViews(host).first { $0.string == "배포" })
    let menu = try XCTUnwrap(tableMenu(on: cell))
    XCTAssertTrue(try XCTUnwrap(menu.item(withTitle: L("Merge Cells"))).isEnabled)
    XCTAssertNotNil(menu.item(withTitle: L("Delete Rows (\(2))")))
    XCTAssertNotNil(menu.item(withTitle: L("Delete Columns (\(2))")))
    let x = (start.midX + end.midX) / 2 - 41
    let y = window.frame.height - (try frame("월")).maxY - 31
    try await click(x, y)
    let span = TableSpan(origin: TableCell(1, 1), rows: 2, columns: 2)
    XCTAssertEqual(editor.document.blocks.last?.tableFormat.merges, [span])
    try await capture("Table-Merged")
    try await click(x, y)
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testTableQuickInsertionAtOuterBordersInNarrowDarkWindow() async throws {
    window.setContentSize(NSSize(width: 840, height: 640))
    window.appearance = NSAppearance(named: .darkAqua)
    let source =
      "# 12월 출시 준비 및 배포 일정 점검 · Project A\n\n| 팀 | 월 | 화 |\n| --- | --- | --- |\n| 개발 | 검토 | 회의 |\n| 운영 | 공지 | 배포 |"
    try await open([("계획.md", Data(source.utf8))], first: "계획.md")
    model.setMode(.visual)
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    let id = try XCTUnwrap(editor.document.blocks.last?.id)
    func frame(_ text: String) throws -> CGRect {
      let view = try XCTUnwrap(textViews(host).first { $0.string == text })
      return view.convert(view.bounds, to: nil)
    }
    try await Task.sleep(for: .milliseconds(280))
    editor.controller.focus(id: editor.fieldID(id, row: 0, column: 2))
    try await capture("Table-Insert-Dark")
    let header = try frame("화")
    try await click(header.maxX + 10, window.frame.height - header.maxY - 8)
    XCTAssertEqual(editor.document.blocks.last?.table?.columnCount, 4)
    XCTAssertEqual(editor.controller.currentID, editor.fieldID(id, row: 0, column: 3))
    XCTAssertEqual(editor.controller.displayText, "")
    editor.undo.undo()
    try await Task.sleep(for: .milliseconds(150))
    XCTAssertEqual(editor.document.markdown, source)
    editor.controller.focus(id: editor.fieldID(id, row: 1, column: 0))
    try await Task.sleep(for: .milliseconds(150))
    let body = try frame("개발")
    try await click(body.minX - 10, window.frame.height - body.minY + 8)
    XCTAssertEqual(editor.document.blocks.last?.table?.rowCount, 4)
    XCTAssertEqual(editor.controller.currentID, editor.fieldID(id, row: 2, column: 0))
    XCTAssertEqual(editor.document.blocks.last?.table?.cell(3, 0), "운영")
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testTableReverseDragFromPaddingIntoFirstRowAndMergedInsertion() async throws {
    let source =
      "# 표\n\n| 담당 | 월요일 | 화요일 |\n| --- | --- | --- |\n| 개발 | 검토 | 회의 |\n| 운영 | 공지 | 배포 |"
    try await open([("메모.md", Data(source.utf8))], first: "메모.md")
    model.preferences.showFolders = true
    model.setMode(.visual)
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    func frame(_ text: String) throws -> CGRect {
      let view = try XCTUnwrap(textViews(host).first { $0.string == text })
      return view.convert(view.bounds, to: nil)
    }
    try await Task.sleep(for: .milliseconds(400))
    let start = try frame("회의")
    let end = try frame("월요일")
    try mouse(.leftMouseDown, start.minX - 5, window.frame.height - start.midY)
    try mouse(.leftMouseDragged, end.midX, window.frame.height - end.midY)
    try mouse(.leftMouseUp, end.midX, window.frame.height - end.midY)
    try await capture("Table-First-Row")
    try await click((start.midX + end.midX) / 2 - 41, window.frame.height - end.maxY - 31)
    let merged = TableSpan(origin: TableCell(0, 1), rows: 2, columns: 2)
    XCTAssertEqual(editor.document.blocks.last?.tableFormat.merges, [merged])
    try await capture("Table-First-Merged")
    let mergedTop = try frame("월요일")
    try await click(mergedTop.maxX + 10, window.frame.height - mergedTop.maxY - 8)
    XCTAssertEqual(editor.document.blocks.last?.table?.columnCount, 4)
    XCTAssertEqual(editor.document.blocks.last?.tableFormat.merges, [merged])
    XCTAssertEqual(editor.document.blocks.last?.table?.cell(1, 2), "회의")
    XCTAssertEqual(editor.controller.displayText, "")
    editor.undo.undo()
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testShiftClickExtendsTheSelectionAndTheNextPlainClickStartsOver() async throws {
    let source = "| 팀 | 월 | 화 |\n| --- | --- | --- |\n| 개발 | 구현 | 회의 |\n| 운영 | 공지 | 배포 |"
    try await open([("일정.md", Data(source.utf8))], first: "일정.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    let start = try XCTUnwrap(textViews(host).first { $0.string == "구현" })
    let end = try XCTUnwrap(textViews(host).first { $0.string == "배포" })
    XCTAssertTrue(window.makeFirstResponder(start))
    let frame = end.convert(end.bounds, to: nil)
    let y = window.frame.height - frame.midY
    for x in [frame.minX - 5, frame.minX + 6] {
      try mouse(.leftMouseDown, x, y, modifiers: .shift)
      try mouse(.leftMouseUp, x, y, modifiers: .shift)
      try await Task.sleep(for: .milliseconds(140))
      let menu = try XCTUnwrap(tableMenu(on: end))
      _ = try XCTUnwrap(menu.item(withTitle: L("Delete Rows (\(2))")))
      _ = try XCTUnwrap(menu.item(withTitle: L("Delete Columns (\(2))")))
      let first = start.convert(start.bounds, to: nil)
      try await click(first.minX + 4, window.frame.height - first.midY)
      XCTAssertNotNil(try tableMenu(on: start)?.item(withTitle: L("Merge Right")))
    }
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testDragAcrossMergedCellsIncludesTheEntireRangeInANarrowTable() async throws {
    let language = Language.current
    defer { Language.use(language) }
    Language.use("de")
    window.setContentSize(NSSize(width: 840, height: 650))
    window.appearance = NSAppearance(named: .darkAqua)
    var document = VisualDocument(
      "# Plan\n\n| A | B | C |\n| --- | --- | --- |\n| a | b | c |\n| d | e | f |")
    let merged = TableSpan(origin: TableCell(1, 0), rows: 1, columns: 2)
    var style = TableFormat()
    style.width = 180
    style.merge(merged)
    document.update(1) { $0.setTableFormat(style) }
    try await open([("Plan.md", Data(document.markdown.utf8))], first: "Plan.md")
    model.preferences.showFolders = true
    model.setMode(.visual)
    let editor = try XCTUnwrap(model.visual)
    try await Task.sleep(for: .milliseconds(320))
    let host = try XCTUnwrap(window.contentView)
    func field(_ name: String) throws -> RichNativeView {
      try XCTUnwrap(textViews(host).first { $0.string == name })
    }
    let e = try field("e")
    let b = try field("b")
    let start = e.convert(e.bounds, to: nil)
    let end = b.convert(b.bounds, to: nil)
    try mouse(.leftMouseDown, start.minX + 3, window.frame.height - start.midY)
    try mouse(.leftMouseDragged, end.midX, window.frame.height - end.midY)
    try mouse(.leftMouseUp, end.midX, window.frame.height - end.midY)
    try await capture("Table-Combined-Dark")
    let menu = try XCTUnwrap(tableMenu(on: field("d")))
    let merge = try XCTUnwrap(menu.item(withTitle: L("Merge Cells")))
    XCTAssertTrue(merge.isEnabled)
    XCTAssertTrue(try XCTUnwrap(menu.item(withTitle: L("Unmerge Cells"))).isEnabled)
    menu.performActionForItem(at: menu.index(of: merge))
    XCTAssertEqual(
      editor.document.blocks.last?.tableFormat.merges,
      [TableSpan(origin: TableCell(1, 0), rows: 2, columns: 2)])
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, document.markdown)
  }

  func testTableMenuTargetsClickedCellAndUndoRestoresExactSource() async throws {
    let source =
      "본문\r\n\r\n| 팀 | 월 | 화 |\r\n| --- | :---: | ---: |\r\n| 개발 | 구현 | 검토 |\r\n| 운영 | 공지 | 배포 |\r\n\r\n끝"
    try await open([("표.md", Data(source.utf8))], first: "표.md")
    let host = try XCTUnwrap(window.contentView)
    func field(_ text: String) throws -> RichNativeView {
      try XCTUnwrap(textViews(host).first { $0.string == text }, text)
    }
    func run(_ title: String, in menu: NSMenu) throws {
      let item = try XCTUnwrap(menu.item(withTitle: title), title)
      XCTAssertTrue(item.isEnabled)
      menu.performActionForItem(at: menu.index(of: item))
    }
    XCTAssertNil(try tableMenu(on: field("구현"))?.item(withTitle: L("Delete Row")))
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let editor = try XCTUnwrap(model.visual)
    let id = try XCTUnwrap(editor.document.blocks.first { $0.table != nil }?.id)
    editor.controller.focus(id: editor.fieldID(id, row: 2, column: 0))
    let menu = try XCTUnwrap(tableMenu(on: field("구현")))
    for title in [
      L("Add Row Above"), L("Add Row Below"), L("Add Column to the Left"),
      L("Add Column to the Right"), L("Merge Right"), L("Merge Down"), L("Delete Column"),
    ] {
      XCTAssertNotNil(menu.item(withTitle: title), title)
    }
    try run(L("Delete Row"), in: menu)
    XCTAssertFalse(editor.document.markdown.contains("구현"))
    XCTAssertTrue(editor.document.markdown.contains("운영"))
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
    editor.undo.redo()
    XCTAssertFalse(editor.document.markdown.contains("구현"))
    editor.undo.undo()
    try await Task.sleep(for: .milliseconds(150))
    try run(L("Delete Column"), in: XCTUnwrap(tableMenu(on: field("검토"))))
    let table = try XCTUnwrap(
      VisualDocument(editor.document.markdown).blocks.first { $0.table != nil }?.table)
    XCTAssertEqual(table.columnCount, 2)
    XCTAssertEqual(table.cell(2, 1), "공지")
    XCTAssertEqual(table.alignment(1), .center)
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testTableMenuMergesColorsAndUnmergesFromCellPadding() async throws {
    let source = "| 팀 | 월 | 화 |\n| --- | --- | --- |\n| 개발 | 구현 | 검토 |\n| 운영 | 공지 | 배포 |"
    try await open([("일정.md", Data(source.utf8))], first: "일정.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    func menu(_ text: String, padding: Bool = false) throws -> NSMenu {
      let field = try XCTUnwrap(textViews(host).first { $0.string == text }, text)
      if !padding { return try XCTUnwrap(tableMenu(on: field)) }
      let point = field.convert(CGPoint(x: -6, y: field.bounds.midY), to: nil)
      let hit = try XCTUnwrap(host.hitTest(host.superview?.convert(point, from: nil) ?? point))
      return try XCTUnwrap(tableMenu(on: hit, point: point), "\(text) \(type(of: hit))")
    }
    func run(_ title: String, in menu: NSMenu) async throws {
      let item = try XCTUnwrap(menu.item(withTitle: title), title)
      XCTAssertTrue(item.isEnabled)
      menu.performActionForItem(at: menu.index(of: item))
      try await Task.sleep(for: .milliseconds(120))
    }
    func current() throws -> VisualBlock {
      try XCTUnwrap(VisualDocument(editor.document.markdown).blocks.first)
    }
    try await run(L("Merge Right"), in: menu("구현", padding: true))
    let span = TableSpan(origin: TableCell(1, 1), rows: 1, columns: 2)
    XCTAssertEqual(try current().tableFormat.merges, [span])
    let merged = try menu("검토")
    XCTAssertTrue(try XCTUnwrap(merged.item(withTitle: L("Unmerge Cells"))).isEnabled)
    XCTAssertNotNil(merged.item(withTitle: L("Delete Columns (\(2))")))
    let colors = try XCTUnwrap(merged.item(withTitle: L("Cell Color"))?.submenu)
    try await run(L("Blue"), in: colors)
    XCTAssertEqual(try current().tableFormat.fill(at: TableCell(1, 1)), .blue)
    XCTAssertEqual(try current().tableFormat.fill(at: TableCell(1, 2)), .blue)
    XCTAssertNil(try current().tableFormat.fill(at: TableCell(2, 1)))
    let blue = try XCTUnwrap(menu("구현").item(withTitle: L("Cell Color"))?.submenu)
    XCTAssertEqual(blue.item(withTitle: L("Blue"))?.state, .on)
    try await run(L("No Fill"), in: blue)
    try await run(L("Unmerge Cells"), in: menu("검토", padding: true))
    XCTAssertEqual(editor.document.markdown, source)
    let last = try menu("배포")
    XCTAssertFalse(try XCTUnwrap(last.item(withTitle: L("Merge Right"))).isEnabled)
    XCTAssertFalse(try XCTUnwrap(last.item(withTitle: L("Merge Down"))).isEnabled)
  }

  func testTableMenuKeepsTextSelectionAndDoesNotInterruptMarkedText() async throws {
    let source = "| 가 | 나 |\n| --- | --- |\n| 가나다 | 라마바 |\n\n일반 문단"
    try await open([("메모.md", Data(source.utf8))], first: "메모.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(250))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    let input = try XCTUnwrap(textViews(host).first { $0.string == "가나다" })
    let other = try XCTUnwrap(textViews(host).first { $0.string == "라마바" })
    let plain = try XCTUnwrap(textViews(host).first { $0.string == "일반 문단" })
    XCTAssertNil(try tableMenu(on: plain)?.item(withTitle: L("Delete Column")))
    window.makeFirstResponder(input)
    let range = NSRange(location: 0, length: 2)
    input.setSelectedRange(range)
    let current = try XCTUnwrap(tableMenu(on: input))
    XCTAssertNotNil(current.item(withTitle: L("Edit Text"))?.submenu)
    XCTAssertEqual(input.selectedRange(), range)
    input.setMarkedText(
      "한", selectedRange: NSRange(location: 1, length: 0), replacementRange: input.selectedRange())
    XCTAssertTrue(editor.controller.isComposing)
    XCTAssertNil(try tableMenu(on: other)?.item(withTitle: L("Delete Row")))
    XCTAssertTrue(window.firstResponder === input)
    XCTAssertTrue(input.hasMarkedText())
    let alignment = try XCTUnwrap(current.item(withTitle: L("Cell alignment"))?.submenu)
    let center = try XCTUnwrap(alignment.item(withTitle: L("Center")))
    alignment.performActionForItem(at: alignment.index(of: center))
    let sourceCell = input.convert(input.bounds, to: nil)
    try mouse(.leftMouseDown, sourceCell.minX - 22, window.frame.height - sourceCell.midY)
    try mouse(.leftMouseDragged, sourceCell.midX, window.frame.height - sourceCell.maxY - 38)
    try mouse(.leftMouseUp, sourceCell.midX, window.frame.height - sourceCell.maxY - 38)
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertTrue(input.hasMarkedText())
    XCTAssertTrue(window.firstResponder === input)
    XCTAssertEqual(editor.document.markdown, source)
    let delete = try XCTUnwrap(current.item(withTitle: L("Delete Row")))
    current.performActionForItem(at: current.index(of: delete))
    XCTAssertEqual(editor.document.markdown, source)
    input.unmarkText()
    XCTAssertEqual(editor.document.markdown, source.replacingOccurrences(of: "가나다", with: "한다"))
  }

  func testReplacingTextInsideMergedCellKeepsTheInsertionPoint() async throws {
    var doc = VisualDocument("| A | B |\n| --- | --- |\n| 값 | 변경 |")
    let block = try XCTUnwrap(doc.blocks.first)
    var format = TableFormat()
    format.merge(TableSpan(origin: TableCell(1, 0), rows: 1, columns: 2))
    doc.update(block.id) { $0.setTableFormat(format) }
    try await open([("병합.md", Data(doc.markdown.utf8))], first: "병합.md")
    model.setMode(.visual)
    let editor = try XCTUnwrap(model.visual)
    try await Task.sleep(for: .milliseconds(220))
    let id = editor.fieldID(block.id, row: 1, column: 1)
    editor.controller.select(id: id, range: NSRange(location: 0, length: 2))
    let input = try XCTUnwrap(window.firstResponder as? NSTextView)
    input.deleteBackward(nil)
    try await Task.sleep(for: .milliseconds(150))
    XCTAssertTrue(window.firstResponder === input)
    editor.controller.insert("확정")
    let reopened = try XCTUnwrap(VisualDocument(editor.document.markdown).blocks.first?.table)
    XCTAssertEqual(reopened.cell(1, 0), "값")
    XCTAssertEqual(reopened.cell(1, 1), "확정")
  }

  func testRichTableResizesAndPreservesMergedCellTextAcrossModes() async throws {
    let source = """
      # 출시 준비

      | 팀 | 월요일 | 화요일 |
      | --- | --- | --- |
      | 디자인 | 시안 검토 | 의견 정리 |
      | 개발 | 구현 | 테스트 |
      | 운영 | 공지 | 배포 |

      다음 문단
      """
    try await open([("계획.md", Data(source.utf8))], first: "계획.md")
    model.setMode(.visual)
    let editor = try XCTUnwrap(model.visual)
    let id = try XCTUnwrap(editor.document.blocks.first { $0.table != nil }?.id)
    editor.focusBlock(id)
    func current() throws -> VisualBlock {
      try XCTUnwrap(editor.document.blocks.first { $0.id == id })
    }
    func frame(_ text: String) throws -> CGRect {
      let views = textViews(try XCTUnwrap(window.contentView))
      let view = try XCTUnwrap(views.first { $0.string == text }, text)
      return view.convert(view.bounds, to: nil)
    }
    func drag(_ x: CGFloat, _ y: CGFloat, _ dx: CGFloat, _ dy: CGFloat) async throws {
      try mouse(.leftMouseDown, x, y)
      for step in 1...4 {
        try await Task.sleep(for: .milliseconds(25))
        try mouse(.leftMouseDragged, x + dx * CGFloat(step) / 4, y + dy * CGFloat(step) / 4)
      }
      try mouse(.leftMouseUp, x + dx, y + dy)
      try await Task.sleep(for: .milliseconds(240))
    }
    try await Task.sleep(for: .milliseconds(350))
    let first = try frame("팀")
    let next = try frame("월요일")
    try await drag((first.maxX + next.minX) / 2, window.frame.height - first.midY, -40, 0)
    XCTAssertLessThan(try frame("팀").width, first.width - 20)
    XCTAssertGreaterThan(try frame("월요일").width, next.width + 20)
    XCTAssertEqual(try current().tableFormat.columnWeights.count, 3)
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
    editor.undo.redo()
    try await Task.sleep(for: .milliseconds(240))
    let bottom = try frame("배포")
    try await drag(bottom.maxX + 11, window.frame.height - bottom.minY + 9, -62, 65)
    let resized = try current().tableFormat
    XCTAssertNotNil(resized.width)
    XCTAssertGreaterThan(resized.rowHeight ?? 0, 40)
    var style = resized
    style.header = .both
    style.banded = true
    let merged = TableSpan(origin: TableCell(1, 1), rows: 2, columns: 2)
    style = try XCTUnwrap(style.merging(merged, rows: 4, columns: 3))
    style = style.filling(merged, with: .blue)
    style.setFill(.orange, at: TableCell(3, 0))
    editor.edit(id) { $0.setTableFormat(style) }
    try await Task.sleep(for: .milliseconds(350))
    try await capture("RichTable-Edit")
    XCTAssertEqual(try frame("시안 검토").minX, try frame("테스트").minX, accuracy: 1)
    XCTAssertGreaterThan(try frame("시안 검토").width, try frame("월요일").width + 50)
    editor.controller.focus(id: editor.fieldID(id, row: 1, column: 1))
    editor.moveCell(id, row: 1, column: 1, forward: true)
    XCTAssertEqual(editor.controller.displayText, "개발")
    editor.moveCell(id, row: 2, column: 0, forward: false)
    XCTAssertEqual(editor.controller.displayText, "시안 검토")
    let saved = await model.flush()
    XCTAssertTrue(saved)
    let body = try XCTUnwrap(model.vault?.read("계획.md").text)
    let reopened = try XCTUnwrap(VisualDocument(body).blocks.first { $0.table != nil })
    XCTAssertEqual(reopened.tableFormat, style)
    XCTAssertEqual(reopened.table?.cell(2, 2), "테스트")
    XCTAssertEqual(reopened.table?.cell(1, 2), "의견 정리")
    let mergedFrame = try frame("시안 검토")
    model.setMode(.reading)
    try await Task.sleep(for: .milliseconds(400))
    try await capture("RichTable-Reading")
    XCTAssertEqual(try frame("시안 검토").width, mergedFrame.width, accuracy: 1)
    window.appearance = NSAppearance(named: .darkAqua)
    window.setContentSize(NSSize(width: 840, height: 620))
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertLessThanOrEqual(try frame("화요일").maxX, window.frame.width)
    try await capture("RichTable-Dark")
  }

  func testTableRowsKeepRoomForTheirTextWhileTheWindowResizes() async throws {
    let table = """
      | probe | 묻는 것 | 실패하면 | 없으면 |
      | --- | --- | --- | --- |
      | 준비 상태 확인(readinessProbe) | 지금 요청을 받아도 되는가 | Service 엔드포인트에서 뺀다. 트래픽만 끊기고 컨테이너는 그대로 둔다 | 컨테이너가 Running이 되는 순간 Ready로 간주한다 |
      | 생존 확인(livenessProbe) | 프로세스가 살아서 응답하는가 | 컨테이너를 재시작한다 | 멈춘(hung) 프로세스를 아무도 알아채지 못한다 |
      """
    try await open([("표.md", Data(("# 표\n\n" + table + "\n\n끝 문단").utf8))], first: "표.md")
    for mode in [DocumentMode.reading, .visual] {
      model.setMode(mode)
      for width in [1500.0, 1260, 1100, 980, 860, 1180, 840, 1500, 900] {
        window.setContentSize(NSSize(width: width, height: 820))
        try await Task.sleep(for: .milliseconds(120))
        let fields = textViews(try XCTUnwrap(window.contentView))
        XCTAssertTrue(fields.contains { $0.string == "probe" })
        XCTAssertTrue(fields.contains { $0.string == "지금 요청을 받아도 되는가" })
        for view in fields {
          let layout = try XCTUnwrap(view.layoutManager)
          let container = try XCTUnwrap(view.textContainer)
          layout.ensureLayout(for: container)
          XCTAssertEqual(
            container.size.width, view.bounds.width, accuracy: 0.5,
            "\(mode) \(width) \(view.string)")
          XCTAssertGreaterThanOrEqual(
            view.bounds.height + 1, layout.usedRect(for: container).height,
            "\(mode) \(width) \(view.string)")
        }
      }
      try await capture("Table-Narrow-" + (mode == .reading ? "Reading" : "Visual"))
    }
  }

  private static let sample = """
    # 배포 정리 `v2`

    `scene.rml`을 수정하고 `src/app/(tabs)/chat.tsx`는 채팅 상태를 `useMascotState`에 전달한다.

    결제 Pod에는 ==준비 상태 확인(readinessProbe)==, ==생존 확인(livenessProbe)==, ==종료 직전 훅(preStop)==이 하나도 없다. 그래서 `POST .../confirm`은 호출 측이 70초까지 기다린다. **"가장 긴 요청"**은 _기울임_ 과 [[다른 문서|링크]]도 있다.

    > [!warning] 저장 전 확인
    > readinessProbe가 없으면 kubelet은 컨테이너가 Running이 되고 postStart 훅이 끝나는 순간 Ready로 본다. 롤링 업데이트는 이 Ready를 보고 옛 Pod를 끄기 시작한다.

    ## 순서

    - 첫 항목은 두 줄이 될 만큼 길게 적어서 줄바꿈과 들여쓰기가 같은지 확인하고 그 뒤에 이어지는 글도 확인한다
        - 안쪽 항목
            - 더 안쪽 항목
    - [ ] 할 일
    - [x] 끝난 일

    1. 하나
    2. 둘

    > 인용문은 막대 옆에 놓인다.

    | probe | 묻는 것 | 없으면 |
    | --- | :---: | ---: |
    | 준비 상태 확인(`readinessProbe`) | 지금 요청을 받아도 되는가 | 컨테이너가 **Running**이 되는 순간 Ready로 간주한다 |

    ```swift
    let first = 1
    let second = "이 줄은 자동 줄바꿈을 켜면 여러 줄로 나뉘고 끄면 옆으로 넘겨서 볼 수 있을 만큼 길게 적은 줄입니다. 끝까지 보려면 옆으로 넘깁니다."
    ```

    > [!tip]
    > 제목을 적지 않은 콜아웃

    > [!info] 목록이 든 콜아웃
    > - 하나
    > - 둘

    마지막 문단
    """

  private func bitmap() throws -> NSBitmapImageRep {
    let view = try XCTUnwrap(window.contentView)
    view.layoutSubtreeIfNeeded()
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    return bitmap
  }

  /// Compares the page below the toolbar. Only the menu button beside a table may differ.
  func testReadingAndVisualEditingDrawTheSamePage() async throws {
    window.setContentSize(NSSize(width: 1260, height: 1500))
    try await open([("비교.md", Data(Self.sample.utf8))], first: "비교.md")
    for (width, wraps) in [(1260.0, false), (900, true), (1500, false)] {
      model.preferences.wrapsCode = wraps
      window.setContentSize(NSSize(width: width, height: 1500))
      var pages = [[NSBitmapImageRep]]()
      for mode in [DocumentMode.reading, .visual] {
        model.setMode(mode)
        let name = "Same-\(Int(width))-" + (mode == .reading ? "Reading" : "Visual")
        // The new mode first takes over the place of the previous one.
        try await Task.sleep(for: .milliseconds(300))
        try await scrollPage(to: 0)
        try await capture(name)
        let top = try bitmap()
        try await scrollPage(to: 100_000)
        try await capture(name + "-End")
        pages.append([top, try bitmap()])
      }
      let scroll = try page()
      let frame = scroll.convert(scroll.bounds, to: nil)
      let column = min(frame.width, model.preferences.contentWidth.points)
      let left = frame.midX - column / 2 + 30
      for (part, reading, visual) in zip(["top", "end"], zip(pages[0], pages[1])).map({
        ($0, $1.0, $1.1)
      }) {
        let scale = CGFloat(reading.pixelsWide) / width
        var different = [Int: Int]()
        for y in Int(60 * scale)..<Int((reading.size.height - 46) * scale) {
          for x in stride(from: Int(left * scale), to: Int((left + column - 62) * scale), by: 2) {
            guard let a = reading.colorAt(x: x, y: y), let b = visual.colorAt(x: x, y: y)
            else { continue }
            if abs(a.redComponent - b.redComponent) + abs(a.greenComponent - b.greenComponent)
              > 0.12
            {
              different[Int(CGFloat(y) / scale) / 20 * 20, default: 0] += 1
            }
          }
        }
        XCTAssertTrue(
          different.isEmpty, "\(part), width \(width): \(different.sorted { $0.key < $1.key })")
      }
    }
  }

  private func page() throws -> NSScrollView {
    func scrolls(_ view: NSView) -> [NSScrollView] {
      ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrolls)
    }
    return try XCTUnwrap(
      scrolls(XCTUnwrap(window.contentView)).filter { $0.frame.height > 400 }
        .max { $0.frame.width < $1.frame.width })
  }
  /// The page builds its blocks lazily, so its height settles only after they were on screen.
  private func scrollPage(to y: CGFloat) async throws {
    var previous: CGFloat = -1
    for _ in 0..<12 {
      window.contentView?.layoutSubtreeIfNeeded()
      let page = try page()
      let end = (page.documentView?.frame.height ?? 0) - page.contentView.bounds.height
      let target = min(y, max(0, end))
      if target == previous, abs(page.contentView.bounds.minY - target) < 1 { return }
      previous = target
      page.contentView.scroll(to: NSPoint(x: 0, y: target))
      page.reflectScrolledClipView(page.contentView)
      try await Task.sleep(for: .milliseconds(60))
    }
  }

  func testQuickOpenRevealsTheFolderAndNoteAfterScrollingThemOffscreen() async throws {
    model.preferences.showFolders = true
    let folder = "Z/하위/기록"
    let path = folder + "/마지막.md"
    var files = (0..<40).map { ("A\($0)/시작.md", Data("# 시작".utf8)) }
    files += (0..<24).map { (folder + "/메모\($0).md", Data("# 메모 \($0)".utf8)) }
    files.append((path, Data("# 마지막".utf8)))
    try await open(files, first: "A0/시작.md")
    let host = try XCTUnwrap(window.contentView)
    func visibleRow(_ view: NSView, path: String) -> NSView? {
      if (view as? FolderButton.Row)?.path == path || (view as? NoteRowInput.Row)?.path == path {
        return view.visibleRect.height > view.bounds.height / 2 ? view : nil
      }
      for child in view.subviews {
        if let found = visibleRow(child, path: path) { return found }
      }
      return nil
    }
    for attempt in 1...2 {
      await model.select(path, revealFolder: true)
      try await Task.sleep(for: .milliseconds(300))
      for _ in 0..<80
      where visibleRow(host, path: folder) == nil || visibleRow(host, path: path) == nil {
        try await Task.sleep(for: .milliseconds(25))
      }
      for target in [folder, path] {
        let visible = try XCTUnwrap(visibleRow(host, path: target), "\(attempt) · \(target)")
        if attempt == 1 {
          let scroll = try XCTUnwrap(visible.enclosingScrollView)
          scroll.contentView.scroll(to: .zero)
          scroll.reflectScrolledClipView(scroll.contentView)
        }
      }
      if attempt == 1 {
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertNil(visibleRow(host, path: folder))
        XCTAssertNil(visibleRow(host, path: path))
      }
    }
    try await capture("QuickOpen-Scrolled")
  }

  func testFolderBreadcrumbsKeepTheOpenNoteAndEditingMode() async throws {
    let path = "회사자료/프로젝트/회의기록/주간 회의.md"
    let content = "# 주간 회의\n\n오늘의 안건"
    model.preferences.showFolders = true
    try await open(
      [
        (path, Data(content.utf8)),
        ("회사자료/프로젝트/다른 메모.md", Data("# 다른 메모".utf8)),
        ("개인/회의기록/주간 회의.md", Data("# 주간 회의".utf8)),
      ], first: path)
    let session = try XCTUnwrap(model.session)
    let document = session.documentID
    for (mode, x, folder) in [
      (DocumentMode.reading, 792.0, "회사자료/프로젝트"),
      (.visual, 858.0, "회사자료/프로젝트/회의기록"),
      (.source, 726.0, "회사자료"),
    ] {
      model.setMode(mode)
      try await capture("Breadcrumb-" + mode.rawValue)
      try await click(x, 67)
      for _ in 0..<100 where model.switching || model.filter != .folder(folder) {
        try await Task.sleep(for: .milliseconds(20))
      }
      XCTAssertEqual(model.filter, .folder(folder))
      XCTAssertEqual(model.current, path)
      XCTAssertEqual(model.mode, mode)
      XCTAssertEqual(session.documentID, document)
      XCTAssertEqual(session.text, content)
    }
  }

  private func pasteTarget(in mode: DocumentMode, block: Int = 1) async throws -> NSTextView {
    model.setMode(mode)
    model.visual?.focus(block)
    for _ in 0..<120 {
      if let view = window.firstResponder as? NSTextView,
        (mode == .source && model.editor.text != nil && !(view is RichNativeView))
          || (mode == .visual && model.visual?.controller.currentID == block
            && view is RichNativeView)
      {
        return view
      }
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTFail("The editor did not become first responder")
    return try XCTUnwrap(window.firstResponder as? NSTextView)
  }

  func testNewNoteShowsPastedImageInItsOwnFolderBeforeAutosave() async throws {
    try await open([("자료/기존.md", Data("# 기존".utf8))], first: "자료/기존.md")
    await model.selectScope(.folder("자료"))
    await model.newNote()
    let field = try await pasteTarget(in: .visual, block: 0)
    let vault = try XCTUnwrap(model.vault)
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    let file = base.appending(path: "image.png")
    let data = try picture(.systemGreen)
    try data.write(to: file)
    _ = try vault.addAttachment("image.png", data: try picture(.systemRed))
    XCTAssertTrue(clipboard.writeObjects([file as NSURL]))
    XCTAssertTrue(field.readSelection(from: clipboard))
    for _ in 0..<100 where model.session?.text.contains("![") != true {
      try await Task.sleep(for: .milliseconds(10))
    }
    XCTAssertNil(model.session?.path)
    XCTAssertEqual(model.session?.text, "# \n\n![image.png](image.png)")
    let pasted = try XCTUnwrap(model.attachmentURL(name: "image.png", from: "", vault: vault))
    XCTAssertEqual(try Data(contentsOf: pasted), data)
  }

  func testVisualPasteImportsFilesAtSelectionInOneEditAndReopensWithoutOriginals() async throws {
    let path = "업무/보고서.md"
    let original = "# 보고서\r\n\r\n앞**선택**뒤\r\n"
    try await open(
      [
        (path, Data(original.utf8)), ("다른 메모.md", Data("# 다른 메모".utf8)),
        (".obsidian/app.json", Data(#"{"attachmentFolderPath":"Assets"}"#.utf8)),
      ], first: path)
    let field = try await pasteTarget(in: .visual)
    let visual = try XCTUnwrap(model.visual)
    let vault = try XCTUnwrap(model.vault)
    let image = try picture(.systemOrange)
    let pdf = try PDFReaderTests.samplePDF()
    let file = base.appending(path: "예산 (초안).pdf")
    let picture = base.appending(path: "screen.png")
    try image.write(to: picture)
    try pdf.write(to: file)
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    let item = NSPasteboardItem()
    item.setString(picture.absoluteString, forType: .fileURL)
    item.setString(picture.path, forType: .string)
    item.setData(try self.picture(.systemBlue), forType: .png)
    XCTAssertTrue(clipboard.writeObjects([item, file as NSURL]))
    field.setSelectedRange((field.string as NSString).range(of: "선택"))
    XCTAssertTrue(field.readSelection(from: clipboard))
    for _ in 0..<120 where !visual.document.markdown.contains(".pdf)") && model.notice == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertNil(model.notice)
    let text = visual.document.markdown
    XCTAssertTrue(text.hasPrefix("# 보고서\r\n\r\n앞\r\n\r\n![screen.png](../Assets/screen.png)"), text)
    XCTAssertTrue(text.contains("[예산 (초안).pdf](../Assets/"), text)
    XCTAssertTrue(text.hasSuffix(".pdf)\r\n\r\n뒤\r\n"), text)
    XCTAssertFalse(text.contains(picture.path))
    XCTAssertEqual(
      visual.document.blocks.filter { if case .image = $0.kind { true } else { false } }.count, 1)
    XCTAssertEqual(try Data(contentsOf: vault.root.appending(path: "Assets/screen.png")), image)
    XCTAssertEqual(
      try Data(contentsOf: vault.root.appending(path: "Assets/예산 (초안).pdf")), pdf)
    try FileManager.default.removeItem(at: file)
    try FileManager.default.removeItem(at: picture)
    try await capture("Clipboard-Files")
    XCTAssertEqual(visual.controller.displayText, "뒤")
    XCTAssertEqual(visual.controller.selection, NSRange(location: 0, length: 0))
    visual.undo.undo()
    XCTAssertEqual(visual.document.markdown, original)
    visual.undo.redo()
    XCTAssertEqual(visual.document.markdown, text)
    await model.select("다른 메모.md")
    await model.select(path)
    XCTAssertEqual(try vault.read(path).text, text)
    XCTAssertTrue(
      model.readingSnapshot?.document.records.contains {
        if case .image("../Assets/screen.png") = $0.block { true } else { false }
      } == true)
    let attachment = try XCTUnwrap(
      NoteMetadata(text: text, path: path).attachments.first { $0.hasSuffix(".pdf") })
    model.follow(attachment)
    try await settle(on: "Assets/예산 (초안).pdf")
    XCTAssertNotNil(model.pdf)
  }

  func testPastingImageDataAndRaycastPathIntoVisualEditor() async throws {
    let path = "기록/하루.md"
    try await open([(path, Data("# 하루\n\n첫 줄".utf8))], first: path)
    let field = try await pasteTarget(in: .visual)
    let visual = try XCTUnwrap(model.visual)
    let vault = try XCTUnwrap(model.vault)
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    let data = try picture(.systemTeal)
    let item = NSPasteboardItem()
    item.setString("/unused/fallback.png", forType: .string)
    item.setData(data, forType: .png)
    XCTAssertTrue(clipboard.writeObjects([item]))
    XCTAssertTrue(field.readablePasteboardTypes.contains(.png))
    XCTAssertTrue(field.readSelection(from: clipboard))
    for _ in 0..<120 where !visual.document.markdown.contains("![") && model.notice == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertNil(model.notice)
    let first = try XCTUnwrap(
      visual.document.blocks.first {
        if case .image = $0.kind { true } else { false }
      })
    guard case .image(let target) = first.kind else { return XCTFail("Missing pasted image") }
    let url = try XCTUnwrap(
      model.attachmentURL(name: NoteResolver.split(target).path, from: path, vault: vault))
    XCTAssertEqual(try Data(contentsOf: url), data)
    XCTAssertFalse(visual.document.markdown.contains("fallback.png"))
    let raycast = base.appending(path: "Library/Application Support/com.raycast.macos/clipboard")
    try FileManager.default.createDirectory(at: raycast, withIntermediateDirectories: true)
    let file = raycast.appending(path: "file-0123456789abcdef0123456789abcdef.png")
    try data.write(to: file)
    clipboard.clearContents()
    clipboard.setString(file.path, forType: .string)
    for _ in 0..<120 where visual.controller.displayText != "" {
      try await Task.sleep(for: .milliseconds(20))
    }
    let next = try XCTUnwrap(window.firstResponder as? RichNativeView)
    XCTAssertTrue(next.readSelection(from: clipboard))
    for _ in 0..<120
    where !visual.document.markdown.contains(file.lastPathComponent) && model.notice == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertNil(model.notice)
    XCTAssertTrue(
      visual.document.markdown.contains("![\(file.lastPathComponent)](\(file.lastPathComponent))"))
    XCTAssertFalse(visual.document.markdown.contains(file.path))
    XCTAssertEqual(
      try Data(contentsOf: vault.root.appending(path: "기록/" + file.lastPathComponent)), data)
    try await capture("Clipboard-Images")
  }

  func testSourcePasteCopiesFileAndPreservesPlainTextAndComposition() async throws {
    let path = "기록/문서.md"
    let source = "# 문서\r\n\r\n앞뒤"
    try await open([(path, Data(source.utf8))], first: path)
    let field = try await pasteTarget(in: .source)
    let vault = try XCTUnwrap(model.vault)
    let file = base.appending(path: "a b.zip")
    let data = Data([0, 1, 2, 255])
    try data.write(to: file)
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    XCTAssertTrue(clipboard.writeObjects([file as NSURL]))
    XCTAssertTrue(field.readablePasteboardTypes.contains(.fileURL))
    field.setSelectedRange(NSRange(location: source.utf16.count - 1, length: 0))
    field.setMarkedText(
      "ㅎ", selectedRange: NSRange(location: 1, length: 0), replacementRange: field.selectedRange())
    XCTAssertFalse(field.readSelection(from: clipboard))
    XCTAssertTrue(field.hasMarkedText())
    XCTAssertEqual(model.session?.text, source)
    field.insertText("한", replacementRange: field.markedRange())
    XCTAssertTrue(field.readSelection(from: clipboard))
    for _ in 0..<120 where !field.string.contains("zip)") && model.notice == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertNil(model.notice)
    XCTAssertEqual(model.session?.text, "# 문서\r\n\r\n앞한[a b.zip](a%20b.zip)뒤")
    XCTAssertEqual(try Data(contentsOf: vault.root.appending(path: "기록/a b.zip")), data)
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: vault.root.appending(path: "기록/a b 2.zip").path))
    clipboard.clearContents()
    clipboard.setString(file.path + "\n그대로", forType: .string)
    XCTAssertTrue(field.readSelection(from: clipboard))
    XCTAssertTrue(field.string.hasSuffix(file.path + "\r\n그대로뒤"))
  }

  func testSourceImagePasteReplacesSelectionWithAnEmbedRelativeToTheNote() async throws {
    let path = "프로젝트/자료.md"
    let source = "# 자료\n\n첫 문단\n\n사진 자리\n\n다음 문단"
    try await open(
      [
        (path, Data(source.utf8)),
        (".obsidian/app.json", Data(#"{"attachmentFolderPath":"./assets"}"#.utf8)),
      ], first: path)
    let field = try await pasteTarget(in: .source)
    let vault = try XCTUnwrap(model.vault)
    let file = base.appending(path: "screen shot.png")
    let bytes = try picture(.systemTeal)
    try bytes.write(to: file)
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    XCTAssertTrue(clipboard.writeObjects([file as NSURL]))
    field.setSelectedRange((field.string as NSString).range(of: "사진 자리"))
    XCTAssertTrue(field.readSelection(from: clipboard))
    for _ in 0..<120 where !field.string.contains("![") && model.notice == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    let expected = "# 자료\n\n첫 문단\n\n![screen shot.png](assets/screen%20shot.png)\n\n다음 문단"
    XCTAssertEqual(field.string, expected)
    XCTAssertEqual(model.session?.text, expected)
    XCTAssertEqual(
      try Data(contentsOf: vault.root.appending(path: "프로젝트/assets/screen shot.png")), bytes)
    try FileManager.default.removeItem(at: file)
    try await capture("Clipboard-Source")
    model.setMode(.visual)
    XCTAssertTrue(
      model.visual?.document.blocks.contains {
        if case .image(let path) = $0.kind {
          return NoteResolver.split(path).path == "assets/screen shot.png"
        }
        return false
      } == true)
    try await capture("Clipboard-Visual")
  }

  func testSourceImagePastePreservesSpacesAndCRLF() async throws {
    let path = "메모.md"
    let source = "# 메모\r\n\r\n앞  뒤"
    try await open([(path, Data(source.utf8))], first: path)
    let field = try await pasteTarget(in: .source)
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    let tiff = try XCTUnwrap(NSImage(data: picture(.systemBlue))?.tiffRepresentation)
    XCTAssertTrue(clipboard.setData(tiff, forType: .tiff))
    XCTAssertEqual(field.preferredPasteboardType(from: [.tiff], restrictedToTypesFrom: nil), .tiff)
    field.setSelectedRange(NSRange(location: source.utf16.count - 1, length: 0))
    XCTAssertTrue(field.readSelection(from: clipboard))
    for _ in 0..<120 where !field.string.contains("![") && model.notice == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertNil(model.notice)
    XCTAssertTrue(field.string.hasPrefix("# 메모\r\n\r\n앞  \r\n\r\n!["), field.string)
    XCTAssertTrue(field.string.hasSuffix(")\r\n\r\n뒤"), field.string)
    let images = ReadingDocument(field.string).blocks.compactMap { block -> String? in
      guard case .image(let target) = block else { return nil }
      return target
    }
    let target = NoteResolver.split(try XCTUnwrap(images.first)).path
    let url = try XCTUnwrap(
      model.attachmentURL(name: target, from: path, vault: XCTUnwrap(model.vault)))
    XCTAssertNotNil(NSImage(contentsOf: url))
    XCTAssertTrue(field.tryToPerform(Selector(("undo:")), with: nil))
    XCTAssertEqual(field.string, source)
    XCTAssertEqual(model.session?.text, source)
    let saved = await model.flush()
    XCTAssertTrue(saved)
    XCTAssertEqual(try model.vault?.read(path).text, source)
  }

  func testVisualPasteInCodeKeepsTheImageMarkupInsideTheFence() async throws {
    let path = "코드.md"
    let original = "# 코드\n\n```md\n선택\n```"
    try await open([(path, Data(original.utf8))], first: path)
    let field = try await pasteTarget(in: .visual)
    let file = base.appending(path: "sample.png")
    try picture(.systemMint).write(to: file)
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    XCTAssertTrue(clipboard.writeObjects([file as NSURL]))
    field.setSelectedRange((field.string as NSString).range(of: "선택"))
    XCTAssertTrue(field.readSelection(from: clipboard))
    for _ in 0..<120 where model.session?.text == original {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertEqual(model.session?.text, "# 코드\n\n```md\n![sample.png](sample.png)\n```")
    XCTAssertTrue(window.firstResponder === field)
    let address = "https://cdn.example/photo.png"
    clipboard.clearContents()
    clipboard.setString(address, forType: .string)
    field.setSelectedRange(NSRange(location: 0, length: (field.string as NSString).length))
    XCTAssertTrue(field.readSelection(from: clipboard))
    XCTAssertEqual(model.session?.text, "# 코드\n\n```md\n\(address)\n```")
  }

  func testVisualPasteDoesNotTreatAnOrdinaryPathAsAFileOrInterruptMarkedText() async throws {
    let path = "업무/메모.md"
    try await open([(path, Data("# 메모\n\n앞".utf8))], first: path)
    let field = try await pasteTarget(in: .visual)
    let file = base.appending(path: "file-address.png")
    let image = try picture(.systemBlue)
    try image.write(to: file)
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    XCTAssertTrue(clipboard.setString(file.path, forType: .string))
    XCTAssertTrue(field.readSelection(from: clipboard))
    XCTAssertEqual(model.session?.text, "# 메모\n\n앞" + file.path)
    clipboard.clearContents()
    XCTAssertTrue(clipboard.setData(image, forType: .png))
    XCTAssertEqual(field.preferredPasteboardType(from: [.png], restrictedToTypesFrom: nil), .png)
    field.setMarkedText(
      "한", selectedRange: NSRange(location: 1, length: 0), replacementRange: field.selectedRange())
    let selection = field.selectedRange()
    XCTAssertFalse(field.readSelection(from: clipboard))
    XCTAssertTrue(field.hasMarkedText())
    XCTAssertEqual(field.selectedRange(), selection)
    XCTAssertEqual(model.session?.text, "# 메모\n\n앞" + file.path)
    field.unmarkText()
    XCTAssertEqual(model.session?.text, "# 메모\n\n앞" + file.path + "한")
  }

  func testTypedMarkdownChangesTheBlockAndKeepsTheCaret() async throws {
    try await open([("입력.md", Data("제목".utf8))], first: "입력.md")
    model.setMode(.visual)
    let editor = try XCTUnwrap(model.visual)
    func press(_ characters: String, code: UInt16 = 0, shift: Bool = false) async throws {
      let event = try XCTUnwrap(
        NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: shift ? .shift : [], timestamp: 0,
          windowNumber: window.windowNumber, context: nil, characters: characters,
          charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
      try XCTUnwrap(window.firstResponder).keyDown(with: event)
      try await Task.sleep(for: .milliseconds(30))
    }
    func type(_ text: String) async throws {
      for character in text { try await press(String(character)) }
    }
    editor.focus(0, offset: 0)
    try await Task.sleep(for: .milliseconds(150))
    try await type("## 새 ")
    XCTAssertEqual(editor.document.markdown, "## 새 제목")
    for _ in 0..<2 { try await press("\u{F703}", code: 124) }
    try await press("\r", code: 36)
    try await Task.sleep(for: .milliseconds(100))
    try await type("- a")
    try await press("\r", code: 36)
    try await Task.sleep(for: .milliseconds(100))
    try await type("b")
    try await press("\t", code: 48)
    try await type("`c` d")
    XCTAssertEqual(editor.document.markdown, "## 새 제목\n\n- a\n    - b`c` d")
    try await press("\u{19}", code: 48, shift: true)
    XCTAssertEqual(editor.document.markdown, "## 새 제목\n\n- a\n- b`c` d")
    try await press("\r", code: 36)
    try await Task.sleep(for: .milliseconds(100))
    try await press("\r", code: 36)
    try await Task.sleep(for: .milliseconds(100))
    try await type("> q")
    XCTAssertTrue(
      editor.document.markdown.hasSuffix("- b`c` d\n\n> q"), editor.document.markdown)
    try await capture("Typed")
  }

  func testWideImageLeavesTheColumnAndDragChangesItsWidth() async throws {
    let measure = NoteMeasure(column: 736, pane: 1100)
    func dragged(_ x: CGFloat, leading: Bool, _ placement: MediaAlignment?) -> CGFloat {
      var guides = ResizeGuides(
        measure: measure, placement: placement, minimum: 60, maximum: measure.pane, peers: [])
      return guides.width(from: 400, drag: x, leading: leading, bypass: false)
    }
    XCTAssertEqual(dragged(50, leading: false, nil), 500, "a centered image grows on both sides")
    XCTAssertEqual(dragged(-50, leading: true, .right), 450)
    XCTAssertEqual(dragged(900, leading: false, nil), 1100, "the pane is the limit")
    XCTAssertEqual(dragged(334, leading: false, .left), 736, "it snaps to the text")

    window.setContentSize(NSSize(width: 1500, height: 820))
    try await open(
      [
        ("그림.md", Data("# 그림\n\n본문 문단\n\n![[a.png|1000]]".utf8)),
        ("a.png", picture(.systemTeal)),
      ], first: "그림.md")
    func imageWidth() throws -> CGFloat {
      let page = try bitmap()
      let scale = CGFloat(page.pixelsWide) / 1500
      let row = Int(500 * scale)
      let hits = (Int(300 * scale)..<page.pixelsWide).filter {
        guard let color = page.colorAt(x: $0, y: row)?.usingColorSpace(.sRGB) else { return false }
        return color.blueComponent - color.redComponent > 0.3
      }
      return CGFloat((hits.last ?? 0) - (hits.first ?? 0)) / scale
    }
    for mode in [DocumentMode.reading, .visual] {
      model.setMode(mode)
      try await capture("Wide-" + (mode == .reading ? "Reading" : "Visual"))
      XCTAssertEqual(try imageWidth(), 1000, accuracy: 3)
    }
    let editor = try XCTUnwrap(model.visual)
    editor.edit(try XCTUnwrap(editor.document.blocks.last?.id)) { $0.setImageWidth(500) }
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(try imageWidth(), 500, accuracy: 3)
    XCTAssertTrue(editor.document.markdown.hasSuffix("![[a.png|500]]"))
  }

  func testTableResizeGuidesMatchAnImageAndDisappearAfterCommit() async throws {
    let source =
      "# 크기 조절\n\n<!-- folio-table: {\"width\":480} -->\n| 항목 | 담당 |\n| --- | --- |\n| 검토 | 디자인 |\n\n![[예시.png|640]]"
    window.setContentSize(NSSize(width: 1660, height: 880))
    model.preferences.contentWidth = .narrow
    try await open(
      [("정렬.md", Data(source.utf8)), ("예시.png", picture(.systemOrange))], first: "정렬.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(400))
    let editor = try XCTUnwrap(model.visual)
    let host = try XCTUnwrap(window.contentView)
    let field = try XCTUnwrap(textViews(host).first { $0.string == "디자인" })
    let frame = field.convert(field.bounds, to: nil)
    let x = frame.maxX + 11
    let y = window.frame.height - frame.minY + 9
    let point = x + 77
    try mouse(.leftMouseDown, x, y)
    try mouse(.leftMouseDragged, point, y)
    try await capture("Resize-Table")
    XCTAssertEqual(editor.document.markdown, source)
    let during = try bitmap()
    try mouse(.leftMouseUp, point, y)
    try await Task.sleep(for: .milliseconds(250))
    let table = try XCTUnwrap(editor.document.blocks.first { $0.table != nil })
    XCTAssertEqual(table.tableFormat.width, 640)
    let after = try bitmap()
    let scale = CGFloat(after.pixelsWide) / host.bounds.width
    let edge = Int((x + 80) * scale)
    let row = Int(86 * scale)
    let changes = ((edge - 5)...(edge + 5)).filter { col in
      guard let a = during.colorAt(x: col, y: row)?.usingColorSpace(.sRGB),
        let b = after.colorAt(x: col, y: row)?.usingColorSpace(.sRGB)
      else { return false }
      return abs(a.redComponent - b.redComponent) > 0.14
    }
    XCTAssertFalse(
      changes.isEmpty, "The active guide must reach above the block and disappear on release")
    XCTAssertEqual(editor.nearbyWidths(for: try XCTUnwrap(editor.document.blocks.last?.id)), [640])
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testTheLinesAboveTheFootersMeetAcrossAllColumns() async throws {
    model.preferences.showFolders = true
    try await open(
      [("메모.md", Data("# 메모\n\n본문".utf8)), ("깨진 글.md", Data([0xB0, 0xA1, 0xFF]))], first: "메모.md")
    XCTAssertEqual(model.snapshot.unavailable, 1)
    for (width, folders) in [(230.0, true), (292, true), (410, true), (292, false)] {
      model.preferences.listWidth = width
      model.preferences.showFolders = folders
      try await capture("Footer-\(Int(width))" + (folders ? "" : "-NoFolders"))
      let image = try bitmap()
      let scale = CGFloat(image.pixelsWide) / window.frame.width
      let list = folders ? model.preferences.folderWidth : 0
      let row = Int((window.frame.height - ToolbarMetrics.footer) * scale) - 1
      func line(_ x: CGFloat) -> Int? {
        func brightness(_ y: Int) -> CGFloat {
          image.colorAt(x: Int(x * scale), y: y)?.usingColorSpace(.sRGB)?.brightnessComponent ?? 0
        }
        return (row - 6...row + 6).first { brightness($0) < brightness($0 - 3) - 0.02 }
      }
      let expected = try XCTUnwrap(line(list + width + 300))
      for x in stride(from: list + 30, to: list + width - 10, by: 40) {
        XCTAssertEqual(line(x), expected, "list \(width), x \(x)")
      }
      if folders { XCTAssertEqual(line(40), expected) }
    }
  }

  private func noteRow(_ path: String) throws -> NoteRowInput.Row {
    func row(in view: NSView) -> NoteRowInput.Row? {
      if let row = view as? NoteRowInput.Row, row.path == path { return row }
      for child in view.subviews {
        if let match = row(in: child) { return match }
      }
      return nil
    }
    return try XCTUnwrap(row(in: XCTUnwrap(window.contentView)))
  }

  private func clickNote(_ path: String, modifiers: NSEvent.ModifierFlags = []) async throws {
    let row = try noteRow(path)
    let frame = row.convert(row.bounds, to: nil)
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      try mouse(type, frame.midX, window.frame.height - frame.midY, modifiers: modifiers)
      try await Task.sleep(for: .milliseconds(40))
    }
  }

  private func openTabSamples() async throws {
    try await open(
      [
        ("계획.md", Data("# 주말 계획\n\n## 일정\n\n오전에는 산책을 하고 점심을 먹는다.\n\n## 준비물\n\n- 물병\n- 카메라".utf8)),
        ("교통.md", Data("# 기차 시간표\n\n## 토요일\n\n서울역에서 9시 30분에 출발한다.\n\n## 일요일\n\n오후 6시에 돌아온다.".utf8)),
        ("영수증.md", Data("# 여행 경비\n\n기차표 45,000원".utf8)),
      ], first: "계획.md")
  }

  func testCommandClickOpensOnlyOneEditableNoteAndSavesOnClose() async throws {
    try await openTabSamples()
    try await clickNote("교통.md", modifiers: .command)
    for _ in 0..<100 where model.noteWindows.isEmpty {
      try await Task.sleep(for: .milliseconds(20))
    }
    let separate = try XCTUnwrap(model.noteWindows.first)
    XCTAssertEqual(model.current, "계획.md")
    XCTAssertEqual(separate.model.current, "교통.md")
    XCTAssertEqual(separate.model.mode, .visual)
    XCTAssertNotNil(separate.model.visual)
    XCTAssertNil(model.listSelection.paths)
    try await capture("Window-Note", of: separate.window)
    let host = try XCTUnwrap(separate.window.contentView)
    func containsLibrary(_ view: NSView) -> Bool {
      view is NoteRowInput.Row || view is FolderButton.Row
        || view.subviews.contains(where: containsLibrary)
    }
    XCTAssertFalse(containsLibrary(host))
    try await clickNote("교통.md", modifiers: .command)
    XCTAssertEqual(model.noteWindows.count, 1)
    let field = try XCTUnwrap(textViews(host).first { $0.string.hasPrefix("서울역") })
    XCTAssertTrue(field.isEditable)
    let old = try XCTUnwrap(separate.model.session?.text)
    field.insertText("변경 ", replacementRange: NSRange(location: 0, length: 0))
    let edited = old.replacingOccurrences(of: "서울역", with: "변경 서울역")
    XCTAssertEqual(separate.model.session?.text, edited)
    separate.window.performClose(nil)
    for _ in 0..<120 where !model.noteWindows.isEmpty {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertTrue(model.noteWindows.isEmpty)
    XCTAssertEqual(try model.vault?.read("교통.md").text, edited)
    XCTAssertEqual(model.current, "계획.md")
  }

  func testFoldedOutlineCanReopenBesideTheListDivider() async throws {
    try await openTabSamples()
    let prefs = model.preferences
    prefs.outlinePosition = .left
    prefs.outlineWidth = 200
    try await Task.sleep(for: .milliseconds(240))
    func drag(_ from: CGFloat, _ to: CGFloat) async throws {
      try mouse(.leftMouseDown, from, 415)
      for step in 1...8 {
        try mouse(.leftMouseDragged, from + (to - from) * CGFloat(step) / 8, 415)
        try await Task.sleep(for: .milliseconds(25))
      }
      try mouse(.leftMouseUp, to, 415)
      try await Task.sleep(for: .milliseconds(180))
    }
    let list = prefs.listWidth
    try await drag(list + 200, list + 2)
    XCTAssertTrue(prefs.outlineFolded)
    try await capture("Folded-Left")
    XCTAssertEqual(try page().frame.width, window.frame.width - list, accuracy: 1)
    try await drag(list + 12, list + 100)
    XCTAssertFalse(prefs.outlineFolded)
    XCTAssertEqual(prefs.listWidth, list)
    XCTAssertEqual(try page().frame.width, window.frame.width - list - 200, accuracy: 1)
    prefs.outlinePosition = .right
    try await Task.sleep(for: .milliseconds(180))
    let edge = window.frame.width
    try await drag(edge - 200, edge - 1)
    try await capture("Folded-Right")
    XCTAssertTrue(prefs.outlineFolded)
    try await drag(edge - 12, edge - 96)
    XCTAssertFalse(prefs.outlineFolded)
    XCTAssertEqual(prefs.outlineWidth, 200)
  }

  func testDetachingTheCurrentNoteKeepsOneEditorAndRestoresItWhenClosed() async throws {
    try await openTabSamples()
    let original = try XCTUnwrap(model.session?.text)
    model.session?.edit(original + "\n추가")
    await model.openNoteWindow("계획.md")
    let separate = try XCTUnwrap(model.noteWindows.first)
    XCTAssertEqual(separate.model.session?.text, original + "\n추가")
    XCTAssertNil(model.current)
    await model.select("계획.md")
    XCTAssertNil(model.current)
    XCTAssertEqual(model.noteWindows.count, 1)
    separate.model.session?.edit(original + "\n분리한 창")
    separate.window.performClose(nil)
    try await settle(on: "계획.md")
    XCTAssertEqual(model.session?.text, original + "\n분리한 창")
    XCTAssertTrue(model.noteWindows.isEmpty)
  }

  func testSeparateWindowRefusesToCloseOrSwitchVaultOnConflict() async throws {
    try await openTabSamples()
    let item = try XCTUnwrap(model.activeVault)
    await model.openNoteWindow("교통.md")
    let separate = try XCTUnwrap(model.noteWindows.first)
    let disk = try item.vault.read("교통.md")
    separate.model.session?.edit("새 창에서 편집")
    _ = try item.vault.save("교통.md", text: "외부 편집", expectedVersion: disk.version)
    separate.window.performClose(nil)
    for _ in 0..<100 where !separate.model.showComparison {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertTrue(separate.model.showComparison)
    XCTAssertEqual(model.noteWindows.count, 1)
    let other = base.appending(path: "두번째")
    try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
    await model.connect(other)
    XCTAssertTrue(model.activeVault === item)
    XCTAssertEqual(separate.model.session?.text, "새 창에서 편집")
    XCTAssertEqual(try item.vault.read("교통.md").text, "외부 편집")
    separate.model.showComparison = false
  }

  func testSourceUndoAndCompositionStayInTheFocusedPane() async throws {
    try await openTabSamples()
    await model.openOnRight("교통.md")
    let right = try XCTUnwrap(model.rightPane)
    model.focusPane()
    let leftView = try await pasteTarget(in: .source)
    let original = leftView.string
    leftView.setMarkedText(
      "기차", selectedRange: NSRange(location: 2, length: 0),
      replacementRange: NSRange(location: 0, length: 0))
    await model.newTab()
    XCTAssertEqual(model.tabs.count, 1)
    XCTAssertTrue(leftView.hasMarkedText())
    leftView.unmarkText()
    leftView.insertText("left ", replacementRange: NSRange(location: 0, length: 2))
    leftView.breakUndoCoalescing()
    try await Task.sleep(for: .milliseconds(100))
    let editedLeft = leftView.string
    XCTAssertEqual(editedLeft, "left " + original)
    right.focusPane()
    right.setMode(.source)
    try await Task.sleep(for: .milliseconds(350))
    XCTAssertTrue(right.editor.focus())
    let rightView = try XCTUnwrap(window.firstResponder as? NSTextView)
    XCTAssertFalse(rightView === leftView)
    let oldRight = rightView.string
    rightView.insertText("right ", replacementRange: NSRange(location: 0, length: 0))
    rightView.breakUndoCoalescing()
    try await Task.sleep(for: .milliseconds(100))
    let editedRight = rightView.string
    XCTAssertEqual(editedRight, "right " + oldRight)
    model.focusPane()
    XCTAssertTrue(model.editor.focus())
    try XCTUnwrap(leftView.undoManager).undo()
    try await Task.sleep(for: .milliseconds(150))
    XCTAssertNotEqual(leftView.string, editedLeft)
    XCTAssertEqual(rightView.string, editedRight)
    XCTAssertEqual(right.session?.text, editedRight)
    XCTAssertEqual(model.session?.text, leftView.string)
  }

  func testClosingAWindowWithDirtyDraftAndRecoveringAdditionalSessions() async throws {
    try await openTabSamples()
    let vault = try XCTUnwrap(model.vault)
    let folder = base.appending(path: "Recovery")
    let extra = NoteSession(vault: vault, recoveryDirectory: folder, additionalDraftID: UUID())
    extra.open(try vault.read("교통.md"))
    let lock = try vault.acquireEditLock("교통.md")
    extra.edit("# 복구할 기차 시간표")
    extra.waitForRecovery()
    withExtendedLifetime(lock) {}
    await model.disconnect()
    XCTAssertNil(model.session)
    await model.connect(vault.root, preferred: "계획.md")
    try await settle(on: "계획.md")
    let recovered = try XCTUnwrap(model.noteWindows.first?.model)
    XCTAssertTrue(recovered.showComparison)
    XCTAssertEqual(recovered.session?.text, "# 복구할 기차 시간표")
    XCTAssertTrue(recovered.session?.dirty == true)
    XCTAssertEqual(model.current, "계획.md")
    let saved = await recovered.session?.saveCopy()
    XCTAssertEqual(saved, true)
    recovered.session?.waitForRecovery()
    recovered.showComparison = false
    XCTAssertTrue(
      try NoteSession.additionalDraftIDs(vault: vault, recoveryDirectory: folder).isEmpty)
    XCTAssertTrue(try vault.read("교통.md").text.hasPrefix("# 기차 시간표"))
  }

  func testSourceTabRestoresSelectionWithoutRevertingAnotherEditorsChanges() async throws {
    try await openTabSamples()
    let first = model.currentTab.id
    let field = try await pasteTarget(in: .source)
    let range = NSRange(location: 2, length: 2)
    field.setSelectedRange(range)
    await model.newTab(opening: "교통.md")
    let vault = try XCTUnwrap(model.vault)
    let original = try vault.read("계획.md")
    let updated = original.text + "\n추가"
    _ = try vault.save("계획.md", text: updated, expectedVersion: original.version)
    await model.selectTab(first)
    try await Task.sleep(for: .milliseconds(400))
    XCTAssertEqual(model.mode, .source)
    XCTAssertEqual(model.editor.text, updated)
    XCTAssertEqual(model.editor.selection, range)
  }

  func testNewTabFromShortcutAndListSelection() async throws {
    try await openTabSamples()
    let delegate = AppDelegate(preferences: model.preferences)
    delegate.mainWindow = window
    delegate.workspace = model
    let event = try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil,
        characters: "t", charactersIgnoringModifiers: "t", isARepeat: false, keyCode: 17))
    XCTAssertNil(delegate.monitor(event))
    for _ in 0..<100 where model.tabs.count != 2 {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertEqual(model.tabs.count, 2)
    XCTAssertEqual(model.tabIndex, 1)
    XCTAssertNil(model.current)
    try await capture("Tab-Empty")
    try await clickNote("교통.md")
    try await settle(on: "교통.md")
    try await capture("Tab-Two")
    XCTAssertEqual(model.tabs.count, 2)
    try await click(model.preferences.listWidth + 42, 69)
    try await settle(on: "계획.md")
    XCTAssertEqual(model.tabIndex, 0)
    XCTAssertEqual(try model.vault?.scan().files.count, 3)
  }

  private func tabInput(_ id: UUID) throws -> TabInput.TabView {
    func find(in view: NSView) -> TabInput.TabView? {
      if let tab = view as? TabInput.TabView, tab.id == id { return tab }
      for child in view.subviews {
        if let found = find(in: child) { return found }
      }
      return nil
    }
    return try XCTUnwrap(find(in: XCTUnwrap(window.contentView)))
  }

  private func dragTab(_ id: UUID, to point: CGPoint, preview: String? = nil, cancel: Bool = false)
    async throws
  {
    let tab = try tabInput(id)
    let frame = tab.convert(tab.bounds, to: nil)
    let y = window.frame.height - frame.midY
    try mouse(.leftMouseDown, frame.midX, y)
    for step in 1...5 {
      let fraction = Double(step) / 5
      try mouse(
        .leftMouseDragged, frame.midX + fraction * (point.x - frame.midX),
        y + fraction * (point.y - y))
      try await Task.sleep(for: .milliseconds(30))
    }
    if let preview { try await capture(preview) }
    if cancel {
      let delegate = AppDelegate(preferences: model.preferences)
      delegate.mainWindow = window
      delegate.workspace = model
      let event = try XCTUnwrap(
        NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil,
          characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53
        ))
      XCTAssertNil(delegate.monitor(event))
    }
    try mouse(.leftMouseUp, point.x, point.y)
    try await Task.sleep(for: .milliseconds(350))
    XCTAssertNil(model.draggingTab)
  }

  func testTabDragsSplitCancelAndDetachWithoutDuplicatingFiles() async throws {
    try await openTabSamples()
    let first = model.currentTab.id
    await model.newTab(opening: "교통.md")
    let second = model.currentTab.id
    try await Task.sleep(for: .milliseconds(250))
    let edge = CGPoint(x: window.frame.width - 60, y: 290)
    try await dragTab(second, to: edge, cancel: true)
    XCTAssertEqual(model.tabs.count, 2)
    XCTAssertNil(model.rightPane)
    XCTAssertTrue(model.noteWindows.isEmpty)
    try await dragTab(second, to: edge, preview: "Tab-Drag-Split")
    let right = try XCTUnwrap(model.rightPane)
    XCTAssertEqual(right.current, "교통.md")
    XCTAssertEqual(model.currentTab.id, first)
    XCTAssertEqual(model.current, "계획.md")
    try await dragTab(
      second, to: CGPoint(x: window.frame.width + 60, y: 300), preview: "Tab-Drag-Window")
    XCTAssertNil(model.rightPane)
    let editor = try XCTUnwrap(model.noteWindows.first)
    XCTAssertEqual(editor.model.current, "교통.md")
    XCTAssertEqual(editor.model.mode, .visual)
    XCTAssertEqual(model.current, "계획.md")
    XCTAssertEqual(try model.vault?.scan().files.count, 3)
    editor.window.performClose(nil)
  }

  func testPDFTabDragAndFullHeightResizeBesideTheScrollBar() async throws {
    let pdf = try PDFReaderTests.samplePDF()
    let note = "# 여행 계획\n\n## 첫째 날\n\n시내를 걸어 다닌다.\n\n## 둘째 날\n\n기차를 탄다."
    window.setContentSize(NSSize(width: 1510, height: 850))
    try await open([("여행.pdf", pdf), ("계획.md", Data(note.utf8))], first: "여행.pdf")
    let page = try XCTUnwrap(model.pdf)
    page.go(to: 2)
    let pdfID = model.currentTab.id
    await model.newTab(opening: "계획.md")
    try await Task.sleep(for: .milliseconds(300))
    try await dragTab(pdfID, to: CGPoint(x: 344, y: 300))
    XCTAssertEqual(model.current, "여행.pdf")
    XCTAssertEqual(model.pdf?.pageNumber, 2)
    XCTAssertEqual(model.rightPane?.current, "계획.md")
    try await capture("Split-PDF")
    let host = try XCTUnwrap(window.contentView)
    func divider(in view: NSView) -> SplitDividerView? {
      if let match = view as? SplitDividerView { return match }
      for child in view.subviews {
        if let found = divider(in: child) { return found }
      }
      return nil
    }
    let grip = try XCTUnwrap(divider(in: host))
    for (offset, y, delta) in [(-5.0, 160.0, 75.0), (5.0, 690.0, -94.0)] {
      let frame = grip.convert(grip.bounds, to: nil)
      let x = frame.midX + offset
      let location = CGPoint(x: x, y: window.frame.height - y)
      XCTAssertIdentical(host.hitTest(location), grip)
      try mouse(.leftMouseDown, x, y)
      for step in 1...6 {
        try mouse(.leftMouseDragged, x + delta * Double(step) / 6, y)
        try await Task.sleep(for: .milliseconds(25))
      }
      if offset < 0 { try await capture("Split-PDF-Resize") }
      try mouse(.leftMouseUp, x + delta, y)
      try await Task.sleep(for: .milliseconds(130))
      XCTAssertEqual(grip.convert(grip.bounds, to: nil).midX, frame.midX + delta, accuracy: 1)
    }
    window.appearance = NSAppearance(named: .darkAqua)
    window.setContentSize(NSSize(width: 840, height: 540))
    try await capture("Split-PDF-Narrow")
    let old = try XCTUnwrap(model.pdf)
    let currentPage = old.pageNumber
    try await dragTab(pdfID, to: CGPoint(x: 400, y: 320))
    let separate = try XCTUnwrap(model.noteWindows.first)
    XCTAssertEqual(separate.model.current, "여행.pdf")
    XCTAssertEqual(separate.model.pdf?.pageNumber, currentPage)
    XCTAssertEqual(model.current, "계획.md")
    XCTAssertNil(model.rightPane)
    try await capture("Detached-PDF", of: separate.window)
    let field = try await pasteTarget(in: .source)
    field.setMarkedText(
      "기차", selectedRange: NSRange(location: 2, length: 0),
      replacementRange: NSRange(location: 0, length: 0))
    let delegate = AppDelegate(preferences: model.preferences)
    delegate.mainWindow = window
    delegate.workspace = model
    let zoom = try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: separate.window.windowNumber,
        context: nil, characters: "=", charactersIgnoringModifiers: "=", isARepeat: false,
        keyCode: 24))
    let reader = try XCTUnwrap(separate.model.pdf)
    let scale = reader.scale
    XCTAssertNil(delegate.monitor(zoom))
    XCTAssertGreaterThan(reader.scale, scale)
    XCTAssertTrue(field.hasMarkedText())
    field.unmarkText()
    XCTAssertEqual(try model.vault?.readPDF("여행.pdf"), pdf)
    separate.window.performClose(nil)
  }

  private func noteDropTarget(in view: NSView) -> NoteSplitDrop.DropView? {
    if let drop = view as? NoteSplitDrop.DropView { return drop }
    for child in view.subviews {
      if let match = noteDropTarget(in: child) { return match }
    }
    return nil
  }

  func testListAndTabDragsPreviewTheSameRightPane() async throws {
    window.setContentSize(NSSize(width: 840, height: 540))
    window.appearance = NSAppearance(named: .aqua)
    try await openTabSamples()
    await model.newTab(opening: "교통.md")
    try await Task.sleep(for: .milliseconds(300))
    let item = try XCTUnwrap(model.activeVault)
    let file = try XCTUnwrap(model.rows.all["영수증.md"])
    let drag = LocalDrag()
    defer { drag.draggingPasteboard.releaseGlobally() }
    drag.draggingDestinationWindow = window
    drag.draggingSource = FolderDragSource(model: model, item: item, path: file.path, files: [file])
    let host = try XCTUnwrap(window.contentView)
    let tab = try tabInput(model.currentTab.id)
    let bar = tab.convert(tab.bounds, to: nil)
    let pane = try XCTUnwrap(model.paneRegion)
    let area = pane.convert(pane.bounds, to: nil)
    let plain = try bitmap()
    model.draggingNote = file.path
    try await Task.sleep(for: .milliseconds(150))
    let drop = try XCTUnwrap(noteDropTarget(in: host))
    let target = drop.convert(drop.bounds, to: nil)
    let inside = CGPoint(x: target.minX + 2, y: area.midY)
    let outside = CGPoint(x: target.minX - 2, y: area.midY)
    XCTAssertEqual(TabDrag.destination(at: inside, from: model, bar: bar), .right)
    XCTAssertEqual(TabDrag.destination(at: outside, from: model, bar: bar), .window)
    let top = CGPoint(x: target.midX, y: target.maxY - 2)
    XCTAssertEqual(TabDrag.destination(at: top, from: model, bar: bar), .right)
    XCTAssertFalse(target.contains(CGPoint(x: target.midX, y: bar.midY)))
    drag.draggingLocation = CGPoint(x: target.midX, y: area.midY)
    XCTAssertEqual(drop.draggingEntered(drag), .move)
    try await capture("Split-List-Active")
    let list = try bitmap()
    drop.draggingExited(drag)
    model.draggingNote = nil
    try await Task.sleep(for: .milliseconds(250))

    let x = target.midX
    let y = window.frame.height - area.midY
    try mouse(.leftMouseDown, bar.midX, window.frame.height - bar.midY)
    try mouse(.leftMouseDragged, x, y)
    XCTAssertEqual(model.draggingTab?.destination, .right)
    try await capture("Split-Tab-Active")
    let tabs = try bitmap()
    try mouse(.leftMouseUp, x, y)
    try await Task.sleep(for: .milliseconds(350))
    let right = try XCTUnwrap(model.rightPane?.paneRegion)
    let result = right.convert(right.bounds, to: nil)
    let scale = CGFloat(plain.pixelsWide) / window.frame.width
    func changedColumns(_ image: NSBitmapImageRep) throws -> [Int] {
      let row = plain.pixelsHigh / 3
      return try (Int(area.minX)..<Int(area.maxX)).filter { column in
        let pixel = Int(CGFloat(column) * scale)
        let a = try XCTUnwrap(plain.colorAt(x: pixel, y: row))
        let b = try XCTUnwrap(image.colorAt(x: pixel, y: row))
        return abs(a.redComponent - b.redComponent) + abs(a.greenComponent - b.greenComponent)
          + abs(a.blueComponent - b.blueComponent) > 0.04
      }
    }
    let fromList = try changedColumns(list)
    let fromTab = try changedColumns(tabs)
    XCTAssertEqual(try XCTUnwrap(fromList.first), try XCTUnwrap(fromTab.first), accuracy: 1)
    XCTAssertEqual(try XCTUnwrap(fromList.last), try XCTUnwrap(fromTab.last), accuracy: 1)
    XCTAssertEqual(fromList.count, fromTab.count, accuracy: 2)
    XCTAssertEqual(CGFloat(try XCTUnwrap(fromList.first)), result.minX, accuracy: 10)
    XCTAssertEqual(CGFloat(try XCTUnwrap(fromList.last)), result.maxX, accuracy: 10)
    XCTAssertGreaterThan(CGFloat(fromList.count), result.width - 20)

    model.draggingNote = file.path
    try await Task.sleep(for: .milliseconds(180))
    let existing = try XCTUnwrap(noteDropTarget(in: host))
    let existingTarget = existing.convert(existing.bounds, to: nil)
    XCTAssertEqual(existingTarget.minX, result.minX, accuracy: 1)
    XCTAssertEqual(existingTarget.maxX, result.maxX, accuracy: 1)
    model.draggingNote = nil

    await model.closeRightPane()
    await model.newTab(opening: "교통.md")
    window.appearance = NSAppearance(named: .darkAqua)
    window.setContentSize(NSSize(width: 1660, height: 820))
    model.draggingNote = file.path
    try await capture("Split-List-Wide")
    let wide = try XCTUnwrap(model.paneRegion)
    let frame = wide.convert(wide.bounds, to: nil)
    let rightCenter = CGPoint(x: frame.minX + 0.75 * frame.width, y: frame.midY)
    let wideDrop = try XCTUnwrap(noteDropTarget(in: host))
    XCTAssertTrue(wideDrop.convert(wideDrop.bounds, to: nil).contains(rightCenter))
    let wideTab = try tabInput(model.currentTab.id)
    let wideBar = wideTab.convert(wideTab.bounds, to: nil)
    XCTAssertEqual(TabDrag.destination(at: rightCenter, from: model, bar: wideBar), .right)
    XCTAssertEqual(
      TabDrag.destination(at: CGPoint(x: frame.midX, y: frame.midY), from: model, bar: wideBar),
      .window)
    model.draggingNote = nil
  }

  func testDroppingANoteSplitsTheDocumentWithoutMovingFiles() async throws {
    try await openTabSamples()
    let item = try XCTUnwrap(model.activeVault)
    let path = "교통.md"
    let drag = LocalDrag()
    defer { drag.draggingPasteboard.releaseGlobally() }
    drag.draggingDestinationWindow = window
    let file = try XCTUnwrap(model.rows.all[path])
    drag.draggingSource = FolderDragSource(model: model, item: item, path: path, files: [file])
    model.draggingNote = path
    try await capture("Split-Drop")
    let drop = try XCTUnwrap(noteDropTarget(in: XCTUnwrap(window.contentView)))
    let rect = drop.convert(drop.bounds, to: nil)
    XCTAssertEqual(rect.maxX, window.frame.width, accuracy: 1)
    XCTAssertGreaterThan(rect.minX, window.frame.width / 2)
    drag.draggingLocation = NSPoint(x: rect.midX, y: rect.midY)
    XCTAssertEqual(drop.draggingEntered(drag), .move)
    XCTAssertTrue(drop.performDragOperation(drag))
    model.draggingNote = nil
    for _ in 0..<100 where model.rightPane == nil {
      try await Task.sleep(for: .milliseconds(20))
    }
    let right = try XCTUnwrap(model.rightPane)
    XCTAssertEqual(model.current, "계획.md")
    XCTAssertEqual(right.current, path)
    XCTAssertTrue(model.focusedPane === right)
    try await capture("Split-Reading")
    let delegate = AppDelegate(preferences: model.preferences)
    delegate.mainWindow = window
    delegate.workspace = model
    func focus(_ pane: Workspace) throws {
      let region = try XCTUnwrap(pane.paneRegion)
      let frame = region.convert(region.bounds, to: nil)
      XCTAssertGreaterThan(frame.width, 200)
      let event = try XCTUnwrap(
        NSEvent.mouseEvent(
          with: .leftMouseDown, location: NSPoint(x: frame.midX, y: frame.midY),
          modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: window.windowNumber,
          context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
      XCTAssertNotNil(delegate.monitor(event))
      XCTAssertTrue(model.focusedPane === pane)
    }
    try focus(model)
    try await clickNote("영수증.md")
    try await settle(on: "영수증.md")
    XCTAssertEqual(right.current, path)
    try focus(right)
    right.setMode(.visual)
    window.appearance = NSAppearance(named: .darkAqua)
    window.setContentSize(NSSize(width: 840, height: 540))
    try await capture("Split-Narrow")
    XCTAssertEqual(try model.vault?.scan().files.count, 3)
    await model.closeRightPane()
    XCTAssertNil(model.rightPane)
    XCTAssertEqual(model.current, "영수증.md")
  }

  func testOutlineResizesFromEitherSideAndRestoresAfterNarrowing() async throws {
    let text = "# 계획\n\n## 길게 작성한 첫 번째 제목과 세부 여행 일정\n\n### 기차 예약"
    try await open([("계획.md", Data(text.utf8))], first: "계획.md")
    let prefs = model.preferences
    prefs.showFolders = false
    var expected = 176.0
    for mode in [DocumentMode.reading, .visual, .source] {
      model.setMode(mode)
      let right = mode != .visual
      prefs.outlinePosition = right ? .right : .left
      try await Task.sleep(for: .milliseconds(500))
      for side in [-6.0, 6.0] {
        let edge = (right ? window.frame.width - expected : prefs.listWidth + expected) + side
        try mouse(.leftMouseDown, edge, 380)
        for step in 1...4 {
          try await Task.sleep(for: .milliseconds(30))
          try mouse(.leftMouseDragged, edge + Double(step) * (right ? -6 : 6), 380)
        }
        try mouse(.leftMouseUp, edge + (right ? -24 : 24), 380)
        try await Task.sleep(for: .milliseconds(120))
        expected += 24
        XCTAssertEqual(try XCTUnwrap(prefs.outlineWidth), expected, accuracy: 1)
      }
      try await capture("Resize-Outline-" + mode.rawValue)
    }
    XCTAssertEqual(
      try XCTUnwrap(Preferences(defaults: prefs.defaults).outlineWidth), expected, accuracy: 1)
    model.setMode(.reading)
    for width in [1000.0, 840, 1260] {
      window.setContentSize(NSSize(width: width, height: 540))
      try await capture("Resize-Outline-\(Int(width))")
      let expectedPanel = width == 840 ? 34 : min(expected, width - prefs.listWidth - 510)
      XCTAssertEqual(try page().frame.width, width - prefs.listWidth - expectedPanel, accuracy: 1)
    }
    XCTAssertEqual(model.session?.text, text)
  }

  func testOutlineNavigatesDuplicateHeadings() async throws {
    let text =
      "# 여행 계획\n\n## 일정\n\n" + String(repeating: "기차와 숙소를 예약합니다.\n\n", count: 100)
      + "## 일정\n\n마지막 날"
    model.preferences.showFolders = true
    try await open([("여행 계획.md", Data(text.utf8))], first: "여행 계획.md")
    try await capture("Outline-Right")
    let rightWidth = try page().frame.width
    try await click(1160, 155)
    XCTAssertGreaterThan(model.pageOffset, 500)
    model.setMode(.source)
    try await capture("Outline-Source")
    try await click(1160, 185)
    XCTAssertEqual(
      model.editor.selection?.location,
      (text as NSString).range(of: "## 일정", options: .backwards).location)
    model.preferences.outlinePosition = .left
    model.setMode(.visual)
    window.appearance = NSAppearance(named: .darkAqua)
    try await capture("Outline-Left")
    XCTAssertEqual(try page().frame.width, rightWidth, accuracy: 1)
    try await click(590, 155)
    XCTAssertGreaterThan(model.pageOffset, 500)
    model.preferences.outlinePosition = .off
    try await capture("Outline-Off")
    XCTAssertGreaterThan(try page().frame.width, rightWidth)
    model.preferences.outlinePosition = .right
    window.setContentSize(NSSize(width: 840, height: 540))
    try await capture("Outline-Narrow")
    XCTAssertEqual(model.session?.text, text)
  }

  func testHeadingsFoldFromTheMarginInBothModesAndOpenForLinksAndTheCursor() async throws {
    let text =
      "# 접속 방법\n\n도입 문장.\n\n## 1번 경로\n\n첫 경로의 본문.\n\n### 세부\n\n깊은 본문.\n\n## 2번 경로\n\n둘째 경로의 본문.\n"
    model.preferences.showFolders = true
    try await open(
      [("경로.md", Data(text.utf8)), ("다른.md", Data("# 다른".utf8))], first: "경로.md")
    func rows() throws -> Int { try inkRows().count }
    func folded() -> Set<String> { model.foldedHeadings(in: "경로.md") }

    let open = try inkRows()
    XCTAssertEqual(open.count, 8)
    let left = Double(try pageLeft())
    let heading = Double(open[2])
    let margin = CGPoint(x: left - 13, y: heading)
    let plain = try ink(around: margin)
    let host = try XCTUnwrap(window.contentView)
    let hover = try XCTUnwrap(
      NSEvent.mouseEvent(
        with: .mouseMoved, location: NSPoint(x: left + 60, y: window.frame.height - heading),
        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)
    )
    // Moving the real pointer meanwhile ends the hover, so point again until the arrow is drawn.
    for _ in 0..<20 {
      host.mouseEntered(with: hover)
      host.mouseMoved(with: hover)
      try await Task.sleep(for: .milliseconds(60))
      if try ink(around: margin) > 5 { break }
    }
    XCTAssertEqual(plain, 0)
    XCTAssertGreaterThan(try ink(around: margin), 5, "the arrow appears beside the heading")
    try await click(left - 13, heading)
    try await capture("Fold-Reading")
    XCTAssertEqual(folded(), ["1 2 1번 경로"])
    XCTAssertEqual(try rows(), 5, "the section and its subsection are hidden")

    model.setMode(.visual)
    try await capture("Fold-Visual")
    XCTAssertEqual(try rows(), 5)
    let editor = try XCTUnwrap(model.visual)
    func block(_ content: String) throws -> Int {
      try XCTUnwrap(editor.document.blocks.first { $0.content == content }).id
    }
    editor.move(from: try block("1번 경로"), forward: true)
    XCTAssertEqual(editor.activeBlock, try block("2번 경로"), "arrow keys pass over the section")
    editor.edit(try block("1번 경로")) { $0.setContent("첫 경로") }
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertEqual(folded(), ["1 2 첫 경로"], "a new title keeps the section folded")
    await model.select("다른.md")
    await model.select("경로.md")
    XCTAssertEqual(folded(), ["1 2 첫 경로"])
    XCTAssertEqual(
      try model.vault?.read("경로.md").text, text.replacing("1번 경로", with: "첫 경로"),
      "folding never reaches the file")

    await model.select("경로.md", fragment: "세부")
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(folded(), [], "a link opens the section it leads to")
    model.setFoldedHeadings(["1 2 첫 경로"], in: "경로.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(300))
    let visual = try XCTUnwrap(model.visual)
    visual.focus(try XCTUnwrap(visual.document.blocks.first { $0.content == "깊은 본문." }).id)
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(folded(), [])
    XCTAssertEqual((window.firstResponder as? NSTextView)?.string, "깊은 본문.")
  }

  private func pageLeft() throws -> CGFloat {
    let columns = model.preferences.folderWidth + model.preferences.listWidth
    let page = window.frame.width - columns
    let width = min(page, model.preferences.contentWidth.points)
    return columns + (page - width) / 2 + NoteTypography.horizontalInset
  }

  private func ink(around point: CGPoint) throws -> Int {
    let image = try bitmap()
    let scale = CGFloat(image.pixelsWide) / window.frame.width
    return (-8...8).reduce(0) { total, dx in
      total
        + (-8...8).count { dy in
          let color = image.colorAt(
            x: Int((point.x + CGFloat(dx)) * scale), y: Int((point.y + CGFloat(dy)) * scale))
          return (color?.usingColorSpace(.sRGB)?.brightnessComponent ?? 1) < 0.75
        }
    }
  }

  /// The middle of every line of text on the page, below the date.
  private func inkRows() throws -> [Int] {
    let image = try bitmap()
    let scale = CGFloat(image.pixelsWide) / window.frame.width
    let left = try pageLeft()
    var rows = [Int]()
    var start: Int?
    for y in 100..<Int(window.frame.height - 60) {
      let isInk = stride(from: left, to: left + 60, by: 1).contains { x in
        guard
          let color = image.colorAt(x: Int(x * scale), y: Int(CGFloat(y) * scale))?
            .usingColorSpace(.sRGB)
        else { return false }
        return color.brightnessComponent < 0.6
      }
      if isInk, start == nil { start = y }
      if !isInk, let first = start {
        if y - first > 4 { rows.append((first + y) / 2) }
        start = nil
      }
    }
    return rows
  }

  func testImageResizeGuidesSnapToTableWidth() async throws {
    let source =
      "# 이미지 맞추기\n\n<!-- folio-table: {\"width\":640} -->\n| 항목 | 담당 |\n| --- | --- |\n| 검토 | 디자인 |\n\n![[예시.png|480]]"
    window.setContentSize(NSSize(width: 1370, height: 850))
    model.preferences.contentWidth = .narrow
    try await open(
      [("너비.md", Data(source.utf8)), ("예시.png", picture(.systemOrange))], first: "너비.md")
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(550))
    let editor = try XCTUnwrap(model.visual)
    let page = try bitmap()
    let scale = CGFloat(page.pixelsWide) / window.frame.width
    let y: CGFloat = 415
    let imagePixels = (Int(320 * scale)..<page.pixelsWide).filter { x in
      guard let color = page.colorAt(x: x, y: Int(y * scale))?.usingColorSpace(.sRGB) else {
        return false
      }
      return color.redComponent - color.blueComponent > 0.5
    }
    let x = CGFloat(try XCTUnwrap(imagePixels.last)) / scale - 10
    try mouse(.mouseMoved, x, y)
    try await Task.sleep(for: .milliseconds(150))
    try mouse(.leftMouseDown, x, y)
    for i in 1...4 {
      try mouse(.leftMouseDragged, x + CGFloat(i * 19), y)
      try await Task.sleep(for: .milliseconds(30))
    }
    try await capture("Resize-Image")
    XCTAssertEqual(editor.document.markdown, source)
    try mouse(.leftMouseUp, x + 76, y)
    try await Task.sleep(for: .milliseconds(250))
    XCTAssertEqual(editor.document.blocks.last?.imageWidth, 640)
    XCTAssertNil(model.gallery)
    editor.undo.undo()
    XCTAssertEqual(editor.document.markdown, source)
  }

  func testSwitchingModesKeepsThePlaceAndOpensInTheChosenMode() async throws {
    let long = (1...80).map { "## 제목 \($0)\n\n문단 \($0)은 한 줄이다." }.joined(separator: "\n\n")
    try await open([("긴글.md", Data(long.utf8)), ("다음.md", Data("# 다음".utf8))], first: "긴글.md")
    func offset() throws -> CGFloat { try page().contentView.bounds.minY }
    try await scrollPage(to: 1800)
    try await Task.sleep(for: .milliseconds(300))
    let before = try offset()
    model.perform(.preview)
    try await Task.sleep(for: .milliseconds(500))
    XCTAssertEqual(model.mode, .visual)
    XCTAssertEqual(try offset(), before, accuracy: 30)
    model.preferences.defaultMode = .visual
    model.selectFromList("다음.md")
    try await settle(on: "다음.md")
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(model.mode, .visual)
    XCTAssertTrue(leavesArrowsToList(window.firstResponder), "opening does not take the arrows")
    model.moveListSelection(-1)
    try await settle(on: "긴글.md")
    XCTAssertEqual(model.mode, .visual)
  }

  func testPinKeyPinsTheOpenNoteAndUnpinsItAgain() async throws {
    try await open(
      [("첫째.md", Data("# 첫째\n".utf8)), ("둘째.md", Data("# 둘째\n".utf8))], first: "둘째.md")
    let action = try XCTUnwrap(
      model.preferences.action(for: Shortcut("p", [.command, .shift])))
    model.perform(action)
    XCTAssertEqual(model.state.pins, ["둘째.md"])
    XCTAssertEqual(model.pinTitle("둘째.md"), L("Unpin"))
    XCTAssertEqual(model.rows.pinnedCount, 1)
    model.perform(action)
    XCTAssertEqual(model.state.pins, [])
  }

  func testDefaultKeysAreUniqueAndChosenKeysWin() {
    let groups = Dictionary(grouping: FolioAction.allCases) { $0.standard.display }
    let shared = groups.values.filter { $0.count > 1 }.map { Set($0) }
    XCTAssertEqual(
      Set(shared),
      [
        Set([.folders, .bold]), Set([.cellFormat, .h1, .tab1]),
        Set([.h2, .tab2]), Set([.h3, .tab3]), Set([.h4, .tab4]),
        Set([.h5, .tab5]), Set([.h6, .tab6]), Set([.newTab, .absoluteReference]),
      ])
    XCTAssertEqual(model.preferences.action(for: Shortcut("t")), .newTab)
    XCTAssertEqual(
      model.preferences.action(for: Shortcut("t"), spreadsheet: true), .absoluteReference)
    XCTAssertEqual(FolioAction.preview.standard.display, "⌘E")
    XCTAssertEqual(FolioAction.focus.standard.display, "⇧⌘R")
    let prefs = model.preferences
    XCTAssertEqual(prefs.action(for: Shortcut("1")), .h1)
    XCTAssertEqual(prefs.action(for: Shortcut("1"), spreadsheet: true), .cellFormat)
    XCTAssertEqual(prefs.action(for: Shortcut("1"), tabNavigation: true), .tab1)
    XCTAssertEqual(prefs.action(for: Shortcut("2"), tabNavigation: true), .tab2)
    XCTAssertEqual(prefs.action(for: Shortcut("9"), tabNavigation: true), .tab9)
    let format = Shortcut("1", [.command, .option])
    XCTAssertEqual(prefs.action(for: format, tabNavigation: true), .h1)
    XCTAssertEqual(prefs.action(for: format, spreadsheet: true, tabNavigation: true), .cellFormat)
    XCTAssertTrue(prefs.help(.h1, tabNavigation: true).contains(format.display))
    XCTAssertTrue(prefs.help(.cellFormat, tabNavigation: true).contains(format.display))
    XCTAssertTrue(prefs.help(.h1).contains("⌘1"))
    prefs.assign(Shortcut("1", [.option, .command]), to: .cellFormat)
    XCTAssertEqual(prefs.action(for: Shortcut("1")), .h1)
    XCTAssertEqual(
      prefs.action(for: Shortcut("1", [.option, .command]), spreadsheet: true), .cellFormat)
    prefs.assign(FolioAction.cellFormat.standard, to: .cellFormat)
    XCTAssertNil(prefs.shortcutError)
    XCTAssertEqual(prefs.action(for: Shortcut("1"), spreadsheet: true), .cellFormat)
    XCTAssertEqual(prefs.action(for: Shortcut("b")), .folders)
    XCTAssertEqual(prefs.action(for: Shortcut("b"), formatting: true), .bold)
    XCTAssertEqual(prefs.action(for: Shortcut("s", [.control, .command])), .folders)
    prefs.assign(Shortcut("j", [.command, .shift]), to: .folders)
    XCTAssertEqual(prefs.action(for: Shortcut("b")), .bold)
    prefs.assign(FolioAction.folders.standard, to: .folders)
    XCTAssertNil(prefs.shortcutError)
    XCTAssertEqual(prefs.action(for: Shortcut("b")), .folders)
    prefs.defaults.set(
      try? JSONEncoder().encode(["bold": Shortcut("e")]), forKey: "shortcuts")
    XCTAssertEqual(Preferences(defaults: prefs.defaults).action(for: Shortcut("e")), .bold)
  }

  func testModesSearchFocusAndSettingsRender() async throws {
    window.appearance = NSAppearance(named: .aqua)
    let body =
      "# 교토 여행\n\n기차는 오전 9시에 출발하고 교토역에서 만난다. 짐은 가볍게 챙기고 우산은 하나만 가져간다. 숙소는 역에서 걸어서 십 분 거리에 있다.\n\n## 준비\n\n- 기차 예약 확인\n- 숙소 주소 저장\n  - 지도에 표시\n- [ ] 우산\n\n1. 역에서 만나기\n2. 기차 타기\n\n> 서두르지 않는다.\n\n```swift\nlet train = 9\nprint(train)\n```\n\n마지막 문단에는 `코드`와 **굵은 글씨**가 있다."
    try await open(
      [
        ("여행.md", Data(body.utf8)), ("기차.md", Data("# 기차 시간표\n\n첫 기차는 6시다.\n마지막 기차는 23시다.".utf8)),
        ("표.html", Data("<p>표".utf8)), ("폴더/메모.md", Data("# 짧은 메모\n\n본문".utf8)),
      ], first: "여행.md")
    model.preferences.showFolders = true
    // A correct NSTextView frame can still draw a line too low after the sidebar changes width.
    func textTops(_ name: String, editable: Bool) async throws -> [CGFloat] {
      let host = try XCTUnwrap(window.contentView)
      let left =
        model.preferences.folderWidth + model.preferences.listWidth + NoteTypography.horizontalInset
      func paragraph() -> RichNativeView? {
        textViews(host).first { view in
          view.string.hasPrefix("기차는 오전") && view.isEditable == editable
            && abs(view.convert(view.bounds, to: nil).minX - left) <= 1
        }
      }
      for _ in 0..<100 where paragraph() == nil {
        try await Task.sleep(for: .milliseconds(10))
      }
      _ = try XCTUnwrap(paragraph())
      let image = try bitmap()
      if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"],
        name.hasSuffix("Initial")
      {
        try XCTUnwrap(image.representation(using: .png, properties: [:])).write(
          to: URL(fileURLWithPath: output).appending(path: name + ".png"))
      }
      let scale = CGFloat(image.pixelsWide) / window.frame.width
      var lines: [CGFloat] = []
      var lastInk = -3
      for y in Int(90 * scale)..<Int(265 * scale) {
        let ink = (Int(left * scale)..<Int((left + 130) * scale)).contains { x in
          guard let color = image.colorAt(x: x, y: y) else { return false }
          return color.redComponent < 0.66 && color.greenComponent < 0.66
            && color.blueComponent < 0.66
        }
        if ink {
          if y - lastInk > 2 { lines.append(CGFloat(y) / scale) }
          lastInk = y
        }
      }
      XCTAssertEqual(lines.count, 4, "\(name) \(lines)")
      return lines
    }
    let readingInitial = try await textTops("New-Reading-Initial", editable: false)
    try await capture("New-Reading")
    let reading = try await textTops("New-Reading", editable: false)
    model.setMode(.visual)
    let editingInitial = try await textTops("New-Visual-Initial", editable: true)
    try await capture("New-Visual")
    let editing = try await textTops("New-Visual", editable: true)
    XCTAssertEqual(
      readingInitial, editingInitial, "Title, two paragraph lines and subheading at first layout")
    XCTAssertEqual(reading, editing, "Title, two paragraph lines and subheading after settling")
    XCTAssertEqual(readingInitial, reading)
    XCTAssertEqual(editingInitial, editing)
    model.setMode(.source)
    try await capture("New-Source")
    model.setMode(.reading)
    model.focusMode = true
    try await capture("New-Focus")
    model.focusMode = false
    model.search = .vault
    try await Task.sleep(for: .milliseconds(200))
    func field(_ view: NSView) -> NSTextField? {
      if let field = view as? NSTextField, field.isEditable { return field }
      return view.subviews.lazy.compactMap(field).first
    }
    let input = try XCTUnwrap(field(XCTUnwrap(window.contentView)))
    input.stringValue = "기차"
    input.delegate?.controlTextDidChange?(
      Notification(name: NSControl.textDidChangeNotification, object: input))
    try await capture("New-Search")
    model.search = nil

    for page in SettingsPage.allCases {
      let settings = SettingsWindow(model: model, installer: AgentInstaller(home: base))
      settings.contentView = NSHostingView(
        rootView: SettingsView(
          model: model, installer: AgentInstaller(home: base.appending(path: "home")), page: page))
      settings.orderBackOnBuiltInDisplay()
      try await capture("Settings-" + String(describing: page), of: settings)
      settings.close()
    }
  }
}
