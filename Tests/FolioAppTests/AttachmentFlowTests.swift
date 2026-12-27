import AppKit
import FolioCore
import FolioStrings
import UniformTypeIdentifiers
import XCTest

@testable import FolioApp

@MainActor final class AttachmentFlowTests: XCTestCase {
  func testDroppedFilesBecomeVisibleInTheActiveNoteAndSurviveReopening() async throws {
    let domain = "FolioDrop." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let vaultRoot = base.appending(path: "보관함")
    let model = Workspace(
      preferences: Preferences(defaults: defaults), support: base, isolated: true)
    defer {
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    try FileManager.default.createDirectory(
      at: vaultRoot.appending(path: "일상"), withIntermediateDirectories: true)
    let vault = try Vault(root: vaultRoot)
    let note = try vault.create("일상/하루.md", text: "# 하루\n")
    _ = try vault.create("다른 메모.md", text: "# 다른 메모")
    try vault.createFolder("Attachments")
    let file = base.appending(path: "report (1).pdf")
    try Data("report".utf8).write(to: file)
    let bitmap = try XCTUnwrap(
      NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    let image = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    let originalURL = try vault.addAttachment("Attachments/cat.png", data: image)
    await model.connect(vaultRoot, preferred: note.path)
    for _ in 0..<150 {
      if !model.indexing && !model.switching && model.current == note.path { break }
      try await Task.sleep(for: .milliseconds(25))
    }
    let session = try XCTUnwrap(model.session)
    let id = session.documentID
    XCTAssertTrue(model.reading)
    XCTAssertEqual(
      model.attachmentURL(name: "cat.png", from: note.path, vault: vault)?.lastPathComponent,
      "cat.png")
    let png = NSItemProvider(item: image as NSData, typeIdentifier: UTType.png.identifier)
    png.suggestedName = "new.png"
    await model.acceptAttachments(
      [NSItemProvider(object: originalURL as NSURL), png, NSItemProvider(object: file as NSURL)],
      documentID: id)
    XCTAssertNil(model.notice)
    XCTAssertEqual(model.successToast.message, L("Attachments added"))
    XCTAssertEqual(model.mode, .visual)
    let visual = try XCTUnwrap(model.visual)
    let images = visual.document.blocks.compactMap { block -> String? in
      guard case .image(let path) = block.kind else { return nil }
      return path
    }
    XCTAssertEqual(images, ["../Attachments/cat.png", "new.png"])
    XCTAssertEqual(try Data(contentsOf: vaultRoot.appending(path: "일상/new.png")), image)
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: vaultRoot.appending(path: "일상/cat.png").path))
    XCTAssertEqual(
      try Data(contentsOf: vaultRoot.appending(path: "일상/report (1).pdf")), Data("report".utf8))
    XCTAssertTrue(session.text.contains("[report (1).pdf](report%20%281%29.pdf)"), session.text)
    await model.select("다른 메모.md")
    await model.acceptAttachments([png], documentID: id)
    XCTAssertEqual(session.text, "# 다른 메모")
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: vaultRoot.appending(path: "new.png").path))
    await model.select(note.path)
    XCTAssertTrue(model.reading)
    XCTAssertEqual(
      model.readingSnapshot?.document.records.filter {
        if case .image = $0.block { return true }
        return false
      }.count, 2)
    XCTAssertEqual(try model.history.entries(vault: vault, path: note.path).count, 1)
    XCTAssertEqual(try vault.read(note.path).text, session.text)
  }
}
