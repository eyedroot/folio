import AppKit
import FolioPanels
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
    XCTAssertEqual(
      note.allowedContentTypes,
      [
        UTType(filenameExtension: "md") ?? .plainText,
        UTType(filenameExtension: "xlsx") ?? .spreadsheet, .html,
      ])
    let parent = FileSelection.parentFolder.panel(directory: folder)
    XCTAssertTrue(parent.canChooseDirectories)
    XCTAssertFalse(parent.canChooseFiles)
    XCTAssertEqual(parent.directoryURL, folder)
    let attachment = FileSelection.attachment.panel()
    XCTAssertTrue(attachment.canChooseFiles)
    XCTAssertFalse(attachment.canChooseDirectories)
    XCTAssertEqual(attachment.title, "첨부 파일 선택")
    XCTAssertEqual(attachment.prompt, "복사하고 링크 삽입")
  }

  func testRequestRoundTripsSelectionAndInitialFolder() throws {
    let folder = URL(fileURLWithPath: "/tmp/folio-panel-tests", isDirectory: true)
    for purpose: FileSelection in [.vault, .note, .parentFolder, .attachment] {
      let sent = FilePickerRequest(purpose: purpose, directory: folder)
      let received = try JSONDecoder().decode(
        FilePickerRequest.self, from: JSONEncoder().encode(sent))
      XCTAssertEqual(received.purpose, purpose)
      XCTAssertEqual(received.directory, folder)
    }
  }

  func testInvalidSelectionCannotBecomeAVault() {
    XCTAssertThrowsError(try FilePicker.resolveSelection(Data("unrecognized".utf8)))
  }
}
