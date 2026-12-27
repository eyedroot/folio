import AppKit
import FolioCore
import FolioPanels
import SwiftUI
import UniformTypeIdentifiers
import XCTest

@testable import FolioApp

@MainActor final class FilePickerTests: XCTestCase {
  func testSelectionCanBeResolvedAndSavedForTheNextLaunch() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let folder = root.appending(path: "노트 검증")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let selection = try folder.bookmarkData(
      options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    let received = try FilePicker.resolveSelection(selection)
    XCTAssertEqual(received.resolvingSymlinksInPath().path, folder.resolvingSymlinksInPath().path)
    let persistent = try received.bookmarkData(
      options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    var stale = false
    let restored = try URL(
      resolvingBookmarkData: persistent, options: [.withoutUI, .withSecurityScope],
      relativeTo: nil, bookmarkDataIsStale: &stale)
    XCTAssertEqual(restored.resolvingSymlinksInPath().path, folder.resolvingSymlinksInPath().path)
  }

  func testSelectionPanelsKeepTheirIntendedTypesAndOptions() throws {
    let folder = FileManager.default.temporaryDirectory.appending(
      path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let vault = FileSelection.vault.panel()
    XCTAssertTrue(vault.canChooseDirectories)
    XCTAssertFalse(vault.canChooseFiles)
    XCTAssertTrue(vault.canCreateDirectories)
    XCTAssertEqual(vault.prompt, "보관함 열기")
    let note = FileSelection.note.panel(directory: folder)
    XCTAssertTrue(note.canChooseFiles)
    XCTAssertFalse(note.canChooseDirectories)
    XCTAssertEqual(note.directoryURL, folder)
    for ext in ["md", "xlsx", "html", "htm", "pdf", "csv", "json", "xls"] {
      XCTAssertTrue(
        note.allowedContentTypes.contains(try XCTUnwrap(UTType(filenameExtension: ext))), ext)
    }
    XCTAssertEqual(Set(note.allowedContentTypes).count, note.allowedContentTypes.count)
    XCTAssertFalse(note.allowedContentTypes.contains(.application))
    for ext in ["docx", "mp3", "txt", "tsv"] {
      XCTAssertFalse(
        note.allowedContentTypes.contains(try XCTUnwrap(UTType(filenameExtension: ext))))
    }
    let parent = FileSelection.parentFolder.panel(directory: folder)
    XCTAssertTrue(parent.canChooseDirectories)
    XCTAssertFalse(parent.canChooseFiles)
    XCTAssertEqual(parent.directoryURL, folder)
    let attachment = FileSelection.attachment.panel()
    XCTAssertTrue(attachment.canChooseFiles)
    XCTAssertFalse(attachment.canChooseDirectories)
    XCTAssertEqual(attachment.title, "첨부 파일 선택")
    XCTAssertEqual(attachment.prompt, "복사하고 링크 삽입")
    let image = FileSelection.image.panel(directory: folder)
    XCTAssertTrue(image.canChooseFiles)
    XCTAssertFalse(image.canChooseDirectories)
    XCTAssertFalse(image.allowsMultipleSelection)
    XCTAssertEqual(image.directoryURL, folder)
    XCTAssertEqual(image.title, "이미지 삽입")
    XCTAssertEqual(image.prompt, "삽입")
    for ext in NoteAttachment.imageTypes {
      XCTAssertTrue(
        image.allowedContentTypes.contains(try XCTUnwrap(UTType(filenameExtension: ext))), ext)
    }
    XCTAssertEqual(Set(image.allowedContentTypes).count, image.allowedContentTypes.count)
    for ext in ["pdf", "txt", "mp3", "html"] {
      XCTAssertFalse(
        image.allowedContentTypes.contains(try XCTUnwrap(UTType(filenameExtension: ext))), ext)
    }
  }

  func testRequestRoundTripsSelectionFolderAndAppearance() throws {
    let folder = URL(fileURLWithPath: "/tmp/folio-panel-tests", isDirectory: true)
    for purpose: FileSelection in [.vault, .newVault, .note, .parentFolder, .attachment, .image] {
      for mode in AppAppearance.allCases {
        let sent = FilePickerRequest(purpose: purpose, directory: folder, appearance: mode.native)
        let received = try JSONDecoder().decode(
          FilePickerRequest.self, from: JSONEncoder().encode(sent))
        XCTAssertEqual(received.purpose, purpose)
        XCTAssertEqual(received.directory, folder)
        XCTAssertEqual(received.appearance?.name, mode.native?.name)
      }
    }
  }

  func testANewVaultNeverReplacesAFolder() async throws {
    let domain = "FolioTests." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base.appending(path: "Support"),
      isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    let panel = FileSelection.newVault.chooser(directory: base)
    XCTAssertFalse(panel is NSOpenPanel)
    XCTAssertEqual(panel.prompt, "보관함 만들기")
    let wanted = base.appending(path: "내 메모".decomposedStringWithCanonicalMapping)
    let folder = try FileSelection.newVault.accept(wanted)
    let names = try FileManager.default.contentsOfDirectory(atPath: base.path)
    XCTAssertTrue(names.contains { $0.unicodeScalars.elementsEqual("내 메모".unicodeScalars) })

    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1100, height: 720),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    window.titlebarAppearsTransparent = true
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.orderBackOnBuiltInDisplay()
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }
    try await capture(window, "Welcome")
    await model.start(folder)
    for _ in 0..<100 where model.indexing { try await Task.sleep(for: .milliseconds(50)) }
    try await capture(window, "NewVault")
    XCTAssertEqual(model.name, "내 메모")
    XCTAssertEqual(model.mode, .visual)
    XCTAssertNil(model.notice)
    XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])

    model.session?.edit("# 첫 메모\n")
    let saved = await model.flush()
    XCTAssertTrue(saved)
    XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).count, 1)

    let file = folder.appending(path: "note.md")
    try Data("text".utf8).write(to: file)
    XCTAssertThrowsError(try FileSelection.newVault.accept(wanted)) {
      XCTAssertEqual(($0 as? CocoaError)?.code, .fileWriteFileExists)
    }
    XCTAssertEqual(try Data(contentsOf: file), Data("text".utf8))
  }

  private func capture(_ window: NSWindow, _ name: String) async throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    try await Task.sleep(for: .milliseconds(500))
    let view = try XCTUnwrap(window.contentView)
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
      .write(to: URL(filePath: output).appending(path: name + ".png"))
  }

  func testInvalidSelectionCannotBecomeAVault() {
    XCTAssertThrowsError(try FilePicker.resolveSelection(Data("unrecognized".utf8)))
  }
}
