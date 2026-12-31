import FolioCore
import SwiftUI
import XCTest

@testable import FolioApp

@MainActor final class SharedSettingsTests: XCTestCase {
  private func waitFor(_ condition: () -> Bool, line: UInt = #line) async throws {
    for _ in 0..<160 where !condition() { try await Task.sleep(for: .milliseconds(25)) }
    XCTAssertTrue(condition(), line: line)
  }

  private func scenario(
    seedWork: (UserDefaults) -> Void = { _ in },
    _ body: (Vault, Workspace, Workspace) async throws -> Void
  ) async throws {
    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let root = base.appending(path: "Vault")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let vault = try Vault(root: root)
    try vault.createFolder("가")
    try vault.createFolder("나")
    _ = try vault.create("가/Test.md", text: "# Original")
    let domains = ["Work", "Home"].map { "FolioSync." + $0 + UUID().uuidString }
    let models = try domains.enumerated().map { index, domain in
      let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
      if index == 0 { seedWork(defaults) }
      let prefs = Preferences(defaults: defaults)
      return Workspace(preferences: prefs, support: base.appending(path: domain), isolated: true)
    }
    defer {
      for (domain, model) in zip(domains, models) {
        model.tearDown()
        model.preferences.defaults.removePersistentDomain(forName: domain)
      }
      try? FileManager.default.removeItem(at: base)
    }
    try await body(vault, models[0], models[1])
  }

  func testMigrationAndLiveUpdatesExcludeLocalAndPermissionState() async throws {
    try await scenario { vault, work, home in
      await home.connect(vault.root)
      let receiving = try XCTUnwrap(home.activeVault)
      try await waitFor { !home.indexing }
      XCTAssertTrue(try vault.readSharedSettings().isEmpty)
      var legacy = VaultSettings()
      legacy.appearances["가"] = FolderAppearance(symbol: "heart", colorID: "blue")
      legacy.folderOrder[""] = ["나", "가"]
      legacy.pins = ["가/Test.md"]
      legacy.displayName = "Work"
      legacy.folderOptions["all"] = LibraryOptions(layout: .gallery, sort: .title, ascending: true)
      legacy.expandedFolders = ["나"]
      legacy.pageAccess["private.html"] = PageAccess(scripts: true, network: true)
      legacy.recent = ["secret.md"]
      work.preferences.defaults.set(try JSONEncoder().encode(legacy), forKey: receiving.settingsKey)
      await work.connect(vault.root)
      let sending = try XCTUnwrap(work.activeVault)
      XCTAssertTrue(sending.canRestoreSettings)
      try await waitFor { receiving.name == "Work" }
      XCTAssertEqual(SharedSettings(receiving.settings), SharedSettings(legacy))
      XCTAssertEqual(home.folderTreeRows.map(\.path), ["나", "가"])
      XCTAssertTrue(receiving.settings.pageAccess.isEmpty)
      XCTAssertFalse(receiving.settings.expandedFolders.contains("나"))
      let bytes = try XCTUnwrap(vault.readSharedSettings().values.first)
      let text = String(decoding: bytes, as: UTF8.self)
      for key in ["private.html", "secret.md", "expandedFolders", "pageAccess", "lastNote"] {
        XCTAssertFalse(text.contains(key))
      }
      work.setAppearance(FolderAppearance(), for: "가", in: sending)
      home.togglePin("가/Test.md")
      try await waitFor { receiving.settings.appearances.isEmpty && sending.settings.pins.isEmpty }
      XCTAssertEqual(try vault.read("가/Test.md").text, "# Original")
      XCTAssertEqual(try vault.scan(collectAttachments: true).folders.sorted(), ["가", "나"])
    }
  }

  func testOfflineChangesAndResetsConvergeWithoutLosingOtherFolders() async throws {
    try await scenario { vault, _, _ in
      let a = UUID()
      let b = UUID()
      var first = SettingsReplica()
      var second = SettingsReplica()
      var settings = SharedSettings()
      settings.folderOrder[""] = ["가", "나"]
      settings.appearances["가"] = FolderAppearance(symbol: "star")
      first.record(settings, device: a, time: 10)
      _ = try await first.exchange(in: vault, device: a)
      settings.folderOrder[""] = ["나", "가"]
      settings.appearances = ["나": FolderAppearance(symbol: "heart")]
      second.record(settings, device: b, time: 20)
      second = try await second.exchange(in: vault, device: b)
      first = try await first.exchange(in: vault, device: a)
      XCTAssertEqual(first, second)
      XCTAssertEqual(first.snapshot.folderOrder[""], ["나", "가"])
      XCTAssertEqual(first.snapshot.appearances.count, 2)
      settings = first.snapshot
      settings.appearances["가"] = nil
      first.record(settings, device: a, time: 30)
      _ = try await first.exchange(in: vault, device: a)
      second = try await second.exchange(in: vault, device: b)
      XCTAssertEqual(second.snapshot, settings)
    }
  }

  func testDisabledVaultAndRecoveryAfterUnreadableSettings() async throws {
    try await scenario { vault, work, home in
      await work.connect(vault.root)
      let item = try XCTUnwrap(work.activeVault)
      item.setSyncEnabled(false)
      await work.renameItem(in: item, path: "", name: "Local")
      await work.disconnect()
      await work.connect(vault.root)
      let reopened = try XCTUnwrap(work.activeVault)
      XCTAssertFalse(reopened.syncEnabled)
      XCTAssertTrue(try vault.readSharedSettings().isEmpty)
      await home.connect(vault.root)
      let other = try XCTUnwrap(home.activeVault)
      await home.renameItem(in: other, path: "", name: "Shared")
      try await waitFor { (try? vault.readSharedSettings().count) == 1 }
      XCTAssertEqual(reopened.name, "Local")
      reopened.setSyncEnabled(true)
      try await waitFor { reopened.name == "Shared" }
      reopened.restoreSettings()
      try await waitFor { other.name == "Local" }
      let broken = UUID()
      try vault.writeSharedSettings(Data("invalid".utf8), device: broken, replacing: nil)
      try await waitFor { reopened.syncFailed }
      XCTAssertEqual(reopened.name, "Local")
      try vault.writeSharedSettings(
        try JSONEncoder().encode(SettingsReplica()), device: broken,
        replacing: Data("invalid".utf8))
      reopened.retrySettingsSync()
      try await waitFor { !reopened.syncFailed }
    }
  }

  func testRenameAndClosingImmediatelyAfterChangingAnIcon() async throws {
    try await scenario { vault, work, home in
      await work.connect(vault.root)
      try await waitFor { !work.indexing && work.snapshot.folders.contains("가") }
      let item = try XCTUnwrap(work.activeVault)
      let icon = FolderAppearance(symbol: "book", colorID: "파랑")
      work.setAppearance(icon, for: "가", in: item)
      work.togglePin("가/Test.md")
      await work.selectScope(.folder("가"))
      work.setLibraryOptions(LibraryOptions(sort: .title))
      await work.renameItem(in: item, path: "가", name: "자료")
      XCTAssertNil(work.notice)
      work.setAppearance(icon, for: "나", in: item)
      await work.disconnect()
      await home.connect(vault.root)
      try await waitFor { home.state.appearances["나"] == icon }
      XCTAssertEqual(home.state.appearances, ["자료": icon, "나": icon])
      XCTAssertEqual(home.state.pins, ["자료/Test.md"])
      XCTAssertEqual(home.state.options(for: .folder("자료")).sort, .title)
      XCTAssertEqual(home.state.options(for: .folder("가")), LibraryOptions())
      XCTAssertEqual(try vault.read("자료/Test.md").text, "# Original")
    }
  }

  func testDifferentVaultPathsAndDelayedWriterFiles() async throws {
    try await scenario { vault, work, home in
      let copyRoot = vault.root.deletingLastPathComponent().appending(path: "Home")
      try FileManager.default.createDirectory(at: copyRoot, withIntermediateDirectories: false)
      let copy = try Vault(root: copyRoot)
      await work.connect(vault.root)
      await home.connect(copyRoot)
      let office = try XCTUnwrap(work.activeVault)
      let house = try XCTUnwrap(home.activeVault)
      XCTAssertNotEqual(office.settingsKey, house.settingsKey)
      let book = FolderAppearance(symbol: "book")
      let star = FolderAppearance(symbol: "star")
      work.setAppearance(book, for: "가", in: office)
      home.setAppearance(star, for: "나", in: house)
      try await waitFor {
        (try? vault.readSharedSettings().count) == 1 && (try? copy.readSharedSettings().count) == 1
      }
      let first = try XCTUnwrap(vault.readSharedSettings().first)
      let second = try XCTUnwrap(copy.readSharedSettings().first)
      try copy.writeSharedSettings(first.value, device: first.key, replacing: nil)
      try vault.writeSharedSettings(second.value, device: second.key, replacing: nil)
      try await waitFor {
        office.settings.appearances.count == 2 && house.settings.appearances.count == 2
      }
      XCTAssertEqual(house.settings.appearances, ["가": book, "나": star])
      XCTAssertEqual(try copy.scan(collectAttachments: true).folders, [])
      try copy.createFolder("가")
      home.refreshOnActivation()
      try await waitFor { house.folders.contains("가") }
      XCTAssertEqual(house.settings.appearances["가"], book)
      XCTAssertEqual(try copy.readSharedSettings()[second.key], second.value)
    }
  }

  func testAppearanceAndFontsMigrateAndSyncLiveChangesAndResets() async throws {
    func seedWork(_ defaults: UserDefaults) {
      defaults.set("보라", forKey: "accent")
      defaults.set("Avenir Next", forKey: "interfaceFontFamily")
      defaults.set(16, forKey: "interfaceFontSize")
      defaults.set("Georgia", forKey: "contentFontFamily")
      defaults.set(21, forKey: "contentFontSize")
      defaults.set("Menlo", forKey: "codeFontFamily")
      defaults.set(18, forKey: "codeFontSize")
    }
    try await scenario(seedWork: seedWork) { vault, work, home in
      await home.connect(vault.root)
      XCTAssertTrue(try vault.readSharedSettings().isEmpty)
      await work.connect(vault.root)
      try await waitFor {
        home.preferences.accentID == "보라"
          && home.preferences.interfaceText.family == "Avenir Next"
          && home.preferences.interfaceText.size == 16
          && home.preferences.contentText.family == "Georgia"
          && home.preferences.contentText.size == 21
          && home.preferences.codeText.family == "Menlo"
          && home.preferences.codeText.size == 18
      }
      XCTAssertEqual(home.preferences.typography.family, "Georgia")
      XCTAssertEqual(home.preferences.typography.codeFamily, "Menlo")

      home.preferences.accentID = "파랑"
      home.preferences.interfaceText.size = 12
      home.preferences.contentText.size = 18
      home.preferences.codeText.size = 15
      try await waitFor {
        work.preferences.accentID == "파랑"
          && work.preferences.interfaceText.size == 12
          && work.preferences.contentText.size == 18
          && work.preferences.codeText.size == 15
      }
      home.preferences.resetFonts()
      try await waitFor {
        work.preferences.usesStandardFonts && home.preferences.usesStandardFonts
      }
      XCTAssertEqual(work.preferences.accentID, "파랑")
      XCTAssertNil(work.preferences.interfaceText.family)
      XCTAssertNil(work.preferences.contentText.family)
      XCTAssertNil(work.preferences.codeText.family)
    }
  }

  func testOfflineFontFamilyAndSizeEditsMergeIndependently() async throws {
    try await scenario { vault, _, _ in
      let work = UUID()
      let home = UUID()
      var first = SettingsReplica()
      var second = SettingsReplica()
      var local = SharedSettings()
      var style = VaultStyle()
      style[.content].family = "Georgia"
      local.style = style
      first.record(local, device: work, time: 10)
      var other = SharedSettings()
      var otherStyle = VaultStyle()
      otherStyle[.content].size = 21
      otherStyle.accent = "보라"
      other.style = otherStyle
      second.record(other, device: home, time: 11)
      _ = try await first.exchange(in: vault, device: work)
      second = try await second.exchange(in: vault, device: home)
      first = try await first.exchange(in: vault, device: work)
      XCTAssertEqual(first, second)
      let merged = try XCTUnwrap(first.snapshot.style)
      XCTAssertEqual(merged[.content].family, "Georgia")
      XCTAssertEqual(merged[.content].size, 21)
      XCTAssertEqual(merged.accent, "보라")
    }
  }

  func testFontUnavailableOnOtherMacKeepsItsFamilyName() async throws {
    try await scenario { vault, work, home in
      await work.connect(vault.root)
      await home.connect(vault.root)
      let unavailable = "Folio Test Font That Is Not Installed"
      work.preferences.contentText.family = unavailable
      work.preferences.contentText.size = 19
      try await waitFor {
        home.preferences.contentText.family == unavailable
          && home.preferences.contentText.size == 19
      }
      XCTAssertEqual(home.preferences.typography.family, unavailable)
      await home.disconnect()
      await home.connect(vault.root)
      try await waitFor { home.preferences.contentText.family == unavailable }
      XCTAssertEqual(home.preferences.contentText.size, 19)
    }
  }

  func testVaultStylesRemainIndependentAndDisabledSyncKeepsLocalEdits() async throws {
    try await scenario { vault, work, home in
      let secondRoot = vault.root.deletingLastPathComponent().appending(path: "Second")
      try FileManager.default.createDirectory(at: secondRoot, withIntermediateDirectories: true)
      work.preferences.accentID = "주황"
      work.preferences.contentText.family = "Georgia"
      work.preferences.contentText.size = 20
      let noVaultAccent = work.preferences.accentID
      let noVaultFont = work.preferences.contentText

      await work.connect(vault.root)
      try await waitFor { !work.indexing }
      let first = try XCTUnwrap(work.activeVault)
      work.preferences.accentID = "파랑"
      work.preferences.contentText.family = "Menlo"
      work.preferences.contentText.size = 19
      await home.connect(vault.root)
      try await waitFor {
        home.preferences.accentID == "파랑" && home.preferences.contentText.family == "Menlo"
      }

      await work.connect(secondRoot)
      try await waitFor { !work.indexing && work.activeVault !== first }
      let second = try XCTUnwrap(work.activeVault)
      work.preferences.accentID = "보라"
      work.preferences.contentText.family = "Avenir Next"
      work.preferences.contentText.size = 22
      await work.selectVault(first)
      try await waitFor { !work.indexing && work.activeVault === first }
      XCTAssertEqual(work.preferences.accentID, "파랑")
      XCTAssertEqual(work.preferences.contentText.family, "Menlo")
      XCTAssertEqual(work.preferences.contentText.size, 19)
      await work.selectVault(second)
      try await waitFor { !work.indexing && work.activeVault === second }
      XCTAssertEqual(work.preferences.accentID, "보라")
      XCTAssertEqual(work.preferences.contentText.family, "Avenir Next")
      XCTAssertEqual(work.preferences.contentText.size, 22)

      await work.selectVault(first)
      try await waitFor { !work.indexing && work.activeVault === first }
      first.setSyncEnabled(false)
      work.preferences.accentID = "빨강"
      work.preferences.contentText.size = 24
      try await Task.sleep(for: .milliseconds(350))
      XCTAssertEqual(home.preferences.accentID, "파랑")
      XCTAssertEqual(home.preferences.contentText.size, 19)
      await work.disconnect()
      await work.disconnect()
      XCTAssertEqual(work.preferences.accentID, noVaultAccent)
      XCTAssertEqual(work.preferences.contentText, noVaultFont)
    }
  }

  func testSyncCommandsRender() async throws {
    guard let folder = ProcessInfo.processInfo.environment["FOLIO_SNAPSHOTS"] else { return }
    try await scenario { vault, model, _ in
      var legacy = VaultSettings()
      legacy.displayName = "Work"
      model.preferences.defaults.set(
        try JSONEncoder().encode(legacy), forKey: "vault." + vault.identifier)
      try vault.writeSharedSettings(Data("invalid".utf8), device: UUID(), replacing: nil)
      await model.connect(vault.root)
      let item = try XCTUnwrap(model.activeVault)
      try await waitFor { item.syncFailed }
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 340, height: 150),
        styleMask: [.titled], backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.contentView = NSHostingView(
        rootView: VStack(alignment: .leading) {
          VaultSettingsSyncActions(model: model, item: item)
        }.padding().background(Color(nsColor: .windowBackgroundColor)))
      defer {
        window.orderOut(nil)
        window.contentView = nil
      }
      window.orderBackOnBuiltInDisplay()
      for (name, appearance) in [("Light", NSAppearance.Name.aqua), ("Dark", .darkAqua)] {
        window.appearance = NSAppearance(named: appearance)
        try await Task.sleep(for: .milliseconds(200))
        let view = try XCTUnwrap(window.contentView)
        view.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
          to: URL(fileURLWithPath: folder).appending(path: "Sync-\(name).png"))
      }
    }
  }
}
