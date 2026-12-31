import Darwin
import XCTest

@testable import FolioCore

final class VaultSharedSettingsTests: XCTestCase {
  func testSeparateWritersAndExpectedBytes() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = try Vault(root: root)
    let first = UUID()
    let second = UUID()
    let initial = Data("first".utf8)
    let changed = Data("changed".utf8)
    XCTAssertTrue(try vault.readSharedSettings().isEmpty)
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: root.appendingPathComponent(".folio").path))
    try vault.writeSharedSettings(initial, device: first, replacing: nil)
    try vault.writeSharedSettings(Data("second".utf8), device: second, replacing: nil)
    XCTAssertThrowsError(try vault.writeSharedSettings(changed, device: first, replacing: nil))
    XCTAssertThrowsError(try vault.writeSharedSettings(changed, device: first, replacing: Data()))
    XCTAssertEqual(try vault.readSharedSettings()[first], initial)
    try vault.writeSharedSettings(changed, device: first, replacing: initial)
    XCTAssertEqual(try vault.readSharedSettings(), [first: changed, second: Data("second".utf8)])
  }

  func testRejectsSymlinksAndHardLinks() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let outside = root.appendingPathComponent("outside")
    try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: false)
    let directory = root.appendingPathComponent(".folio")
    try FileManager.default.createSymbolicLink(at: directory, withDestinationURL: outside)
    let vault = try Vault(root: root)
    let device = UUID()
    XCTAssertThrowsError(try vault.readSharedSettings())
    XCTAssertThrowsError(try vault.writeSharedSettings(Data(), device: device, replacing: nil))
    try FileManager.default.removeItem(at: directory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    let name = "settings-\(device.uuidString).json"
    let target = outside.appendingPathComponent("target")
    try Data("original".utf8).write(to: target)
    let settings = directory.appendingPathComponent(name)
    try FileManager.default.createSymbolicLink(at: settings, withDestinationURL: target)
    XCTAssertThrowsError(try vault.readSharedSettings())
    XCTAssertThrowsError(try vault.writeSharedSettings(Data(), device: device, replacing: nil))
    try FileManager.default.removeItem(at: settings)
    try FileManager.default.linkItem(at: target, to: settings)
    XCTAssertThrowsError(try vault.readSharedSettings())
    XCTAssertThrowsError(
      try vault.writeSharedSettings(Data(), device: device, replacing: Data("original".utf8)))
    XCTAssertEqual(try Data(contentsOf: target), Data("original".utf8))
  }

  func testRejectsOversizedInputAndIgnoresOtherFiles() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let vault = try Vault(root: root)
    XCTAssertThrowsError(
      try vault.writeSharedSettings(
        Data(count: 8 * 1024 * 1024 + 1), device: UUID(), replacing: nil))
    let device = UUID()
    try vault.writeSharedSettings(Data("ok".utf8), device: device, replacing: nil)
    let unrelated = root.appendingPathComponent(".folio/unrelated.json")
    try Data("untouched".utf8).write(to: unrelated)
    XCTAssertEqual(try vault.readSharedSettings(), [device: Data("ok".utf8)])
    XCTAssertEqual(try Data(contentsOf: unrelated), Data("untouched".utf8))
  }
}
