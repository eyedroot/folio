import AppKit
import FolioCore
import XCTest

@testable import FolioApp

@MainActor final class WelcomeTests: XCTestCase {
  func testDropClassifiesFoldersAndSupportedDocuments() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let note = root.appending(path: "Note.MD")
    let other = root.appending(path: "Other.bin")
    try Data("hello".utf8).write(to: note)
    try Data("hello".utf8).write(to: other)
    XCTAssertEqual(WelcomeDrop.classify(root), .vault(root))
    XCTAssertEqual(WelcomeDrop.classify(note), .note(note))
    for name in ["Report.PDF", "Notes.json", "List.csv", "Chart.xlsx", "Page.htm", "Budget.xls"] {
      let file = root.appending(path: name)
      try Data("sample".utf8).write(to: file)
      XCTAssertEqual(WelcomeDrop.classify(file), .note(file))
    }
    XCTAssertNil(WelcomeDrop.classify(other))
    XCTAssertNil(WelcomeDrop.classify(root.appending(path: "missing.md")))
    XCTAssertNil(WelcomeDrop.classify(URL(string: "https://example.com/note.md")!))
    let drag = NSPasteboard.withUniqueName()
    defer { drag.releaseGlobally() }
    XCTAssertTrue(drag.writeObjects([note as NSURL]))
    XCTAssertEqual(WelcomeDrop.preview(drag), .note(note))
    drag.clearContents()
    XCTAssertTrue(drag.writeObjects([note as NSURL, other as NSURL]))
    XCTAssertNil(WelcomeDrop.preview(drag))
    let provider = NSItemProvider(object: note as NSURL)
    let loaded = await WelcomeDrop.load(provider)
    XCTAssertEqual(loaded, .note(note))
  }

  func testDroppedFolderOpensAsVaultWithoutChangingItsFiles() async throws {
    let domain = "FolioWelcome." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let root = base.appending(path: "vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    let note = try vault.create("note.md", text: "# Original\n")
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    let drop = try XCTUnwrap(WelcomeDrop.classify(root))
    await drop.open(in: model)
    XCTAssertEqual(model.vault?.root.resolvingSymlinksInPath(), root.resolvingSymlinksInPath())
    XCTAssertEqual(try vault.read(note.path).text, "# Original\n")
  }
}
