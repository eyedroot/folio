import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class FeaturePreviewTests: XCTestCase {
  static let project = "개발/프로젝트/Folio"
  static let article = project + "/검색과 색인.md"
  static let media = project + "/응답 시간.md"
  static let diagrams = project + "/저장 과정.md"
  static let diagramText = """
    # 노트가 저장되는 과정

    > [!notice]+
    > 다른 기기에서 문서를 편집했다면 두 버전을 비교한 뒤 저장한다.

    ```mermaid
    flowchart LR
        A[메모 편집] --> B{외부 변경}
        B -->|없음| C[원본에 저장]
        B -->|있음| D[사본 보관]
    ```

    ## 저장 순서

    ```mermaid
    sequenceDiagram
        participant U as 작성자
        participant F as Folio
        participant D as 보관함
        U->>F: 문장 수정
        F->>D: 원본 확인
        D-->>F: 변경 없음
        F->>D: 파일 저장
        F-->>U: 저장 완료
    ```
    """

  static let code = """
    # 노트 검색과 색인

    > [!summary] 한 줄 요약
    > 노트 본문은 ==기존 폴더에 그대로== 두고, 검색에 필요한 정보만 이 Mac에 저장한다. 색인을 다시 만들어도 작성한 메모는 바뀌지 않는다.

    ## 검색어 처리

    한글은 화면에서 같은 글자로 보이더라도 저장 방식이 다를 수 있다. 검색할 때는 **같은 기준으로 변환**하고, 편집할 때는 원래 글자를 보존한다.

    ```swift
    func matches(_ title: String, query: String) -> Bool {
        // 제목과 검색어를 같은 형태로 비교한다.
        let key = query.precomposedStringWithCanonicalMapping
        return title.localizedCaseInsensitiveContains(key)
    }
    ```

    > [!warning]+ 저장 전 확인
    > 다른 기기에서 편집한 이력이 있으면 원본과 내 편집본을 비교한다.

    ## 남은 작업

    - [x] 제목과 별칭 검색
    - [ ] 오프라인에서 변경된 파일 확인
    - [ ] 긴 메모의 입력 지연 측정

    > [!tip]- 참고 자료
    > [[응답 시간]]에서 지난 측정 기록을 확인할 수 있다.

    ## 검색 결과

    **제목**에서 일치하는 문서를 먼저 표시한 뒤 본문에서 찾은 항목을 보여 준다.

    | 구분 | 검색어 | 결과 |
    | --- | :---: | ---: |
    | 제목 | 여행 | 24개 |
    | 본문 | 일정 | 19개 |

    일반 문단은 코드와 표 사이의 여백을 충분히 두고 읽는다.
    """
  static let mediaText = """
    # 주간 응답 시간
    검색 결과가 표시될 때까지 걸린 시간을 기록했다.

    ![[추이.png|340]]

    | 항목 | 첫째 주 | 둘째 주 |
    | --- | ---: | ---: |
    | 제목 검색 | 42ms | 24ms |
    | 본문 검색 | 75ms | 38ms |

    **다음 단계** · 더 큰 보관함에서 같은 검색어로 다시 확인하기
    """

  func testFeaturePreviews() async throws {
    guard let root = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else {
      throw XCTSkip("Set FOLIO_SNAPSHOTS for native rendering")
    }
    _ = NSApplication.shared
    let output = URL(fileURLWithPath: root, isDirectory: true)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let domain = "FolioFeatures." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = UserDefaults(suiteName: domain)!
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1390, height: 850),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    let folder = base.appending(path: "내 메모")
    let manager = FileManager.default
    for path in ["개발/기록", "개발/프로젝트/메모", "독서", "여행/국내", "일상", "자료"]
      + (1...32).map({ Self.project + "/실험 \($0)" })
    {
      try manager.createDirectory(
        at: folder.appending(path: path), withIntermediateDirectories: true)
    }
    let vault = try Vault(root: folder)
    try createChart(in: vault)
    let notes = [
      ("개발/기록/주간 기록.md", "# 주간 회고\n\n지난주 결정한 작업을 돌아봤다."),
      (Self.diagrams, Self.diagramText),
      ("여행/도시.md", "# 도시 산책\n\n물길을 따라 걷는 길"),
      ("독서/서재.md", "# 12월 독서 메모\n\n다시 펼쳐 본 문장들"),
      (Self.project + "/계획.md", "# 다음 버전 계획\n\n키보드로 선택 영역 이동하기"),
      (Self.project + "/파일.md", "# 문서 저장과 복구\n\n> [!success] 편집본 보관 확인"),
      (Self.media, Self.mediaText),
      (Self.article, Self.code),
    ]
    for (i, note) in notes.enumerated() {
      _ = try vault.create(note.0, text: note.1 + "\n")
      let date = Date().addingTimeInterval(-Double(i >= 6 ? (7 - i) * 60 : (6 - i) * 86400))
      try manager.setAttributes(
        [.modificationDate: date], ofItemAtPath: folder.appending(path: note.0).path)
    }
    model.preferences.showFolders = true
    model.preferences.folderWidth = 224
    model.preferences.listWidth = 308
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.appearance = NSAppearance(named: .aqua)
    let host = NSHostingView(rootView: LibraryView(model: model))
    window.contentView = host
    window.center()
    window.orderBackOnBuiltInDisplay()
    await model.connect(folder, preferred: Self.article)
    for _ in 0..<120 {
      if model.current == Self.article && !model.switching && !model.indexing { break }
      try await Task.sleep(for: .milliseconds(30))
    }
    XCTAssertEqual(model.current, Self.article)
    for path in ["개발", "개발/프로젝트", Self.project] { model.toggleFolderExpansion(path) }
    XCTAssertEqual(model.mode, .reading)
    func snap(_ name: String) async throws {
      try await Task.sleep(for: .milliseconds(420))
      let view = try XCTUnwrap(host.superview)
      view.layoutSubtreeIfNeeded()
      window.displayIfNeeded()
      let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: bitmap)
      if ["Callouts", "Scroll", "Returned", "VisualCode"].contains(name) {
        let scale = CGFloat(bitmap.pixelsWide) / view.bounds.width
        let titleCenter = (view.bounds.width + 224 + 308) * 0.5
        // The title is checked where it falls between two mode buttons while search is expanded.
        let columns: Range<CGFloat> = name == "VisualCode" ? -66 ..< -24 : -19 ..< -11
        var ink = 0
        for y in Int(12 * scale)..<Int(42 * scale) {
          for x in Int(
            (titleCenter + columns.lowerBound) * scale)..<Int(
              (titleCenter + columns.upperBound) * scale)
          {
            if let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
              color.alphaComponent > 0.5, color.brightnessComponent < 0.7
            {
              ink += 1
            }
          }
        }
        if name == "Callouts" || name == "Returned" {
          XCTAssertEqual(ink, 0)
        } else {
          XCTAssertGreaterThan(ink, 25, name)
        }
      }
      if name == "Callouts" || name == "Returned" || name == "Scroll" {
        let scale = CGFloat(bitmap.pixelsWide) / view.bounds.width
        var summaryInk = 0
        var warningInk = 0
        var saturated = 0
        for y in Int(54 * scale)..<Int(780 * scale) {
          for x in Int(609 * scale)..<Int(645 * scale) {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            if color.blueComponent - color.redComponent > 0.07 { summaryInk += 1 }
            if color.redComponent - color.blueComponent > 0.12 { warningInk += 1 }
            if abs(color.redComponent - color.blueComponent) > 0.46 { saturated += 1 }
          }
        }
        if name != "Scroll" { XCTAssertGreaterThan(summaryInk, 20, name) }
        XCTAssertGreaterThan(warningInk, 20, name)
        XCTAssertLessThan(saturated, 8, name)
      }
      if ["Callouts", "Scroll", "Returned"].contains(name) {
        let scale = CGFloat(bitmap.pixelsWide) / view.bounds.width
        var folderIcons: [CGFloat] = []
        for y in Int(200 * scale)..<Int(760 * scale) {
          let rowY = CGFloat(y) / scale
          if let last = folderIcons.last, rowY - last < 20 { continue }
          for x in Int(34 * scale)..<Int(105 * scale) {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            if color.greenComponent - color.redComponent > 0.18 {
              folderIcons.append(rowY)
              break
            }
          }
        }
        XCTAssertGreaterThanOrEqual(folderIcons.count, 16, name)
        // The first few rows can be pinned ancestors or partially covered by a pinned row.
        for (previous, next) in zip(folderIcons.dropFirst(5), folderIcons.dropFirst(6)) {
          XCTAssertEqual(next - previous, FolderTreeLayout.rowHeight, accuracy: 1, name)
        }
      }
      if ["Mermaid", "DarkMermaid", "VisualMermaid"].contains(name) {
        let scale = CGFloat(bitmap.pixelsWide) / view.bounds.width
        let top = name == "VisualMermaid" ? 435 : 303
        var edges = 0
        var firstEdge = bitmap.pixelsWide
        var lastEdge = 0
        for y in Int(CGFloat(top) * scale)..<Int(CGFloat(top + 180) * scale) {
          for x in stride(from: Int(620 * scale), to: Int(1300 * scale), by: 3) {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            if color.greenComponent - color.redComponent > 0.08 {
              edges += 1
              firstEdge = min(firstEdge, x)
              lastEdge = max(lastEdge, x)
            }
          }
        }
        XCTAssertGreaterThan(edges, 100, name)
        XCTAssertGreaterThan(CGFloat(lastEdge - firstEdge) / scale, 500, name)
      }
      let bytes = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
      try bytes.write(to: output.appending(path: "Folio-" + name + ".png"))
    }
    try await snap("Callouts")
    func collect(_ root: NSView) -> [NSScrollView] {
      let children = root.subviews.flatMap(collect)
      if let scroll = root as? NSScrollView { return [scroll] + children }
      return children
    }
    let scrolls = collect(host)
    let folders = try XCTUnwrap(
      scrolls.first { $0.frame.width < 240 && $0.frame.width > 150 && $0.frame.height > 400 })
    let reader = try XCTUnwrap(
      scrolls.first {
        $0.frame.width > 500 && $0.frame.height > 430 && !($0.documentView is NSTextView)
      })
    for view in [folders, reader] {
      view.contentView.scroll(to: NSPoint(x: 0, y: 265))
      view.reflectScrolledClipView(view.contentView)
    }
    try await snap("Scroll")
    XCTAssertGreaterThan(reader.contentView.bounds.minY, 80)
    XCTAssertGreaterThan(folders.contentView.bounds.minY, 80)
    reader.contentView.scroll(to: .zero)
    reader.reflectScrolledClipView(reader.contentView)
    try await snap("Returned")
    reader.contentView.scroll(to: NSPoint(x: 0, y: 280))
    reader.reflectScrolledClipView(reader.contentView)
    try await Task.sleep(for: .milliseconds(220))
    await model.select(Self.media)
    try await Task.sleep(for: .milliseconds(240))
    XCTAssertLessThanOrEqual(reader.contentView.bounds.minY, 2)
    XCTAssertEqual(model.readingHeader?.title, "주간 응답 시간")
    await model.select(Self.article)
    try await Task.sleep(for: .milliseconds(240))
    XCTAssertEqual(model.readingHeader?.title, "노트 검색과 색인")
    model.setMode(.visual)
    try await snap("VisualCode")
    let before = try vault.read(Self.article)
    XCTAssertEqual(model.visual?.document.markdown, before.text)
    await model.select(Self.media)
    XCTAssertEqual(model.mode, .reading)
    model.setMode(.visual)
    let visual = try XCTUnwrap(model.visual)
    let table = try XCTUnwrap(visual.document.blocks.first { $0.table != nil })
    let image = try XCTUnwrap(
      visual.document.blocks.first {
        if case .image = $0.kind { return true }
        return false
      })
    visual.edit(image.id) { $0.place(.right) }
    visual.edit(table.id) {
      $0.place(.left)
      $0.alignColumn(0, .center)
    }
    _ = await model.flush()
    try await snap("Alignment")
    let cell = visual.fieldID(table.id, row: 1, column: 2)
    visual.controller.select(id: cell, range: NSRange(location: 0, length: 4))
    XCTAssertEqual(visual.controller.selectedText, "24ms")
    visual.controller.insert("21ms")
    _ = await model.flush()
    let saved = try vault.read(Self.media).text
    XCTAssertTrue(saved.contains("21ms"))
    XCTAssertTrue(saved.contains("| :---: | ---: | ---: |"))
    XCTAssertTrue(saved.contains(MediaAlignment.right.comment))
    model.setMode(.reading)
    var options = LibraryOptions()
    options.layout = .gallery
    model.setLibraryOptions(options)
    try await snap("Gallery")
    options.layout = .attachments
    model.setLibraryOptions(options)
    try await snap("Attachments")
    model.setLibraryOptions(.init())
    await model.select(Self.article)
    window.appearance = NSAppearance(named: .darkAqua)
    try await snap("DarkCallouts")
    XCTAssertEqual(try vault.read(Self.article).version, before.version)
    await model.select(Self.diagrams)
    let initial = try vault.read(Self.diagrams)
    try await Task.sleep(for: .seconds(1))
    try await snap("DarkMermaid")
    window.appearance = NSAppearance(named: .aqua)
    try await snap("Mermaid")
    XCTAssertEqual(try vault.read(Self.diagrams).version, initial.version)
    model.setMode(.visual)
    try await Task.sleep(for: .milliseconds(450))
    let editor = try XCTUnwrap(model.visual)
    let flow = try XCTUnwrap(editor.document.blocks.first { $0.language == "mermaid" })
    editor.focus(flow.id)
    try await Task.sleep(for: .milliseconds(200))
    let range = (flow.content as NSString).range(of: "메모 편집")
    editor.controller.select(id: flow.id, range: range)
    XCTAssertEqual(editor.controller.selectedText, "메모 편집")
    editor.controller.insert("문장 수정")
    _ = await model.flush()
    // The diagram is drawn in another process after typing stops.
    try await Task.sleep(for: .seconds(3))
    try await snap("VisualMermaid")
    XCTAssertEqual(
      try vault.read(Self.diagrams).text,
      initial.text.replacingOccurrences(of: "메모 편집", with: "문장 수정"))
    editor.undo.undo()
    _ = await model.flush()
    XCTAssertEqual(try vault.read(Self.diagrams).text, initial.text)
    editor.controller.select(
      id: flow.id, range: NSRange(location: 0, length: (flow.content as NSString).length))
    editor.controller.insert("flowchart LR\n    A[메모 --> B")
    model.setMode(.reading)
    try await snap("MermaidError")

  }

  private func createChart(in vault: Vault) throws {
    let image = NSImage(size: NSSize(width: 680, height: 266))
    image.lockFocus()
    NSColor(calibratedRed: 0.91, green: 0.96, blue: 0.95, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: 680, height: 266).fill()
    let line = NSBezierPath()
    for (i, y) in [216, 162, 180, 113, 138, 75, 47].enumerated() {
      let point = NSPoint(x: 48 + i * 97, y: y)
      if i == 0 { line.move(to: point) } else { line.line(to: point) }
      NSColor.systemTeal.setFill()
      NSBezierPath(ovalIn: NSRect(x: point.x - 8, y: point.y - 8, width: 16, height: 16)).fill()
    }
    line.lineWidth = 6
    NSColor.systemTeal.setStroke()
    line.stroke()
    image.unlockFocus()
    let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
    _ = try vault.addAttachment(
      Self.project + "/추이.png", data: XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    )
  }
}
