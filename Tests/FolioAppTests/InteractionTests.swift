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
    window.contentView = ClickableHost(rootView: LibraryView(model: model))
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
  private func mouse(_ type: NSEvent.EventType, _ x: Double, _ y: Double, count: Int = 1) throws {
    window.sendEvent(
      try XCTUnwrap(
        NSEvent.mouseEvent(
          with: type, location: NSPoint(x: x, y: window.frame.height - y), modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, eventNumber: 0, clickCount: count, pressure: type == .leftMouseUp ? 0 : 1)))
  }

  private func click(_ x: Double, _ y: Double) async throws {
    try mouse(.leftMouseDown, x, y)
    try await Task.sleep(for: .milliseconds(40))
    try mouse(.leftMouseUp, x, y)
    try await Task.sleep(for: .milliseconds(250))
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
    try await Task.sleep(for: .milliseconds(300))
    for side in [-6.0, 6] {
      for list in [false, true] {
        let before = list ? prefs.listWidth : prefs.folderWidth
        let edge = prefs.folderWidth + (list ? prefs.listWidth : 0)
        try mouse(.leftMouseDown, edge + side, 500)
        for step in 1...4 {
          try await Task.sleep(for: .milliseconds(20))
          try mouse(.leftMouseDragged, edge + side + Double(step * 5), 500)
        }
        try mouse(.leftMouseUp, edge + side + 20, 500)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertGreaterThan(
          list ? prefs.listWidth : prefs.folderWidth, before + 8, "side \(side) list \(list)")
      }
    }
    // The chevron is 10 points wide in the middle of a 24 point target.
    for (x, expanded) in [(12.0, true), (32, false)] {
      try await click(x, 150)
      XCTAssertEqual(model.state.expandedFolders.contains("여행"), expanded, "x \(x)")
    }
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
    for (writes, count) in [(false, 13), (true, 24)] {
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
        for view in textViews(try XCTUnwrap(window.contentView)) {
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
      let list = model.preferences.listWidth
      let column = min(width - list, model.preferences.contentWidth.points)
      let left = list + (width - list - column) / 2 + 30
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
      ImageResizeHandles.width(
        from: 400, drag: x, leading: leading, placement: placement, measure: measure)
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
    let keys = FolioAction.allCases.map(\.standard.display)
    XCTAssertEqual(Set(keys).count, keys.count - 1, "only the sidebar and bold share a key")
    XCTAssertEqual(FolioAction.preview.standard.display, "⌘E")
    XCTAssertEqual(FolioAction.focus.standard.display, "⇧⌘R")
    let prefs = model.preferences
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
    let body =
      "# 교토 여행\n\n기차는 오전 9시에 출발하고 교토역에서 만난다. 짐은 가볍게 챙기고 우산은 하나만 가져간다. 숙소는 역에서 걸어서 십 분 거리에 있다.\n\n## 준비\n\n- 기차 예약 확인\n- 숙소 주소 저장\n  - 지도에 표시\n- [ ] 우산\n\n1. 역에서 만나기\n2. 기차 타기\n\n> 서두르지 않는다.\n\n```swift\nlet train = 9\nprint(train)\n```\n\n마지막 문단에는 `코드`와 **굵은 글씨**가 있다."
    try await open(
      [
        ("여행.md", Data(body.utf8)), ("기차.md", Data("# 기차 시간표\n\n첫 기차는 6시다.\n마지막 기차는 23시다.".utf8)),
        ("표.html", Data("<p>표".utf8)), ("폴더/메모.md", Data("# 짧은 메모\n\n본문".utf8)),
      ], first: "여행.md")
    model.preferences.showFolders = true
    try await capture("New-Reading")
    model.setMode(.visual)
    try await capture("New-Visual")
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
