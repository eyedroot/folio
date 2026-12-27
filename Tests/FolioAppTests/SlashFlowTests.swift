import AppKit
import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class SlashFlowTests: XCTestCase {
  private var window: NSWindow!
  private var model: Workspace!
  private var vault: Vault!

  private func withEditor(_ text: String, _ exercise: () async throws -> Void) async throws {
    _ = NSApplication.shared
    let domain = "FolioSlash." + UUID().uuidString
    let base = FileManager.default.temporaryDirectory.appending(path: domain)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    let root = base.appending(path: "보관함")
    try FileManager.default.createDirectory(
      at: root.appending(path: "업무"), withIntermediateDirectories: true)
    vault = try Vault(root: root)
    _ = try vault.create("업무/회의.md", text: "# 주간 회의\n\n안건을 정리한다.")
    _ = try vault.create("현재.md", text: text)
    model = Workspace(preferences: Preferences(defaults: defaults), support: base, isolated: true)
    window = NSWindow(
      contentRect: NSRect(x: 100, y: 100, width: 1200, height: 760),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: LibraryView(model: model))
    window.orderBackOnBuiltInDisplay()
    defer {
      window.contentView = nil
      window.orderOut(nil)
      model.tearDown()
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: base)
    }
    await model.connect(root, preferred: "현재.md")
    try await wait { self.model.current == "현재.md" && !self.model.indexing }
    try await exercise()
  }

  private func wait(_ check: () -> Bool, line: UInt = #line) async throws {
    for _ in 0..<150 where !check() { try await Task.sleep(for: .milliseconds(20)) }
    XCTAssertTrue(check(), line: line)
  }

  private func press(_ characters: String, code: UInt16 = 0) async throws {
    let event = try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: characters,
        charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
    try XCTUnwrap(window.firstResponder).keyDown(with: event)
    try await Task.sleep(for: .milliseconds(30))
  }

  private func type(_ text: String) async throws {
    for character in text { try await press(String(character)) }
  }

  func testVisualCommandsInsertTablesAndEmbedsAndKeepTyping() async throws {
    try await withEditor("앞 문단") {
      model.setMode(.visual)
      let editor = try XCTUnwrap(model.visual)
      editor.insertBlock("")
      try await wait { self.window.firstResponder is NSTextView }
      try await type("/embed ")
      let menu = try XCTUnwrap(window.childWindows?.first)
      XCTAssertFalse(menu.canBecomeKey)
      try await snap(menu)
      try await press("\r", code: 36)
      try await wait { self.window.childWindows?.isEmpty != false }
      try await wait { editor.controller.displayText == "" }
      try await type("next")
      XCTAssertEqual(editor.document.markdown, "앞 문단\n\n![[업무/회의.md]]\n\nnext")
      try await type(" /table")
      try await press("\r", code: 36)
      try await wait { editor.document.blocks.last?.table != nil }
      try await wait { editor.controller.displayText == "항목" }
      let saved = await model.flush()
      XCTAssertTrue(saved)
      XCTAssertEqual(
        try vault.read("현재.md").text,
        "앞 문단\n\n![[업무/회의.md]]\n\nnext \n\n| 항목 | 내용 |\n| --- | --- |\n|  |  |")
      editor.undo.undo()
      XCTAssertNil(editor.document.blocks.last?.table)
    }
  }

  func testTypingBeforeTheEmbedRedrawKeepsTheCaretAfterTheFirstLetter() async throws {
    try await withEditor("앞 문단") {
      model.setMode(.visual)
      let editor = try XCTUnwrap(model.visual)
      editor.insertBlock("")
      try await wait {
        editor.controller.displayText == "" && self.window.firstResponder is NSTextView
      }
      editor.insertCommandBlock("![[업무/회의.md]]")
      editor.controller.insert("n")
      try await Task.sleep(for: .milliseconds(100))
      editor.controller.insert("ext")
      XCTAssertEqual(editor.document.markdown, "앞 문단\n\n![[업무/회의.md]]\n\nnext")
    }
  }

  func testSourceFocusSurvivesDelayedMount() async throws {
    try await withEditor("앞 문단") {
      window.contentView = nil
      model.setMode(.source)
      model.focusMountedSource(try XCTUnwrap(model.session?.documentID))
      try await Task.sleep(for: .milliseconds(80))
      window.contentView = NSHostingView(rootView: LibraryView(model: model))
      try await wait { self.model.editor.text != nil && self.window.firstResponder is NSTextView }
    }
  }

  func testSourceCommandsUseArrowsEscapeAndUndo() async throws {
    try await withEditor("앞 문단") {
      model.setMode(.source)
      try await wait { self.model.editor.text != nil && self.window.firstResponder is NSTextView }
      model.editor.focusAtEnd()
      try await type(" /heading")
      try await press("", code: 125)
      try await press("\r", code: 36)
      XCTAssertEqual(model.editor.text, "## 앞 문단 ")
      try await type("/link ")
      try await press("\r", code: 36)
      XCTAssertEqual(model.editor.text, "## 앞 문단 [[업무/회의.md]]")
      try await type(" /")
      XCTAssertEqual(window.childWindows?.count, 1)
      try await press("\u{1B}", code: 53)
      XCTAssertNotEqual(window.childWindows?.count, 1)
      XCTAssertEqual(model.editor.text, "## 앞 문단 [[업무/회의.md]] /")
      let saved = await model.flush()
      XCTAssertTrue(saved)
      XCTAssertEqual(try vault.read("현재.md").text, "## 앞 문단 [[업무/회의.md]] /")
    }
  }

  func testImageCommandOffersAnAddressFieldBeforeOpeningTheFilePicker() async throws {
    try await withEditor("# 제목\n\n앞 ") {
      var opened = false
      model.chooseImage = {
        opened = true
        return nil
      }
      model.setMode(.source)
      try await wait { self.model.editor.text != nil && self.window.firstResponder is NSTextView }
      model.editor.focusAtEnd()
      try await type("/image")
      try await press("\r", code: 36)
      try await wait { self.window.attachedSheet != nil || opened }
      XCTAssertFalse(opened)
      let sheet = try XCTUnwrap(window.attachedSheet)
      try await wait { (sheet.firstResponder as? NSTextView)?.isFieldEditor == true }
      XCTAssertEqual(model.session?.text, "# 제목\n\n앞 /image")
      sheet.appearance = NSAppearance(named: .aqua)
      try await snap(sheet, prefix: "ImageSource")
      let urlField = try XCTUnwrap(sheet.firstResponder as? NSTextView)
      urlField.insertText("file:///tmp/test.png", replacementRange: urlField.selectedRange())
      try await Task.sleep(for: .milliseconds(100))
      urlField.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      try await Task.sleep(for: .milliseconds(100))
      XCTAssertTrue(window.attachedSheet === sheet)
      XCTAssertEqual(model.session?.text, "# 제목\n\n앞 /image")
      sheet.appearance = NSAppearance(named: .darkAqua)
      try await snap(sheet, prefix: "ImageSource-Invalid")
      sheet.cancelOperation(nil)
      try await wait { self.window.attachedSheet == nil }
      XCTAssertFalse(opened)
      XCTAssertEqual(model.session?.text, "# 제목\n\n앞 /image")
    }
  }

  private func chooseFileFromImageSheet() async throws {
    try await wait {
      (self.window.attachedSheet?.firstResponder as? NSTextView)?.isFieldEditor == true
    }
    model.chooseImageFile(at: try XCTUnwrap(model.imageInsertion))
    try await wait { self.window.attachedSheet == nil }
  }

  func testSourceImageURLCommandReplacesOnlyTheCommandAndSupportsUndo() async throws {
    try await withEditor("# 제목\r\n\r\n앞\r\n\r\n뒤") {
      model.chooseImage = {
        XCTFail("URL insertion must not open a file picker")
        return nil
      }
      model.setMode(.source)
      try await wait { self.model.editor.text != nil && self.window.firstResponder is NSTextView }
      let field = try XCTUnwrap(window.firstResponder as? NSTextView)
      let index = (field.string as NSString).range(of: "뒤").location
      field.setSelectedRange(NSRange(location: index, length: 0))
      try await type("/image")
      let before = field.string
      field.undoManager?.removeAllActions()
      try await press("\r", code: 36)
      try await wait {
        (self.window.attachedSheet?.firstResponder as? NSTextView)?.isFieldEditor == true
      }
      let sheet = try XCTUnwrap(window.attachedSheet)
      let address = "https://cdn.example/transform(1)?type=png&key=a%2Fb"
      let urlField = try XCTUnwrap(sheet.firstResponder as? NSTextView)
      urlField.insertText(
        "https://cdn.example/photo.png", replacementRange: urlField.selectedRange())
      try await snap(sheet, prefix: "ImageSource-URL")
      urlField.selectAll(nil)
      urlField.insertText(address, replacementRange: urlField.selectedRange())
      urlField.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      try await wait { self.window.attachedSheet == nil }
      let inserted = "# 제목\r\n\r\n앞\r\n\r\n![](<\(address)>)\r\n\r\n뒤"
      XCTAssertEqual(field.string, inserted)
      XCTAssertEqual(model.session?.text, inserted)
      XCTAssertIdentical(window.firstResponder, field)
      XCTAssertEqual(field.selectedRange().location, (inserted as NSString).range(of: "뒤").location)
      XCTAssertTrue(field.tryToPerform(Selector(("undo:")), with: nil))
      XCTAssertEqual(model.session?.text, before)
      XCTAssertTrue(field.tryToPerform(Selector(("redo:")), with: nil))
      XCTAssertEqual(model.session?.text, inserted)
      let saved = await model.flush()
      XCTAssertTrue(saved)
      XCTAssertEqual(try vault.read("현재.md").text, inserted)
      XCTAssertTrue(NoteMetadata(text: inserted, path: "현재.md").attachments.isEmpty)
    }
  }

  private func makeImage() throws -> URL {
    let url = vault.root.deletingLastPathComponent().appending(path: "sample.png")
    let image = NSImage(size: NSSize(width: 320, height: 160), flipped: false) {
      NSColor.systemTeal.setFill()
      $0.fill()
      return true
    }
    let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: url)
    return url
  }

  func testVisualImageCommandCancelsWithoutEditingThenReplacesOnlyTheCommand() async throws {
    try await withEditor("# 제목\n\n**앞** 뒤") {
      model.setMode(.visual)
      let editor = try XCTUnwrap(model.visual)
      editor.focus(1, offset: 2)
      try await wait {
        editor.controller.displayText == "앞 뒤" && self.window.firstResponder is NSTextView
      }
      let field = try XCTUnwrap(window.firstResponder as? NSTextView)
      try await type("/")
      try await snap(XCTUnwrap(window.childWindows?.first), prefix: "InsertImage")
      field.insertText("이미지", replacementRange: field.selectedRange())
      try await wait { editor.controller.isShowingSlashMenu }
      let command = "# 제목\n\n**앞** /이미지뒤"
      XCTAssertEqual(model.session?.text, command)
      let revision = model.session?.revision
      let range = field.selectedRange()
      var cancelled = false
      model.chooseImage = {
        cancelled = true
        return nil
      }
      try await press("\r", code: 36)
      try await chooseFileFromImageSheet()
      try await wait { cancelled }
      XCTAssertEqual(model.session?.text, command)
      XCTAssertEqual(model.session?.revision, revision)
      XCTAssertEqual(field.selectedRange(), range)
      XCTAssertFalse(editor.controller.isShowingSlashMenu)

      let file = try makeImage()
      model.chooseImage = { file }
      field.setSelectedRange((field.string as NSString).range(of: "/이미지"))
      field.insertText("/사진", replacementRange: field.selectedRange())
      try await wait { editor.controller.isShowingSlashMenu }
      let before = model.session?.text
      // Synthetic keyDown events can leave all typing in the file picker's undo group.
      editor.undo.removeAllActions()
      try await press("\r", code: 36)
      try await chooseFileFromImageSheet()
      try await wait { editor.controller.displayText == "뒤" }
      XCTAssertEqual(model.session?.text, "# 제목\n\n**앞** \n\n![sample.png](sample.png)\n\n뒤")
      XCTAssertTrue(
        editor.document.blocks.contains {
          if case .image("sample.png") = $0.kind { true } else { false }
        })
      XCTAssertEqual(editor.controller.selection, NSRange(location: 0, length: 0))
      XCTAssertEqual(
        try Data(contentsOf: vault.root.appending(path: "sample.png")), try Data(contentsOf: file))
      editor.undo.undo()
      XCTAssertEqual(model.session?.text, before)
    }
  }

  func testSourceImageCommandPreservesLineEndingsAndUndo() async throws {
    try await withEditor("# 제목\r\n\r\n앞\r\n\r\n뒤") {
      let file = try makeImage()
      model.setMode(.source)
      try await wait { self.model.editor.text != nil && self.window.firstResponder is NSTextView }
      let field = try XCTUnwrap(window.firstResponder as? NSTextView)
      let undo = try XCTUnwrap(field.undoManager)
      model.chooseImage = { file }
      let index = (field.string as NSString).range(of: "뒤").location
      field.setSelectedRange(NSRange(location: index, length: 0))
      try await type("/image")
      XCTAssertTrue(model.editor.isShowingSlashMenu)
      let before = field.string
      undo.removeAllActions()
      try await press("\r", code: 36)
      try await chooseFileFromImageSheet()
      try await wait { field.string.contains("![sample.png]") }
      let inserted = "# 제목\r\n\r\n앞\r\n\r\n![sample.png](sample.png)\r\n\r\n뒤"
      XCTAssertEqual(model.session?.text, inserted)
      XCTAssertEqual(
        field.selectedRange().location, (field.string as NSString).range(of: "뒤").location)
      XCTAssertTrue(window.firstResponder === field)
      XCTAssertTrue(undo.canUndo)
      XCTAssertTrue(field.tryToPerform(Selector(("undo:")), with: nil))
      XCTAssertEqual(field.string, before)
      XCTAssertEqual(model.session?.text, before)
      XCTAssertTrue(field.tryToPerform(Selector(("redo:")), with: nil))
      XCTAssertEqual(field.string, inserted)
      XCTAssertEqual(model.session?.text, inserted)
      try FileManager.default.removeItem(at: file)
      await model.select("업무/회의.md")
      await model.select("현재.md")
      XCTAssertEqual(try vault.read("현재.md").text, inserted)
      XCTAssertEqual(model.session?.text, inserted)
      XCTAssertTrue(
        model.readingSnapshot?.document.blocks.contains {
          if case .image("sample.png") = $0 { true } else { false }
        } == true)
    }
  }

  func testImageCommandDoesNotImportIntoAnotherNoteWhileChoosing() async throws {
    try await withEditor("# 제목\n\n본문 ") {
      let file = try makeImage()
      model.chooseImage = { [weak model] in
        await model?.select("업무/회의.md")
        return file
      }
      model.setMode(.source)
      try await wait { self.model.editor.text != nil && self.window.firstResponder is NSTextView }
      model.editor.focusAtEnd()
      try await type("/img")
      try await press("\r", code: 36)
      try await chooseFileFromImageSheet()
      try await wait { self.model.current == "업무/회의.md" && !self.model.switching }
      XCTAssertEqual(model.session?.text, "# 주간 회의\n\n안건을 정리한다.")
      XCTAssertEqual(try vault.read("현재.md").text, "# 제목\n\n본문 /img")
      for path in ["sample.png", "업무/sample.png"] {
        XCTAssertFalse(
          FileManager.default.fileExists(atPath: vault.root.appending(path: path).path))
      }
    }
  }

  private func snap(_ menu: NSWindow, prefix: String = "Slash") async throws {
    guard let output = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    try await Task.sleep(for: .milliseconds(300))
    for (name, target) in [("Editor", window!), ("Menu", menu)] {
      let view = try XCTUnwrap(
        target.sheetParent == nil ? target.contentView : target.contentView?.superview)
      let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: bitmap)
      try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        .write(to: URL(fileURLWithPath: output).appending(path: "\(prefix)-\(name).png"))
    }
  }
}
