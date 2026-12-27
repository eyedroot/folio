import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class NoteThumbnailTests: XCTestCase {
  private func png(_ color: NSColor) throws -> Data {
    let image = NSImage(size: NSSize(width: 12, height: 12))
    image.lockFocus()
    color.setFill()
    NSRect(x: 0, y: 0, width: 12, height: 12).fill()
    image.unlockFocus()
    let tiff = try XCTUnwrap(image.tiffRepresentation)
    let bitmap = try XCTUnwrap(NSBitmapImageRep(data: tiff))
    return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
  }

  func testVisibleThumbnailLoadsAndChangesWhenTheRowIsReused() async throws {
    _ = NSApplication.shared
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = try Vault(root: root)
    _ = try vault.addAttachment("red.png", data: png(.red))
    _ = try vault.addAttachment("blue.png", data: png(.blue))
    func thumbnail(_ name: String) -> some View {
      NoteThumbnail(
        vault: vault, attachments: AttachmentLookup(), name: name, source: name + ".md",
        modified: .distantPast
      ).frame(width: 80, height: 80)
    }
    let host = NSHostingView(rootView: thumbnail("red.png"))
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 80, height: 80),
      styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }
    for (file, red) in [("red.png", true), ("blue.png", false), ("blue.png", true)] {
      if file == "blue.png" && red {
        let image = root.appending(path: file)
        try png(.red).write(to: image)
        try FileManager.default.setAttributes(
          [.modificationDate: Date(timeIntervalSince1970: 2000)], ofItemAtPath: image.path)
      }
      host.rootView = thumbnail(file)
      var found = false
      for _ in 0..<25 {
        try await Task.sleep(for: .milliseconds(20))
        host.layoutSubtreeIfNeeded()
        let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        let pixel = try XCTUnwrap(
          image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        let delta = pixel.redComponent - pixel.blueComponent
        if red ? delta > 0.4 : delta < -0.4 {
          found = true
          break
        }
      }
      XCTAssertTrue(found, file)
    }
  }

  func testThumbnailCacheRefreshesWhenImageChangesAndRejectsTraversal() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "image.png")
    try png(.red).write(to: file)
    let vault = try Vault(root: root)
    let loader = NoteThumbnailLoader()
    let first = await loader.image(
      name: "image.png", source: "note.md", vault: vault, attachments: AttachmentLookup())
    let cached = await loader.image(
      name: "image.png", source: "note.md", vault: vault, attachments: AttachmentLookup())
    XCTAssertNotNil(first)
    XCTAssertTrue(first === cached)
    try png(.blue).write(to: file)
    try FileManager.default.setAttributes(
      [.modificationDate: Date(timeIntervalSince1970: 1000)], ofItemAtPath: file.path)
    let changed = await loader.image(
      name: "image.png", source: "note.md", vault: vault, attachments: AttachmentLookup())
    XCTAssertNotNil(changed)
    XCTAssertFalse(first === changed)
    let rejected = await loader.image(
      name: "../image.png", source: "note.md", vault: vault, attachments: AttachmentLookup())
    XCTAssertNil(rejected)
  }
}
