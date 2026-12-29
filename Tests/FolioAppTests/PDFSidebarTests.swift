import AppKit
import PDFKit
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class PDFSidebarTests: XCTestCase {
  private func descendants<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
    (view as? T).map { [$0] } ?? view.subviews.flatMap { descendants(type, in: $0) }
  }

  private func wait(_ condition: () -> Bool) async throws {
    for _ in 0..<200 {
      if condition() { return }
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertTrue(condition())
  }

  func testReopeningThumbnailsRevealsTheCurrentPageWithoutMovingTheDocument() async throws {
    _ = NSApplication.shared
    let document = try XCTUnwrap(PDFDocument(data: PDFReaderTests.samplePDF()))
    let template = try XCTUnwrap(document.page(at: 0))
    for index in 3..<28 { document.insert(try XCTUnwrap(template.copy() as? PDFPage), at: index) }
    let reader = PDFReader(document: document, fragment: nil)
    let domain = "FolioThumbnailPosition." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 420, height: 640),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let host = NSHostingView(
      rootView: PDFReaderView(reader: reader, preferences: Preferences(defaults: defaults)))
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    defer {
      window.contentView = nil
      window.orderOut(nil)
      defaults.removePersistentDomain(forName: domain)
    }
    try await wait { reader.narrow && reader.canZoom }
    XCTAssertFalse(reader.showsThumbnails)
    reader.go(to: 15)
    try await Task.sleep(for: .milliseconds(300))
    window.setContentSize(NSSize(width: 750, height: 640))
    try await Task.sleep(for: .milliseconds(450))
    func checkPosition() throws {
      let sidebar = try XCTUnwrap(descendants(PDFThumbnailView.self, in: host).first)
      let collection = try XCTUnwrap(descendants(NSCollectionView.self, in: sidebar).first)
      let current = IndexPath(item: 14, section: 0)
      XCTAssertEqual(reader.pageNumber, 15)
      XCTAssertTrue(sidebar.selectedPages?.first === document.page(at: 14))
      XCTAssertTrue(
        collection.indexPathsForVisibleItems().contains(current),
        "Visible: \(collection.indexPathsForVisibleItems())")
    }
    try checkPosition()
    reader.showsThumbnails = false
    try await Task.sleep(for: .milliseconds(100))
    reader.showsThumbnails = true
    try await Task.sleep(for: .milliseconds(350))
    try checkPosition()
  }

  func testThumbnailsFollowReaderAndCanBeReopened() async throws {
    _ = NSApplication.shared
    let document = try XCTUnwrap(PDFDocument(data: PDFReaderTests.samplePDF()))
    let reader = PDFReader(document: document, fragment: "page=2")
    let domain = "FolioPDFSidebar." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let host = NSHostingView(
      rootView: PDFReaderView(reader: reader, preferences: Preferences(defaults: defaults)))
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    defer {
      window.contentView = nil
      window.orderOut(nil)
      defaults.removePersistentDomain(forName: domain)
    }
    try await wait {
      self.descendants(PDFThumbnailView.self, in: host).first?.pdfView?.currentPage
        === document.page(at: 1)
    }
    let thumbnails = try XCTUnwrap(descendants(PDFThumbnailView.self, in: host).first)
    XCTAssertEqual(thumbnails.identifier?.rawValue, "PDFPageThumbnails")
    XCTAssertFalse(thumbnails.allowsDragging)
    let surface = try XCTUnwrap(thumbnails.pdfView)
    reader.go(to: 3)
    try await wait { surface.currentPage === document.page(at: 2) }
    surface.go(to: try XCTUnwrap(document.page(at: 0)))
    try await wait { reader.pageNumber == 1 }
    let width = surface.bounds.width
    reader.showsThumbnails = false
    try await wait { surface.bounds.width > width + 100 }
    reader.showsThumbnails = true
    try await wait { surface.bounds.width == width }
    XCTAssertTrue(self.descendants(PDFThumbnailView.self, in: host).first?.pdfView === surface)
    XCTAssertEqual(reader.pageNumber, 1)
  }
}
