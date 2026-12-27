import AppKit
import FolioCore
import FolioEditor
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import XCTest

@testable import FolioApp

private final class ImageRequests: @unchecked Sendable {
  private let lock = NSLock()
  private var values: [URLRequest] = []

  func append(_ request: URLRequest) { lock.withLock { values.append(request) } }
  func reset() { lock.withLock { values.removeAll() } }
  func all() -> [URLRequest] { lock.withLock { values } }
}

private final class ImageFixtureProtocol: URLProtocol, @unchecked Sendable {
  static let requests = ImageRequests()

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    guard let url = request.url else { return }
    Self.requests.append(request)
    let type = url.path == "/bad" ? "text/html" : "image/png"
    var headers = ["Content-Type": type]
    if url.path == "/large" { headers["Content-Length"] = String(RemoteImageLoader.byteLimit + 1) }
    let response = HTTPURLResponse(
      url: url, statusCode: 200, httpVersion: nil, headerFields: headers)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    if url.path == "/spoof" {
      client?.urlProtocol(self, didLoad: Data("<html>not an image</html>".utf8))
    } else if url.path != "/bad" && url.path != "/large" {
      client?.urlProtocol(self, didLoad: Self.image())
    }
    client?.urlProtocolDidFinishLoading(self)
  }
  override func stopLoading() {}

  private static func image() -> Data {
    let context = CGContext(
      data: nil, width: 160, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(red: 0.95, green: 0.04, blue: 0.60, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 160, height: 100))
    context.setFillColor(red: 0.10, green: 0.65, blue: 0.95, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 80, height: 100))
    let image = context.makeImage()!
    let output = NSMutableData()
    let destination = CGImageDestinationCreateWithData(
      output as CFMutableData, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    precondition(CGImageDestinationFinalize(destination))
    return output as Data
  }
}

@MainActor final class RemoteImageTests: XCTestCase {
  private func loader() -> RemoteImageLoader {
    RemoteImageLoader(protocolClasses: [ImageFixtureProtocol.self], allowsHost: { _ in true })
  }

  func testPreservesEncodedAddressAndRejectsNonHTTPS() throws {
    let target = try XCTUnwrap(
      RemoteImageTarget("https://cdn.example/image%20one.png?token=a%2Fb|320"))
    XCTAssertEqual(target.url.absoluteString, "https://cdn.example/image%20one.png?token=a%2Fb")
    XCTAssertNil(RemoteImageTarget("http://example.com/a.png"))
    XCTAssertNil(RemoteImageTarget("https://name:secret@example.com/a.png"))
    XCTAssertNil(RemoteImageTarget("file:///tmp/image.png"))
    XCTAssertFalse(RemoteImageLoader.publicHost("127.0.0.1"))
    XCTAssertFalse(RemoteImageLoader.publicHost("localhost"))
    XCTAssertFalse(RemoteImageLoader.publicHost("192.168.1.1"))
    XCTAssertFalse(RemoteImageLoader.publicHost("::1"))
  }

  func testLoadsImageAndRejectsHTMLAndBlockedHost() async throws {
    let loader = loader()
    let image = try await loader.load(try XCTUnwrap(URL(string: "https://cdn.example/good.png")))
    XCTAssertEqual(image.width, 160)
    for (path, expected) in [
      ("bad", RemoteImageError.invalidResponse),
      ("spoof", RemoteImageError.invalidImage),
      ("large", RemoteImageError.tooLarge),
    ] {
      do {
        _ = try await loader.load(try XCTUnwrap(URL(string: "https://cdn.example/" + path)))
        XCTFail("Expected image loading to fail for \(path)")
      } catch let error as RemoteImageError {
        XCTAssertEqual(String(describing: error), String(describing: expected))
      } catch { XCTFail("Unexpected error: \(error)") }
    }
    let blocked = RemoteImageLoader(allowsHost: { _ in false })
    do {
      _ = try await blocked.load(try XCTUnwrap(URL(string: "https://cdn.example/good.png")))
      XCTFail("Blocked hosts must not be requested")
    } catch RemoteImageError.blocked {} catch { XCTFail("Unexpected error: \(error)") }
    do {
      _ = try await loader.load(try XCTUnwrap(URL(string: "https://name:secret@cdn.example/a")))
      XCTFail("Credentials must not be sent")
    } catch RemoteImageError.blocked {} catch { XCTFail("Unexpected error: \(error)") }
  }

  private func bitmap(_ view: NSView, named name: String) throws -> NSBitmapImageRep {
    view.layoutSubtreeIfNeeded()
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] {
      try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
        to: URL(fileURLWithPath: output).appending(path: name + ".png"))
    }
    return bitmap
  }

  private func imagePixels(_ bitmap: NSBitmapImageRep) -> Int {
    var count = 0
    for y in stride(from: 0, to: bitmap.pixelsHigh, by: 4) {
      for x in stride(from: 0, to: bitmap.pixelsWide, by: 4) {
        guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
        if color.alphaComponent > 0.9 && color.redComponent > 0.7
          && color.redComponent > color.greenComponent + 0.3
          && color.blueComponent > color.greenComponent + 0.2
        {
          count += 1
        }
      }
    }
    return count
  }

  private func textViews(_ view: NSView) -> [NSTextView] {
    ((view as? NSTextView).map { [$0] } ?? []) + view.subviews.flatMap(textViews)
  }

  private func withRemoteImageEditor(
    _ exercise: (Workspace, NSWindow, String) async throws -> Void
  ) async throws {
    _ = NSApplication.shared
    let domain = "FolioRemotePaste-" + UUID().uuidString
    let directory = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = directory.appending(path: "Vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: directory, isolated: true)
    let vault = try Vault(root: root, history: model.history)
    let original = "# 제목\n\n시작\n"
    _ = try vault.create("사진.md", text: original)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    model.mainWindow = window
    window.contentView = NSHostingView(
      rootView: LibraryView(model: model).environment(\.remoteImageLoader, loader()))
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: directory)
    }
    await model.connect(root, preferred: "사진.md")
    for _ in 0..<200 where model.indexing || model.current != "사진.md" {
      try await Task.sleep(for: .milliseconds(20))
    }
    try await exercise(model, window, original)
  }

  func testImageCommandLoadsTheConfirmedURLInVisualEditing() async throws {
    try await withRemoteImageEditor { model, window, original in
      window.setContentSize(NSSize(width: 840, height: 540))
      window.appearance = NSAppearance(named: .darkAqua)
      model.setMode(.visual)
      try await Task.sleep(for: .milliseconds(350))
      let visual = try XCTUnwrap(model.visual)
      let paragraph = try XCTUnwrap(
        textViews(XCTUnwrap(window.contentView)).first { $0.string == "시작" })
      XCTAssertTrue(window.makeFirstResponder(paragraph))
      paragraph.setSelectedRange(NSRange(location: 0, length: 0))
      paragraph.insertText("/이미지", replacementRange: paragraph.selectedRange())
      XCTAssertTrue(visual.controller.isShowingSlashMenu)
      let before = original.replacingOccurrences(of: "시작", with: "/이미지시작")
      XCTAssertEqual(model.session?.text, before)
      visual.undo.removeAllActions()
      let enter = try XCTUnwrap(
        NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
          windowNumber: window.windowNumber, context: nil, characters: "\r",
          charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
      paragraph.keyDown(with: enter)
      for _ in 0..<150
      where (window.attachedSheet?.firstResponder as? NSTextView)?.isFieldEditor != true {
        try await Task.sleep(for: .milliseconds(20))
      }
      let sheet = try XCTUnwrap(window.attachedSheet)
      let field = try XCTUnwrap(sheet.firstResponder as? NSTextView)
      let address = "https://cdn.example/render(7)?size=240&name=a%2Fb"
      ImageFixtureProtocol.requests.reset()
      field.insertText(address, replacementRange: field.selectedRange())
      try await Task.sleep(for: .milliseconds(200))
      XCTAssertTrue(ImageFixtureProtocol.requests.all().isEmpty)
      XCTAssertEqual(model.session?.text, before)
      field.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      for _ in 0..<150
      where window.attachedSheet != nil || ImageFixtureProtocol.requests.all().isEmpty {
        try await Task.sleep(for: .milliseconds(20))
      }
      XCTAssertNil(window.attachedSheet)
      XCTAssertEqual(
        ImageFixtureProtocol.requests.all().compactMap { $0.url?.absoluteString }, [address])
      XCTAssertEqual(model.session?.text, "# 제목\n\n![](<\(address)>)\n\n시작\n")
      try await Task.sleep(for: .milliseconds(250))
      XCTAssertGreaterThan(
        imagePixels(try bitmap(XCTUnwrap(window.contentView), named: "ImageURL-Visual")), 100)
      XCTAssertEqual(visual.controller.displayText, "시작")
      XCTAssertEqual(visual.controller.selection, NSRange(location: 0, length: 0))
      visual.undo.undo()
      XCTAssertEqual(model.session?.text, before)
    }
  }

  func testPastingImageAddressRendersInBothEditorsAndRespectsOptOut() async throws {
    try await withRemoteImageEditor { model, window, original in
      let address = "https://cdn.example/photo(1).PNG?token=a%2Fb"
      model.setMode(.visual)
      try await Task.sleep(for: .milliseconds(350))
      let visual = try XCTUnwrap(model.visual)
      let paragraph = try XCTUnwrap(
        textViews(XCTUnwrap(window.contentView)).first { $0.string == "시작" })
      window.makeFirstResponder(paragraph)
      paragraph.setSelectedRange(
        NSRange(location: 0, length: (paragraph.string as NSString).length))
      let pasteboard = NSPasteboard.withUniqueName()
      defer { pasteboard.releaseGlobally() }
      pasteboard.clearContents()
      pasteboard.setString(address, forType: .string)
      ImageFixtureProtocol.requests.reset()
      XCTAssertTrue(paragraph.readSelection(from: pasteboard))
      XCTAssertTrue(visual.document.markdown.contains("![](<\(address)>)"))
      for _ in 0..<100 where ImageFixtureProtocol.requests.all().isEmpty {
        try await Task.sleep(for: .milliseconds(20))
      }
      XCTAssertTrue(
        ImageFixtureProtocol.requests.all().contains { $0.url?.absoluteString == address })
      try await Task.sleep(for: .milliseconds(200))
      XCTAssertGreaterThan(
        imagePixels(try bitmap(XCTUnwrap(window.contentView), named: "RemotePaste-Visual")), 100)
      visual.undo.undo()
      XCTAssertEqual(model.session?.text, original)
      model.setMode(.source)
      try await Task.sleep(for: .milliseconds(350))
      let source = try XCTUnwrap(
        textViews(XCTUnwrap(window.contentView)).first { $0.string == original })
      window.makeFirstResponder(source)
      source.setSelectedRange((original as NSString).range(of: "시작"))
      pasteboard.clearContents()
      pasteboard.setString(address, forType: .URL)
      XCTAssertTrue(source.readSelection(from: pasteboard))
      let inserted = try XCTUnwrap(model.session?.text)
      XCTAssertEqual(inserted, "# 제목\n\n![](<\(address)>)\n\n")
      _ = try bitmap(XCTUnwrap(window.contentView), named: "RemotePaste-Source")
      let target = try XCTUnwrap(
        ReadingDocument(inserted).blocks.compactMap { block -> String? in
          if case .image(let target) = block { return target }
          return nil
        }.first)
      XCTAssertEqual(RemoteImageTarget(target)?.url.absoluteString, address)
      model.preferences.loadRemoteImages = false
      ImageFixtureProtocol.requests.reset()
      model.setMode(.reading)
      try await Task.sleep(for: .milliseconds(500))
      XCTAssertTrue(ImageFixtureProtocol.requests.all().isEmpty)
      XCTAssertEqual(
        imagePixels(try bitmap(XCTUnwrap(window.contentView), named: "RemotePaste-Disabled")), 0)
    }
  }

  func testRenderedSuccessFailureAndOptOut() async throws {
    _ = NSApplication.shared
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 840, height: 540),
      styleMask: [.titled], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: .aqua)
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }
    let loader = loader()
    for (path, enabled, name) in [
      ("good.png", true, "RemoteImage-Success"),
      ("bad", true, "RemoteImage-Failure"), ("good.png", false, "RemoteImage-OptOut"),
    ] {
      let url = try XCTUnwrap(URL(string: "https://cdn.example/" + path))
      window.contentView = NSHostingView(
        rootView:
          RemoteImageView(url: url, enabled: enabled, width: 320, maxWidth: 720)
          .environment(\.remoteImageLoader, loader))
      window.orderBackOnBuiltInDisplay()
      try await Task.sleep(for: .milliseconds(400))
      let capture = try bitmap(try XCTUnwrap(window.contentView), named: name)
      if enabled && path == "good.png" { XCTAssertGreaterThan(imagePixels(capture), 100) }
      if !enabled { XCTAssertEqual(imagePixels(capture), 0) }
    }
  }

  func testFullNoteRendersExternalImageInBothModesAndDisablingStopsRequests() async throws {
    _ = NSApplication.shared
    ImageFixtureProtocol.requests.reset()
    let domain = "FolioRemoteImage-" + UUID().uuidString
    let directory = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = directory.appending(path: "Vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: directory, isolated: true)
    let vault = try Vault(root: root, history: model.history)
    let address = "https://cdn.example/image%20one.png?size=640&token=a%2Fb"
    let source =
      "# 제품 사진\n\n![제품](\(address))\n\n[상품 페이지](https://shop.example/product)\n"
    _ = try vault.create("상품.md", text: source)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    model.mainWindow = window
    window.contentView = NSHostingView(
      rootView: LibraryView(model: model).environment(\.remoteImageLoader, loader()))
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: directory)
    }
    await model.connect(root, preferred: "상품.md")
    for _ in 0..<200 where ImageFixtureProtocol.requests.all().isEmpty || model.indexing {
      try await Task.sleep(for: .milliseconds(20))
    }
    try await Task.sleep(for: .milliseconds(400))
    XCTAssertEqual(model.mode, .reading)
    XCTAssertTrue(
      ImageFixtureProtocol.requests.all().contains { $0.url?.absoluteString == address })
    XCTAssertFalse(
      ImageFixtureProtocol.requests.all().contains {
        $0.url?.host == "shop.example"
      })
    XCTAssertTrue(
      ImageFixtureProtocol.requests.all().allSatisfy {
        $0.value(forHTTPHeaderField: "Cookie") == nil
          && $0.value(forHTTPHeaderField: "Authorization") == nil
      })
    XCTAssertGreaterThan(
      imagePixels(try bitmap(XCTUnwrap(window.contentView), named: "RemoteNote-Reading")), 100)
    window.appearance = NSAppearance(named: .darkAqua)
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(450))
    XCTAssertEqual(model.mode, .visual)
    XCTAssertGreaterThan(
      imagePixels(try bitmap(XCTUnwrap(window.contentView), named: "RemoteNote-Visual")), 100)
    XCTAssertEqual(model.session?.text, source)
    model.preferences.loadRemoteImages = false
    try await Task.sleep(for: .milliseconds(300))
    let requestCount = ImageFixtureProtocol.requests.all().count
    window.setContentSize(NSSize(width: 840, height: 540))
    model.setMode(.reading)
    try await Task.sleep(for: .milliseconds(450))
    XCTAssertEqual(ImageFixtureProtocol.requests.all().count, requestCount)
    XCTAssertEqual(
      imagePixels(try bitmap(XCTUnwrap(window.contentView), named: "RemoteNote-Disabled")), 0)
    XCTAssertEqual(try vault.read("상품.md").text, source)
  }
}
