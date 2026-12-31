import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class FolderPathPreviewTests: XCTestCase {
  func testFolderPathsRenderAtListWidthsAndInBothAppearances() async throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else {
      throw XCTSkip("Set FOLIO_SNAPSHOTS for native rendering")
    }
    _ = NSApplication.shared
    let domain = "FolioFolderPathPreview." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "보관함")
    let deep = "엔지니어/개발도구 설정/프로젝트/2026/회의"
    let long = deep + "/데스크톱 프로젝트/키보드 단축키와 접근성 개선 사항 및 다음 버전 회의 자료"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1260, height: 720),
      styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    defer {
      window.orderOut(nil)
      window.contentView = nil
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    try FileManager.default.createDirectory(
      at: root.appending(path: long), withIntermediateDirectories: true)
    try FileManager.default.createDirectory(
      at: root.appending(path: "개인/2026/회의"), withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let sample = NSImage(size: NSSize(width: 360, height: 150), flipped: false) { rect in
      NSColor.systemTeal.withAlphaComponent(0.15).setFill()
      rect.fill()
      NSColor.systemTeal.setFill()
      for (index, length) in [180, 270, 150, 225].enumerated() {
        NSBezierPath(
          roundedRect: NSRect(x: 24, y: 24 + index * 28, width: length, height: 16),
          xRadius: 4, yRadius: 4
        ).fill()
      }
      return true
    }
    let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(sample.tiffRepresentation)))
    let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    _ = try vault.addAttachment(deep + "/preview.png", data: png)
    let note = deep + "/회의 메모.md"
    _ = try vault.create(
      note,
      text:
        "# 회의 메모\n\n이번 주 작업 내역을 검토하고 다음 배포 일정을 정한다.\n\n![작업 내역](preview.png)\n\n## 다음 회의\n\n- 단축키 충돌 확인\n- 변경 사항 문서화\n"
    )
    _ = try vault.create("엔지니어/직접 메모.md", text: "# 직접 메모\n\n폴더에 바로 저장한 메모.\n")
    _ = try vault.create("개인/2026/회의/회의 메모.md", text: "# 회의 메모\n\n일정을 정리한다.\n")
    _ = try vault.create("최상위.md", text: "# 최상위\n")
    let longNote = long + "/릴리스 체크리스트.md"
    _ = try vault.create(
      longNote, text: "# 릴리스 체크리스트\n\n메뉴와 키보드 단축키를 확인한다.\n\n![작업](../../preview.png)")
    model.preferences.showFolders = true
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    let host = LibraryView.hostingView(for: model)
    window.contentView = host
    window.orderBackOnBuiltInDisplay()
    await model.connect(root, preferred: note)
    for _ in 0..<150 {
      if !model.indexing && !model.switching && model.current == note { break }
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertEqual(model.current, note)
    XCTAssertTrue(model.preferences.showFolderPaths)
    let item = try XCTUnwrap(model.activeVault)
    model.setAppearance(FolderAppearance(symbol: "briefcase", colorID: "보라"), for: deep, in: item)
    model.setAppearance(
      FolderAppearance(symbol: "house", colorID: "분홍"), for: "개인/2026/회의", in: item)
    try FileManager.default.createDirectory(
      at: URL(fileURLWithPath: output), withIntermediateDirectories: true)

    func capture(_ name: String) async throws {
      try await Task.sleep(for: .milliseconds(250))
      let view = try XCTUnwrap(window.contentView)
      view.layoutSubtreeIfNeeded()
      window.displayIfNeeded()
      let image = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: image)
      if name == "Standard" {
        let scale = CGFloat(image.pixelsWide) / view.bounds.width
        let right = Int(model.preferences.folderWidth + model.preferences.listWidth - 22)
        let runs = (60..<Int(view.bounds.height - 40)).filter { y in
          (0..<40).allSatisfy { dx in
            guard
              let color = image.colorAt(
                x: Int(CGFloat(right - 43 + dx) * scale), y: Int(CGFloat(y) * scale)
              )?.usingColorSpace(.sRGB)
            else { return false }
            return color.blueComponent - color.redComponent > 0.35
              && color.greenComponent - color.redComponent > 0.35
          }
        }
        XCTAssertGreaterThanOrEqual(runs.count, 4, "The list should draw the attachment previews")
      }
      try XCTUnwrap(image.representation(using: .png, properties: [:])).write(
        to: URL(fileURLWithPath: output).appending(path: "FolderPaths-\(name).png"))
    }
    for (name, width, listWidth, appearance) in [
      ("Narrow", 840.0, 230.0, NSAppearance.Name.aqua),
      ("Standard", 1260.0, 290.0, NSAppearance.Name.aqua),
      ("WideDark", 1260.0, 410.0, NSAppearance.Name.darkAqua),
    ] {
      model.preferences.listWidth = listWidth
      window.setContentSize(NSSize(width: width, height: 720))
      window.appearance = NSAppearance(named: appearance)
      try await capture(name)
    }
    model.preferences.showFolderPaths = false
    XCTAssertFalse(Preferences(defaults: defaults).showFolderPaths)
    try await capture("Hidden")
    model.preferences.showFolderPaths = true
    model.preferences.listWidth = 230
    window.setContentSize(NSSize(width: 840, height: 720))
    await model.select(longNote)
    try await capture("Long")
    await model.select(note)
    window.setContentSize(NSSize(width: 1260, height: 720))
    model.preferences.listWidth = 290
    await model.selectScope(.folder("엔지니어"))
    XCTAssertEqual(model.filter, .folder("엔지니어"))
    try await capture("Subfolders")
    model.preferences.interfaceText.size = 17
    try await capture("Large")
  }
}
