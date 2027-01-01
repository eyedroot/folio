import AppKit
import FolioCore
import Network
import SwiftUI
import WebKit
import XCTest

@testable import FolioApp

@MainActor final class WebPageTests: XCTestCase {
  private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var total = 0
    var value: Int { lock.withLock { total } }
    func add() { lock.withLock { total += 1 } }
  }

  /// Counts every connection, whatever the protocol, so a blocked page must leave it at zero.
  private func listen() async throws -> (NWListener, UInt16, Counter) {
    let listener = try NWListener(using: .tcp, on: .any)
    let counter = Counter()
    listener.newConnectionHandler = { connection in
      counter.add()
      connection.cancel()
    }
    listener.start(queue: .global())
    for _ in 0..<100 where (listener.port?.rawValue ?? 0) == 0 {
      try await Task.sleep(for: .milliseconds(10))
    }
    return (listener, try XCTUnwrap(listener.port?.rawValue), counter)
  }

  private func vault(_ files: [String: String]) throws -> (URL, Vault) {
    let root = FileManager.default.temporaryDirectory.appending(
      path: "FolioWeb-" + UUID().uuidString)
    for (path, text) in files {
      let url = root.appending(path: path)
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(text.utf8).write(to: url)
    }
    return (root, try Vault(root: root))
  }

  private func wait(_ controller: WebPageController) async throws {
    for _ in 0..<300 {
      if !controller.view.isLoading, controller.view.url != nil { break }
      try await Task.sleep(for: .milliseconds(20))
    }
    try await Task.sleep(for: .milliseconds(500))
  }

  private func text(_ controller: WebPageController, _ script: String) async throws -> String {
    try await controller.view.callAsyncJavaScript(
      "return String(\(script))", contentWorld: .defaultClient) as? String ?? ""
  }

  func testUndeclaredUTF8IsReadAsUTF8AndLegacyFilesAreNot() async throws {
    let (root, vault) = try vault([
      "선언없음.html": "<link rel=stylesheet href=style.css><h1>한글 제목</h1>",
      "style.css": "h1{color:rgb(1, 2, 3)}",
    ])
    defer { try? FileManager.default.removeItem(at: root) }
    let korean = String.Encoding(
      rawValue: CFStringConvertEncodingToNSStringEncoding(
        CFStringEncoding(CFStringEncodings.EUC_KR.rawValue)))
    try XCTUnwrap("<meta charset=euc-kr><h1>옛 문서</h1>".data(using: korean))
      .write(to: root.appending(path: "옛날.html"))
    for (path, title) in [("선언없음.html", "한글 제목"), ("옛날.html", "옛 문서")] {
      let page = WebPage(try WebPage.Source(vault: vault, path: path), access: PageAccess())
      let controller = WebPageController(page: page, openFile: { _, _ in }, openExternal: { _ in })
      try await wait(controller)
      let shown = try await text(controller, "document.querySelector('h1').textContent")
      XCTAssertEqual(shown, title)
      if path == "선언없음.html" {
        let color = try await text(
          controller, "getComputedStyle(document.querySelector('h1')).color")
        XCTAssertEqual(color, "rgb(1, 2, 3)")
      }
      controller.close()
    }
  }

  func testNetworkAndScriptsStayOffUntilAllowed() async throws {
    let (listener, port, counter) = try await listen()
    defer { listener.cancel() }
    let host = "http://127.0.0.1:\(port)"
    let (root, vault) = try vault([
      "보고서.html": """
      <!doctype html><meta charset="utf-8"><title>보고서</title>
      <link rel="stylesheet" href="style.css"><link rel="stylesheet" href="\(host)/a.css">
      <link rel="preconnect" href="\(host)"><link rel="prefetch" href="\(host)/p">
      <style>div{background:url(\(host)/b.png)}</style>
      <h1 id="title">분기 보고서</h1><div>본문</div>
      <img src="\(host)/c.png"><iframe src="\(host)/d"></iframe>
      <script>
        document.getElementById("title").textContent = "스크립트 실행됨";
        document.title = typeof window.RTCPeerConnection;
        fetch("\(host)/e").catch(() => {});
        new WebSocket("ws://127.0.0.1:\(port)/f");
        new Image().src = "\(host)/g";
        navigator.sendBeacon("\(host)/h", "x");
        setTimeout(() => { location.href = "\(host)/i" }, 50);
      </script>
      """,
      "style.css": "h1{color:rgb(1, 2, 3)}",
    ])
    defer { try? FileManager.default.removeItem(at: root) }
    let source = try WebPage.Source(vault: vault, path: "보고서.html")
    for (scripts, network) in [(false, false), (true, false), (true, true)] {
      let page = WebPage(source, access: PageAccess(scripts: scripts, network: network))
      let controller = WebPageController(page: page, openFile: { _, _ in }, openExternal: { _ in })
      try await wait(controller)
      XCTAssertNil(page.issue)
      let title = try await text(controller, "document.getElementById('title').textContent")
      XCTAssertEqual(title, scripts ? "스크립트 실행됨" : "분기 보고서")
      let color = try await text(
        controller, "getComputedStyle(document.getElementById('title')).color")
      XCTAssertEqual(color, "rgb(1, 2, 3)")
      XCTAssertEqual(controller.view.url?.lastPathComponent, "보고서.html")
      if scripts, !network {
        let peer = try await text(controller, "document.title")
        XCTAssertEqual(peer, "undefined")
      }
      if network {
        XCTAssertGreaterThan(counter.value, 0, "차단하지 않으면 연결이 보여야 함")
      } else {
        XCTAssertEqual(counter.value, 0)
      }
      controller.close()
    }
  }

  func testLinksLeaveThePageWithoutReplacingIt() async throws {
    let (root, vault) = try vault([
      "업무/보고서.html": """
      <meta charset="utf-8"><a id="note" href="../메모%20하나.md">메모</a>
      <a id="web" href="https://example.com/a">외부</a><a id="blank" target="_blank" href="둘.html">둘</a>
      <a id="pdf" href="../trip%20plan.pdf#page=2">PDF</a>
      <a id="part" href="#아래">아래</a><a id="run" href="javascript:void(0)">실행</a>
      <p id="아래">끝</p>
      """,
      "업무/둘.html": "둘", "메모 하나.md": "# 메모", "trip plan.pdf": "fixture",
    ])
    defer { try? FileManager.default.removeItem(at: root) }
    let page = WebPage(
      try WebPage.Source(vault: vault, path: "업무/보고서.html"), access: PageAccess())
    var files = [String]()
    var urls = [String]()
    let controller = WebPageController(
      page: page,
      openFile: { path, fragment in files.append(path + (fragment.map { "#" + $0 } ?? "")) },
      openExternal: { urls.append($0.absoluteString) })
    try await wait(controller)
    for id in ["note", "web", "blank", "pdf", "run", "part"] {
      _ = try await text(controller, "document.getElementById('\(id)').click()")
      try await Task.sleep(for: .milliseconds(150))
    }
    XCTAssertEqual(files, ["메모 하나.md", "업무/둘.html", "trip plan.pdf#page=2"])
    XCTAssertEqual(urls, ["https://example.com/a"])
    XCTAssertEqual(controller.view.url?.lastPathComponent, "보고서.html")
    XCTAssertEqual(controller.view.url?.fragment(percentEncoded: false), "아래")
    controller.close()
  }

  func testPageOpensFromTheListAndNotesAndIsReleased() async throws {
    _ = NSApplication.shared
    let domain = "FolioWebView." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let (root, _) = try vault([
      "메모.md": "# 회의 메모\n\n[[업무/보고서.html]]\n\n![[업무/보고서.html|분기 보고서]]\n",
      "업무/보고서.html": """
      <!doctype html><meta charset="utf-8"><style>body{font:16px -apple-system;margin:40px}
      header{background:#147c65;color:#fff;padding:28px;border-radius:12px}</style>
      <header><h1>분기 보고서</h1></header><p>매출은 지난 분기보다 늘었다.</p>
      """,
    ])
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 820),
      styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.titlebarAppearsTransparent = true
    let host = NSHostingView(rootView: LibraryView(model: model))
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    defer {
      window.contentView = nil
      window.orderOut(nil)
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
      try? FileManager.default.removeItem(at: root)
    }
    model.preferences.showFolders = true
    await model.connect(root, preferred: "메모.md")
    for _ in 0..<150 where model.current != "메모.md" || model.indexing {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertEqual(Set(model.snapshot.notes.map(\.path)), ["메모.md", "업무/보고서.html"])
    try await Task.sleep(for: .milliseconds(500))
    try capture(window, "Page-Card")
    func webViews(_ view: NSView) -> [WKWebView] {
      (view as? WKWebView).map { [$0] } ?? view.subviews.flatMap(webViews)
    }
    XCTAssertTrue(webViews(host).isEmpty)
    let path = "업무/보고서.html"
    XCTAssertEqual(model.relatedNotes(for: path).map(\.path), ["메모.md"])
    let size = PagePreviewSize(width: 480, height: 240)
    model.setPagePreview(size, for: path)
    let saved = try JSONEncoder().encode(model.state)
    XCTAssertEqual(
      try JSONDecoder().decode(VaultSettings.self, from: saved).pagePreviews[path], size)
    for _ in 0..<150
    where webViews(host).first?.url == nil || webViews(host).first?.isLoading == true {
      try await Task.sleep(for: .milliseconds(20))
    }
    weak let inlineView = try XCTUnwrap(webViews(host).first)
    XCTAssertEqual(inlineView?.url?.lastPathComponent, "보고서.html")
    XCTAssertEqual(inlineView?.frame.height, 240)
    XCTAssertEqual(inlineView?.frame.width, 480)
    XCTAssertEqual(
      inlineView?.configuration.defaultWebpagePreferences.allowsContentJavaScript, false)
    let heading = try await inlineView?.callAsyncJavaScript(
      "return document.querySelector('h1').textContent", contentWorld: .defaultClient)
    XCTAssertEqual(heading as? String, "분기 보고서")
    try await Task.sleep(for: .milliseconds(500))
    try capture(window, "Page-Inline")
    model.setPagePreview(PagePreviewSize(height: 360), for: path)
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(inlineView?.frame.height, 360)
    XCTAssertEqual(model.current, "메모.md")
    model.setPagePreview(nil, for: path)
    for _ in 0..<100 where inlineView != nil {
      try await Task.sleep(for: .milliseconds(30))
    }
    XCTAssertNil(inlineView)
    model.follow("업무/보고서.html")
    for _ in 0..<150 where model.page == nil || webViews(host).first?.isLoading != false {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertEqual(model.current, "업무/보고서.html")
    XCTAssertEqual(model.state.lastNote, "업무/보고서.html")
    try await Task.sleep(for: .milliseconds(600))
    weak let view = try XCTUnwrap(webViews(host).first)
    XCTAssertGreaterThan(view?.frame.height ?? 0, 600)
    if let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"], let view {
      let image = try await view.takeSnapshot(configuration: nil)
      let data = try XCTUnwrap(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
      try XCTUnwrap(data.representation(using: .png, properties: [:]))
        .write(to: URL(fileURLWithPath: output).appending(path: "Page-Content.png"))
    }
    try capture(window, "Page-Window")

    window.setContentSize(NSSize(width: 840, height: 540))
    window.appearance = NSAppearance(named: .darkAqua)
    try await Task.sleep(for: .milliseconds(300))
    try capture(window, "Page-Narrow")
    model.setPageAccess(PageAccess(scripts: true))
    XCTAssertEqual(model.state.pageAccess["업무/보고서.html"], PageAccess(scripts: true))
    await model.showHistory()
    XCTAssertNil(model.historyRequest)
    let before = try Data(contentsOf: root.appending(path: "업무/보고서.html"))
    await model.select("메모.md")
    XCTAssertNil(model.page)
    for _ in 0..<100 where view != nil || !webViews(host).isEmpty {
      try await Task.sleep(for: .milliseconds(30))
    }
    XCTAssertNil(view)
    XCTAssertEqual(try Data(contentsOf: root.appending(path: "업무/보고서.html")), before)
    await model.select("업무/보고서.html")
    XCTAssertEqual(model.page?.access, PageAccess(scripts: true))
  }

  private func capture(_ window: NSWindow, _ name: String) throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    let frame = try XCTUnwrap(window.contentView?.superview)
    let bitmap = try XCTUnwrap(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
    frame.cacheDisplay(in: frame.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
      .write(to: URL(fileURLWithPath: output).appending(path: name + ".png"))
  }
}
