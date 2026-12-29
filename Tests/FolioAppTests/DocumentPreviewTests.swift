import AppKit
import FolioCore
import FolioEditor
import FolioStrings
import PDFKit
import QuickLookUI
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class DocumentPreviewTests: XCTestCase {
  private var model: Workspace!
  private var folder: URL!
  private var vault: Vault!
  private var window: NSWindow!
  private var domain = ""
  private var opened: [URL] = []
  private let note = "일정/교토.md"
  private let path = "자료/일정 #1.pdf"

  override func setUp() async throws {
    _ = NSApplication.shared
    domain = "FolioPreview." + UUID().uuidString
    folder = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = folder.appending(path: "예제")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    vault = try Vault(root: root)
    try vault.createFolder("자료")
    try vault.createFolder("일정")
    _ = try vault.create(
      note, text: "# 교토\n\n[여행 안내](../자료/일정%20%231.pdf#page=2)\n\n![[일정 %231.pdf#page=3|일정표]]")
    _ = try vault.addAttachment(path, data: PDFReaderTests.samplePDF())
    _ = try vault.addAttachment(
      "참가자.csv", data: Data("일자,이름,인원\r\n월요일,\"강윤, 서진\",2\r\n수요일,연수,1".utf8))
    let json =
      #"{"city":"교토","days":3,"booked":true,"memo":null,"transport":["기차","버스"],"plan":{"meeting":"교토역","time":"09:00","price":1.50e+3,"currency":"JPY"}}"#
    _ = try vault.addAttachment("여행 계획.json", data: Data(json.utf8))
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    model = Workspace(preferences: Preferences(defaults: defaults), support: folder, isolated: true)
    model.launchFile = { [weak self] url in
      self?.opened.append(url)
      return true
    }
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.appearance = NSAppearance(named: .aqua)
    model.preferences.showFolders = true
    window.contentView = LibraryView.hostingView(for: model)
    model.mainWindow = window
    window.orderBackOnBuiltInDisplay()
    await model.connect(root, preferred: note)
    try await wait {
      self.model.current == self.note && !self.model.indexing && !self.model.switching
    }
  }

  override func tearDown() async throws {
    window?.contentView = nil
    window?.orderOut(nil)
    model?.tearDown()
    UserDefaults(suiteName: domain)?.removePersistentDomain(forName: domain)
    if let folder { try? FileManager.default.removeItem(at: folder) }
  }

  private func wait(_ condition: () -> Bool, line: UInt = #line) async throws {
    for _ in 0..<160 {
      if condition() { return }
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertTrue(condition(), model.notice ?? "", line: line)
  }

  private func view<T: NSView>(_ type: T.Type) -> T? {
    func first(_ parent: NSView) -> T? {
      if let item = parent as? T { return item }
      for child in parent.subviews {
        if let item = first(child) { return item }
      }
      return nil
    }
    return window.contentView.flatMap(first)
  }

  private func capture(_ name: String) async throws {
    try await Task.sleep(for: .milliseconds(350))
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"],
      let host = window.contentView
    else { return }
    host.layoutSubtreeIfNeeded()
    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
      to: URL(filePath: output).appending(path: name + ".png"))
  }

  func testPDFNavigationSearchAndReturnToSource() async throws {
    try await capture("PDF-Links")
    let host = try XCTUnwrap(window.contentView)
    func linkView(_ view: NSView) -> RichNativeView? {
      if let text = view as? RichNativeView, text.string == "여행 안내" { return text }
      for subview in view.subviews {
        if let found = linkView(subview) { return found }
      }
      return nil
    }
    let text = try XCTUnwrap(linkView(host))
    let link = try XCTUnwrap(text.textStorage?.attribute(.link, at: 0, effectiveRange: nil))
    XCTAssertTrue(text.textView(text, clickedOnLink: link, at: 0))
    try await wait {
      self.model.pdf?.pageNumber == 2 && self.view(PDFView.self)?.currentPage != nil
    }
    let reader = try XCTUnwrap(model.pdf)
    let surface = try XCTUnwrap(view(PDFView.self))
    XCTAssertEqual(model.preview?.source, note)
    XCTAssertFalse(leavesArrowsToList(surface))
    XCTAssertEqual(model.current, path)
    XCTAssertTrue(surface.autoScales)
    let before = surface.scaleFactor
    reader.zoom(inward: true)
    XCTAssertGreaterThan(surface.scaleFactor, before)
    reader.fit()
    XCTAssertTrue(surface.autoScales)
    reader.go(to: 3)
    try await wait { surface.currentPage === reader.document.page(at: 2) }
    reader.go(to: 1)
    try await wait { surface.currentPage === reader.document.page(at: 0) }
    model.perform(.preview)
    model.perform(.source)
    model.perform(.save)
    await model.showHistory()
    XCTAssertTrue(model.reading)
    XCTAssertNil(model.historyRequest)
    XCTAssertNil(model.visual)
    model.perform(.find)
    XCTAssertTrue(reader.showsFind)
    reader.query = "교토"
    try await wait { reader.matchCount == 3 && !reader.searching }
    XCTAssertEqual(reader.matchIndex, 1)
    model.perform(.next)
    XCTAssertEqual(reader.matchIndex, 2)
    XCTAssertEqual(surface.highlightedSelections?.first?.pages.first, reader.document.page(at: 1))
    try await capture("PDF-Find")
    model.perform(.previous)
    XCTAssertEqual(reader.matchIndex, 1)
    reader.query = "일치하지 않는 검색어"
    try await Task.sleep(for: .milliseconds(450))
    XCTAssertEqual(reader.matchCount, 0)
    reader.closeFind()
    XCTAssertFalse(reader.showsFind)
    XCTAssertNil(surface.highlightedSelections)
    reader.pdfViewWillClick(onLink: surface, with: URL(filePath: "/tmp/other.pdf"))
    XCTAssertNil(reader.pendingLink)
    let url = try XCTUnwrap(URL(string: "https://example.com/"))
    reader.pdfViewWillClick(onLink: surface, with: url)
    XCTAssertEqual(reader.pendingLink, url)
    reader.pendingLink = nil
    let preview = try XCTUnwrap(model.preview)
    await model.returnFromPreview(preview)
    XCTAssertEqual(model.current, note)
    XCTAssertNil(model.pdf)
    model.follow("일정 %231.pdf#page=3|여행 안내")
    try await wait { self.model.current == self.path && self.model.pdf?.pageNumber == 3 }
    XCTAssertTrue(opened.isEmpty)
  }

  func testPDFThumbnailArrowsTurnPagesWithoutChangingTheSelectedFile() async throws {
    await model.select(path, fragment: "page=2")
    let reader = try XCTUnwrap(model.pdf)
    try await wait {
      self.view(PDFThumbnailView.self)?.selectedPages?.first === reader.document.page(at: 1)
    }
    let sidebar = try XCTUnwrap(view(PDFThumbnailView.self))
    let collection = try XCTUnwrap(view(NSCollectionView.self))
    XCTAssertTrue(collection.isDescendant(of: sidebar))
    XCTAssertTrue(window.makeFirstResponder(collection))
    let delegate = AppDelegate(preferences: model.preferences)
    delegate.mainWindow = window
    delegate.workspace = model
    for (key, code, page) in [("\u{F700}", 126, 1), ("\u{F701}", 125, 2)] {
      let event = try XCTUnwrap(
        NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false,
          keyCode: UInt16(code)))
      window.sendEvent(try XCTUnwrap(delegate.monitor(event)))
      try await wait { reader.pageNumber == page }
      XCTAssertEqual(model.current, path)
    }
  }

  func testPDFKeepsItsPageWhenSwitchingTabsOnTheRightAndClosingTheLeftPane() async throws {
    let bytes = try vault.readPDF(path)
    await model.newTab(opening: path)
    try await wait { self.model.pdf?.canZoom == true }
    let tab = model.currentTab.id
    model.pdf?.go(to: 2)
    try await wait { self.view(PDFView.self)?.currentPage === self.model.pdf?.document.page(at: 1) }
    await model.moveTab(tab, to: .right)
    let right = try XCTUnwrap(model.rightPane)
    XCTAssertEqual(model.current, note)
    XCTAssertEqual(right.current, path)
    await right.newTab()
    XCTAssertNil(right.current)
    await right.selectTab(tab)
    try await wait { right.pdf?.canZoom == true && right.pdf?.pageNumber == 2 }
    XCTAssertEqual(model.current, note)
    await model.closeTab(model.currentTab.id)
    XCTAssertNil(model.rightPane)
    XCTAssertEqual(model.currentTab.id, tab)
    let reader = try XCTUnwrap(model.pdf)
    try await wait {
      self.view(PDFThumbnailView.self)?.selectedPages?.first === reader.document.page(at: 1)
    }
    XCTAssertEqual(reader.pageNumber, 2)
    XCTAssertEqual(try vault.readPDF(path), bytes)
  }

  func testPDFZoomShortcutsChangeTheDisplayedDocument() async throws {
    await model.select(path)
    try await wait {
      self.model.pdf?.canZoom == true && self.view(PDFView.self)?.currentPage != nil
    }
    let surface = try XCTUnwrap(view(PDFView.self))
    let before = surface.scaleFactor
    let zoomIn = try XCTUnwrap(model.preferences.action(for: Shortcut("=")))
    XCTAssertEqual(zoomIn, .pdfZoomIn)
    model.perform(zoomIn)
    XCTAssertGreaterThan(surface.scaleFactor, before)
    let enlarged = surface.scaleFactor
    let zoomOut = try XCTUnwrap(model.preferences.action(for: Shortcut("-")))
    XCTAssertEqual(zoomOut, .pdfZoomOut)
    model.perform(zoomOut)
    XCTAssertLessThan(surface.scaleFactor, enlarged)

    model.preferences.assign(Shortcut("j", [.command, .shift]), to: .pdfZoomIn)
    XCTAssertNil(model.preferences.shortcutError)
    XCTAssertNil(model.preferences.action(for: Shortcut("=")))
    let remapped = try XCTUnwrap(
      model.preferences.action(for: Shortcut("j", [.command, .shift])))
    XCTAssertEqual(remapped, .pdfZoomIn)
    let smaller = surface.scaleFactor
    model.perform(remapped)
    XCTAssertGreaterThan(surface.scaleFactor, smaller)
    await model.select(note)
    XCTAssertNil(model.pdf)
    model.perform(.pdfZoomIn)
    XCTAssertNil(model.pdf)
  }

  func testConfigurableExtensionsDispatchToTheExactFileAndRejectUnknownTargets() async throws {
    let extensions = Preferences.configurableKinds.flatMap(\.extensions)
    XCTAssertEqual(extensions.count, Set(extensions).count)
    for ext in extensions {
      let name = "자료/대상 파일." + ext.uppercased()
      _ = try vault.addAttachment(name, data: Data("preview".utf8))
      model.preferences.setOpensExternally(true, forExtension: ext)
      let previous = opened.count
      await model.select(name)
      XCTAssertEqual(opened.count, previous + 1, name)
      XCTAssertEqual(opened.last?.path, try vault.documentURL(name).path, name)
      XCTAssertEqual(model.current, note)
    }
    XCTAssertNil(model.notice)
    let count = opened.count
    model.follow("../자료/대상%20파일.JSON")
    try await wait { self.opened.count == count + 1 }
    XCTAssertNil(model.gallery)
    XCTAssertEqual(opened.last?.lastPathComponent, "대상 파일.JSON")
    await model.select("../자료/대상 파일.PDF", opening: .defaultApp)
    await model.select("untrusted.app", opening: .defaultApp)
    XCTAssertEqual(opened.count, count + 1)
    model.notice = nil
    model.launchFile = { _ in false }
    await model.select(path)
    XCTAssertEqual(model.notice, L("Could not open the file in the default app."))
    XCTAssertEqual(model.current, note)
  }

  func testDocumentLinksResolveAmbiguityAndNeverLeaveTheVault() async throws {
    let bytes = try PDFReaderTests.samplePDF()
    for folder in ["회의", "여행"] {
      try vault.createFolder(folder)
      _ = try vault.addAttachment(folder + "/안내.pdf", data: bytes)
    }
    model.refresh()
    try await wait { !self.model.indexing && self.model.rows.all["여행/안내.pdf"] != nil }
    model.follow("안내.pdf#page=2")
    XCTAssertEqual(Set(model.linkChoice?.paths ?? []), ["여행/안내.pdf", "회의/안내.pdf"])
    XCTAssertEqual(model.current, note)
    model.chooseLinkedFile("여행/안내.pdf")
    try await wait { self.model.current == "여행/안내.pdf" && !self.model.switching }
    XCTAssertNil(model.linkChoice)
    XCTAssertEqual(model.pdf?.pageNumber, 2)
    let preview = try XCTUnwrap(model.preview)
    XCTAssertEqual(preview.source, note)
    await model.returnFromPreview(preview)
    XCTAssertEqual(model.current, note)
    model.follow("안내.pdf#page=3", from: "회의/메모.md")
    try await wait { self.model.current == "회의/안내.pdf" && !self.model.switching }
    XCTAssertEqual(model.pdf?.pageNumber, 3)
    try await wait { self.view(PDFView.self)?.currentPage === self.model.pdf?.document.page(at: 2) }
    await model.select(note)
    model.follow(try vault.documentURL(path).absoluteString + "#page=2")
    try await wait { self.model.current == self.path && !self.model.switching }
    XCTAssertEqual(model.pdf?.pageNumber, 2)
    try await wait { self.view(PDFView.self)?.currentPage === self.model.pdf?.document.page(at: 1) }
    await model.select(note)
    model.follow("file:///tmp/other.pdf")
    XCTAssertNotNil(model.notice)
    XCTAssertEqual(model.current, note)
    XCTAssertTrue(opened.isEmpty)
  }

  func testExplicitOpeningHonorsPreferenceAndNeverLaunchesOnAutomaticSelection() async throws {
    model.preferences.setOpensExternally(true, forExtension: "pdf")
    let original = try vault.read(note).text
    model.session?.edit(original + "\n변경 사항")
    model.follow("../자료/일정%20%231.pdf#page=2")
    try await wait { self.opened.count == 1 && !self.model.switching }
    XCTAssertEqual(opened[0].path, try vault.documentURL(path).path)
    XCTAssertEqual(try vault.read(note).text, original + "\n변경 사항")
    XCTAssertEqual(model.current, note)
    await model.select(path, auto: true)
    XCTAssertEqual(opened.count, 1)
    guard case .external = model.preview?.content else {
      return XCTFail("No external file placeholder")
    }
    try await capture("File-External")
    await model.select(path, opening: .folio)
    XCTAssertNotNil(model.pdf)
    XCTAssertTrue(model.preferences.opensExternally(path))
    XCTAssertEqual(opened.count, 1)
    await model.select("여행 계획.json")
    XCTAssertEqual(model.current, "여행 계획.json")
    model.selectFromList(path)
    try await wait { self.opened.count == 2 && !self.model.switching }
    XCTAssertEqual(model.current, "여행 계획.json")
    model.preferences.setOpensExternally(true, forExtension: "md")
    await model.select(note, auto: true)
    XCTAssertTrue(try XCTUnwrap(model.session).isOpen)
    XCTAssertFalse(model.preferences.opensExternally(note))
    XCTAssertEqual(opened.count, 2)
    await model.select("../다른.pdf", opening: .defaultApp)
    XCTAssertNotNil(model.notice)
    XCTAssertEqual(opened.count, 2)
    XCTAssertEqual(model.current, note)
  }

  private func assertJSONIsVisible(_ view: JSONTextView, line: UInt = #line) throws {
    let host = try XCTUnwrap(window.contentView)
    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: bitmap)
    let visible = view.convert(view.visibleRect, to: host)
    let top = host.isFlipped ? visible.minY : host.bounds.height - visible.maxY
    let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
    var painted = 0
    for y in 0..<Int(min(150, visible.height)) {
      for x in 0..<Int(min(320, visible.width)) {
        guard
          let color = bitmap.colorAt(
            x: Int((visible.minX + CGFloat(x)) * scale),
            y: Int((top + CGFloat(y)) * scale))?.usingColorSpace(.sRGB)
        else { continue }
        if abs(color.redComponent - color.blueComponent) > 0.16 { painted += 1 }
      }
    }
    XCTAssertGreaterThan(painted, 35, "Syntax colors must be visible beside the gutter", line: line)
  }

  func testJSONReaderHighlightsValuesAndPreservesTheOriginal() async throws {
    let path = "여행 계획.json"
    let before = try vault.readTextDocument(path)
    model.follow("../여행%20계획.json")
    try await wait { self.model.current == path && self.view(JSONTextView.self) != nil }
    let reader = try XCTUnwrap(model.preview?.json)
    weak let text = try XCTUnwrap(view(JSONTextView.self))
    XCTAssertEqual(reader.original.lineStarts.count, 1)
    XCTAssertTrue(reader.showsFormatted)
    XCTAssertEqual(reader.source.lineStarts.count, 16)
    XCTAssertFalse(try XCTUnwrap(text).isEditable)
    XCTAssertTrue(try XCTUnwrap(text).isSelectable)
    XCTAssertTrue(try XCTUnwrap(text).enclosingScrollView?.verticalRulerView is JSONLineNumbers)
    try await capture("JSON-Reader-Light")
    try assertJSONIsVisible(XCTUnwrap(text))
    let layout = try XCTUnwrap(text?.layoutManager)
    let displayed = try XCTUnwrap(text?.string) as NSString
    let colors = try ["\"city\"", "\"교토\"", "3", "true", "null"].map { word in
      let range = displayed.range(of: word)
      XCTAssertNotEqual(range.location, NSNotFound)
      return try XCTUnwrap(
        layout.temporaryAttribute(
          .foregroundColor, atCharacterIndex: range.location, effectiveRange: nil) as? NSColor, word
      )
    }
    XCTAssertEqual(Set(colors).count, 5)
    window.setContentSize(NSSize(width: 840, height: 540))
    window.appearance = NSAppearance(named: .darkAqua)
    try await capture("JSON-Reader-Dark")
    try assertJSONIsVisible(XCTUnwrap(text))
    reader.showsFormatted = false
    try await wait { self.view(JSONTextView.self)?.string == before }
    XCTAssertEqual(reader.source.lineStarts.count, 1)
    try await capture("JSON-Source")
    try assertJSONIsVisible(XCTUnwrap(text))
    reader.wraps = false
    try await wait {
      self.view(JSONTextView.self)?.enclosingScrollView?.hasHorizontalScroller == true
    }
    await model.select(note)
    try await wait { self.view(JSONTextView.self) == nil }
    try await wait { text == nil }
    XCTAssertEqual(try vault.readTextDocument(path), before)
    XCTAssertNil(model.preview)
  }

  func testMalformedJSONStillShowsEverySourceLine() async throws {
    let raw = "{\r\n  \"이름\": \"교토\",\r\n  \"days\": [1, 2, ]\r\n}\r\n"
    _ = try vault.addAttachment("부분.json", data: Data(raw.utf8))
    await model.select("부분.json")
    try await wait { self.view(JSONTextView.self)?.string == raw }
    let reader = try XCTUnwrap(model.preview?.json)
    XCTAssertEqual(reader.original.isValid, false)
    XCTAssertNil(reader.formatted)
    XCTAssertEqual(reader.source.lineStarts.count, 5)
    try await capture("JSON-Incomplete")
  }

  func testJSONLineNumbersAndColorsSurviveScrollingAndResizing() async throws {
    let rows = (1...800).map { index in
      "  {\"number\": \(index), \"name\": \"경로 \(index)\", \"distance\": -4.25, \"open\": true, \"comment\": null}"
    }
    let raw = "[\n" + rows.joined(separator: ",\n") + "\n]"
    _ = try vault.addAttachment("거리 목록.json", data: Data(raw.utf8))
    window.setContentSize(NSSize(width: 840, height: 540))
    await model.select("거리 목록.json")
    try await wait { self.view(JSONTextView.self)?.string == raw }
    let text = try XCTUnwrap(view(JSONTextView.self))
    let reader = try XCTUnwrap(model.preview?.json)
    XCTAssertEqual(reader.source.lineStarts.count, 802)
    text.scrollToEndOfDocument(nil)
    try await capture("JSON-Scrolled")
    let scroll = try XCTUnwrap(text.enclosingScrollView)
    XCTAssertGreaterThan(scroll.contentView.bounds.minY, 10000)
    try assertJSONIsVisible(text)
    reader.wraps = false
    try await wait { scroll.hasHorizontalScroller }
    XCTAssertGreaterThan(text.frame.width, scroll.contentSize.width)
    let ruler = try XCTUnwrap(scroll.verticalRulerView)
    let start = ruler.convert(ruler.bounds, to: nil).minX
    scroll.contentView.scroll(to: CGPoint(x: 90, y: scroll.contentView.bounds.origin.y))
    scroll.reflectScrolledClipView(scroll.contentView)
    try await capture("JSON-Horizontal")
    XCTAssertGreaterThan(scroll.contentView.bounds.minX, 0)
    XCTAssertEqual(ruler.convert(ruler.bounds, to: nil).minX, start, accuracy: 0.5)
    model.perform(.find)
    try await wait { scroll.isFindBarVisible }
    XCTAssertEqual(text.string, raw)
    XCTAssertFalse(text.isEditable)
  }

  func testJSONAlternatingBackgroundFollowsPhysicalLinesWhenWrapped() async throws {
    let raw = "[\n\"" + String(repeating: "가", count: 300) + "\",\ntrue\n]"
    _ = try vault.addAttachment("줄 배경.json", data: Data(raw.utf8))
    window.setContentSize(NSSize(width: 840, height: 540))
    await model.select("줄 배경.json")
    try await wait { self.view(JSONTextView.self)?.string == raw }
    let text = try XCTUnwrap(view(JSONTextView.self))
    let layout = try XCTUnwrap(text.layoutManager)
    let source = try XCTUnwrap(text.source)
    try await capture("JSON-Alternating-Light")
    var stripes: [NSRect] = []
    text.visibleEvenLineFragments { stripes.append($0) }
    let secondStart = source.lineStarts[1]
    let thirdStart = source.lineStarts[2]
    let secondGlyph = layout.glyphIndexForCharacter(at: secondStart)
    let thirdGlyph = layout.glyphIndexForCharacter(at: thirdStart)
    let firstBox = layout.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil)
    let secondBox = layout.lineFragmentRect(forGlyphAt: secondGlyph, effectiveRange: nil)
    let thirdBox = layout.lineFragmentRect(forGlyphAt: thirdGlyph, effectiveRange: nil)
    let origin = text.textContainerOrigin.y
    XCTAssertFalse(stripes.contains { $0.contains(NSPoint(x: $0.midX, y: firstBox.midY + origin)) })
    XCTAssertTrue(stripes.contains { $0.contains(NSPoint(x: $0.midX, y: secondBox.midY + origin)) })
    XCTAssertFalse(stripes.contains { $0.contains(NSPoint(x: $0.midX, y: thirdBox.midY + origin)) })
    XCTAssertGreaterThan(
      stripes.filter { $0.minY >= secondBox.minY + origin && $0.minY < thirdBox.minY + origin }
        .count, 1)
    func stripeContrast() throws -> CGFloat {
      let bounds = text.visibleRect
      let bitmap = try XCTUnwrap(text.bitmapImageRepForCachingDisplay(in: bounds))
      text.cacheDisplay(in: bounds, to: bitmap)
      func brightness(_ box: CGRect) throws -> CGFloat {
        let py = Int((box.midY + origin - bounds.minY) * CGFloat(bitmap.pixelsHigh) / bounds.height)
        let color = try XCTUnwrap(bitmap.colorAt(x: 5, y: py)?.usingColorSpace(.sRGB))
        return color.greenComponent
      }
      return try brightness(secondBox) - brightness(firstBox)
    }
    XCTAssertLessThan(try stripeContrast(), -0.02)
    window.appearance = NSAppearance(named: .darkAqua)
    try await capture("JSON-Alternating-Dark")
    XCTAssertGreaterThan(try stripeContrast(), 0.02)
    let reader = try XCTUnwrap(model.preview?.json)
    reader.wraps = false
    try await wait { text.enclosingScrollView?.hasHorizontalScroller == true }
    let scroll = try XCTUnwrap(text.enclosingScrollView)
    scroll.contentView.scroll(to: NSPoint(x: 200, y: 0))
    scroll.reflectScrolledClipView(scroll.contentView)
    try await capture("JSON-Alternating-Horizontal")
    stripes.removeAll()
    text.visibleEvenLineFragments { stripes.append($0) }
    XCTAssertFalse(stripes.isEmpty)
  }

  func testUnwrappedMinifiedJSONOnlyColorsNearbyTokens() async throws {
    let raw = "[" + String(repeating: "1234,", count: 5_000) + "5678]"
    _ = try vault.addAttachment("numbers.json", data: Data(raw.utf8))
    await model.select("numbers.json")
    let reader = try XCTUnwrap(model.preview?.json)
    reader.showsFormatted = false
    reader.wraps = false
    try await wait { self.view(JSONTextView.self)?.string == raw }
    let text = try XCTUnwrap(view(JSONTextView.self))
    let scroll = try XCTUnwrap(text.enclosingScrollView)
    let layout = try XCTUnwrap(text.layoutManager)
    let last = raw.utf16.count - 3
    func color(_ index: Int) -> NSColor? {
      layout.temporaryAttribute(.foregroundColor, atCharacterIndex: index, effectiveRange: nil)
        as? NSColor
    }
    try await wait { color(1) != nil }
    let first = try XCTUnwrap(color(1))
    XCTAssertNil(color(last))
    scroll.contentView.scroll(to: CGPoint(x: text.frame.width - scroll.contentSize.width, y: 0))
    scroll.reflectScrolledClipView(scroll.contentView)
    try await wait { color(last) != nil }
    XCTAssertEqual(color(last), first)
    XCTAssertNil(color(1))
    XCTAssertEqual(reader.source.lineStarts.count, 1)
    XCTAssertEqual(text.string, raw)
  }

  func testCSVIsAReadOnlyTable() async throws {
    await model.select("참가자.csv")
    try await wait { self.view(NSTableView.self)?.numberOfRows == 3 }
    let grid = try XCTUnwrap(view(NSTableView.self))
    XCTAssertEqual(grid.numberOfColumns, 4)
    let cell = try XCTUnwrap(grid.view(atColumn: 2, row: 1, makeIfNecessary: true) as? NSTextField)
    XCTAssertEqual(cell.stringValue, "강윤, 서진")
    XCTAssertFalse(cell.isEditable)
    try await capture("Preview-CSV")
    await model.select(note)
    XCTAssertEqual(
      try vault.readTextDocument("참가자.csv"), "일자,이름,인원\r\n월요일,\"강윤, 서진\",2\r\n수요일,연수,1")
  }

  func testLegacyExcelPreviewSwitchesFilesWithoutEditingTheWorkbook() async throws {
    guard let directory = ProcessInfo.processInfo.environment["FOLIO_XLSX_SAMPLES"],
      let sample = try FileManager.default.contentsOfDirectory(
        at: URL(filePath: directory), includingPropertiesForKeys: nil, options: .skipsHiddenFiles
      ).first(where: { $0.pathExtension.lowercased() == "xls" })
    else { throw XCTSkip("Include an .xls workbook in FOLIO_XLSX_SAMPLES") }
    let data = try Data(contentsOf: sample)
    let path = "자료/여행 경비.xls"
    let url = try vault.addAttachment(path, data: data)
    for pass in 0..<2 {
      model.follow("../자료/여행%20경비.xls")
      try await wait {
        self.view(QLPreviewView.self)?.previewItem?.previewItemURL?.path == url.path
      }
      XCTAssertNil(model.spreadsheet)
      XCTAssertFalse(try XCTUnwrap(model.session).isOpen)
      let preview = try XCTUnwrap(model.preview)
      XCTAssertEqual(preview.source, note)
      if pass == 0 {
        try await Task.sleep(for: .milliseconds(950))
        try await capture("Preview-XLS")
      }
      await model.returnFromPreview(preview)
      try await wait { self.model.current == self.note && self.view(QLPreviewView.self) == nil }
      XCTAssertEqual(try Data(contentsOf: url), data)
    }
  }

  func testSwitchingAwayFromPDFReleasesTheDocument() async throws {
    for _ in 0..<3 {
      await model.select(path, fragment: "page=2")
      try await wait {
        self.view(PDFView.self)?.currentPage === self.model.pdf?.document.page(at: 1)
      }
      weak let document = try XCTUnwrap(model.pdf?.document)
      await model.select(note)
      try await wait { document == nil && self.view(PDFView.self) == nil }
    }
  }

  func testLockedPDFUsesOnlyTheProvidedPasswordAndKeepsOriginalBytes() async throws {
    let plain = try XCTUnwrap(PDFDocument(data: PDFReaderTests.samplePDF()))
    let passcode = UUID().uuidString
    let data = try XCTUnwrap(
      plain.dataRepresentation(options: [
        PDFDocumentWriteOption.userPasswordOption: passcode,
        PDFDocumentWriteOption.ownerPasswordOption: UUID().uuidString,
      ]))
    _ = try vault.addAttachment("일정/비공개.pdf", data: data)
    await model.select("일정/비공개.pdf", fragment: "page=2")
    let reader = try XCTUnwrap(model.pdf)
    XCTAssertTrue(reader.locked)
    XCTAssertFalse(reader.canZoom)
    model.perform(.pdfZoomIn)
    XCTAssertFalse(reader.unlock("wrong"))
    XCTAssertTrue(reader.locked)
    try await capture("PDF-Locked")
    XCTAssertNil(view(PDFThumbnailView.self))
    XCTAssertTrue(reader.unlock(passcode))
    XCTAssertEqual(reader.pageCount, 3)
    try await wait { self.view(PDFView.self)?.currentPage === reader.document.page(at: 1) }
    XCTAssertIdentical(view(PDFThumbnailView.self)?.pdfView, view(PDFView.self))
    XCTAssertTrue(reader.canZoom)
    XCTAssertEqual(try vault.readPDF("일정/비공개.pdf"), data)
  }
}
