import AppKit
import FolioCore
import PDFKit
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class PDFReaderTests: XCTestCase {
  static func samplePDF() throws -> Data {
    let bytes = NSMutableData()
    let consumer = try XCTUnwrap(CGDataConsumer(data: bytes as CFMutableData))
    var bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
    let context = try XCTUnwrap(CGContext(consumer: consumer, mediaBox: &bounds, nil))
    for page in 1...3 {
      context.beginPDFPage(nil)
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
      NSColor.white.setFill()
      bounds.fill()
      NSColor(calibratedRed: 0.10, green: 0.34, blue: 0.29, alpha: 1).setFill()
      NSRect(x: 48, y: 608, width: 516, height: 120).fill()
      let title: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 28, weight: .bold), .foregroundColor: NSColor.white,
      ]
      let body: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.darkGray,
      ]
      ("교토 여행 안내" as NSString).draw(at: NSPoint(x: 72, y: 667), withAttributes: title)
      ("일정과 준비 사항 · \(page) / 3" as NSString).draw(
        at: NSPoint(x: 72, y: 631),
        withAttributes: [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor.white])
      ("여행 계획" as NSString).draw(
        at: NSPoint(x: 64, y: 555),
        withAttributes: [
          .font: NSFont.systemFont(ofSize: 20, weight: .semibold), .foregroundColor: NSColor.black,
        ])
      ("방문할 장소와 이동 경로를 확인합니다." as NSString).draw(
        at: NSPoint(x: 64, y: 518), withAttributes: body)
      ("예약 내역과 준비물을 미리 살펴보세요." as NSString).draw(
        at: NSPoint(x: 64, y: 490), withAttributes: body)
      NSGraphicsContext.restoreGraphicsState()
      context.endPDFPage()
    }
    context.closePDF()
    return bytes as Data
  }

  private func wait(_ check: () -> Bool) async throws {
    for _ in 0..<200 {
      if check() { return }
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertTrue(check())
  }

  private func pdfViews(_ view: NSView) -> [PDFView] {
    (view as? PDFView).map { [$0] } ?? view.subviews.flatMap(pdfViews)
  }

  private func capture(_ window: NSWindow, _ name: String) throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    let frame = try XCTUnwrap(window.contentView?.superview)
    let bitmap = try XCTUnwrap(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
    frame.cacheDisplay(in: frame.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
      .write(to: URL(fileURLWithPath: output).appending(path: name + ".png"))
  }

  func testPDFListLinksAndReleasePreserveFiles() async throws {
    _ = NSApplication.shared
    let domain = "FolioPDFReader." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "보관함")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let pdf = try Self.samplePDF()
    let pdfPath = "교토 여행.pdf"
    _ = try vault.addAttachment(pdfPath, data: pdf)
    _ = try vault.addAttachment("손상.pdf", data: Data("not a PDF".utf8))
    let noteText =
      "# 여행 메모\n\n[일정](%EA%B5%90%ED%86%A0%20%EC%97%AC%ED%96%89.pdf#page=2)\n\n[[교토 여행]]\n"
    let note = try vault.create("메모.md", text: noteText)
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.titlebarAppearsTransparent = true
    window.appearance = NSAppearance(named: .aqua)
    let host = NSHostingView(rootView: LibraryView(model: model))
    window.contentView = host
    model.mainWindow = window
    model.preferences.showFolders = true
    window.orderBackOnBuiltInDisplay()
    defer {
      window.contentView = nil
      window.orderOut(nil)
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.connect(root, preferred: note.path)
    try await wait { !model.indexing && !model.switching && model.current == note.path }
    XCTAssertEqual(model.rows.all[pdfPath]?.title, "교토 여행")
    let results = try NoteIndex.rank(
      model.snapshot.otherFiles, matching: "교토 여행", limit: 60, fuzzy: true)
    XCTAssertTrue(results.contains { $0.path == pdfPath })
    await model.select(pdfPath)
    XCTAssertEqual(model.current, pdfPath)
    await model.select(note.path)

    let edited = noteText + "\n출발 전 확인\n"
    try XCTUnwrap(model.session).edit(edited)
    model.follow("%EA%B5%90%ED%86%A0%20%EC%97%AC%ED%96%89.pdf#page=2")
    try await wait {
      model.current == pdfPath && !model.switching && self.pdfViews(host).first?.currentPage != nil
    }
    XCTAssertEqual(model.current, pdfPath)
    XCTAssertFalse(model.session?.isOpen ?? true)
    try await wait { self.pdfViews(host).first?.document?.pageCount == 3 }
    weak let displayedPDF = try XCTUnwrap(pdfViews(host).first)
    let document = try XCTUnwrap(displayedPDF?.document)
    XCTAssertEqual(document.pageCount, 3)
    try await wait { displayedPDF?.currentPage === document.page(at: 1) }
    XCTAssertTrue(displayedPDF?.currentPage === document.page(at: 1))
    XCTAssertEqual(try vault.read(note.path).text, edited)
    try await Task.sleep(for: .milliseconds(500))
    try capture(window, "PDF-Reader-Light")
    window.appearance = NSAppearance(named: .darkAqua)
    window.setContentSize(NSSize(width: 840, height: 540))
    try await Task.sleep(for: .milliseconds(500))
    try capture(window, "PDF-Reader-Dark")

    await model.select(note.path)
    try await wait { displayedPDF == nil && self.pdfViews(host).isEmpty }
    XCTAssertNil(displayedPDF)
    XCTAssertEqual(try vault.readPDF(pdfPath), pdf)
    model.follow("교토 여행")
    try await wait { model.current == pdfPath && !model.switching }
    XCTAssertEqual(model.current, pdfPath)
    await model.select(note.path)
    await model.select("손상.pdf")
    XCTAssertEqual(model.current, note.path)
    XCTAssertNotNil(model.notice)
    XCTAssertEqual(try vault.read(note.path).text, edited)
    XCTAssertEqual(try vault.readPDF(pdfPath), pdf)
  }
}
