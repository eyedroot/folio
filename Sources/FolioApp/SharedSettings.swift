import FolioCore
import Foundation

/// Only these fields can cross the vault boundary. In particular, HTML permissions stay local.
struct SharedSettings: Codable, Equatable, Sendable {
  var appearances: [String: FolderAppearance] = [:]
  var folderOrder: [String: [String]] = [:]
  var folderOptions: [String: LibraryOptions] = [:]
  var pins: Set<String> = []
  var displayName: String?
  var style: VaultStyle?

  init() {}

  init(_ settings: VaultSettings) {
    appearances = settings.appearances
    folderOrder = settings.folderOrder
    folderOptions = settings.folderOptions.filter { $0.value != LibraryOptions() }
    pins = settings.pins
    displayName = settings.displayName
    if let saved = settings.style, saved != VaultStyle() { style = saved }
  }

  func apply(to settings: inout VaultSettings) {
    settings.appearances = appearances
    settings.folderOrder = folderOrder
    settings.folderOptions = folderOptions
    settings.pins = pins
    settings.displayName = displayName
    settings.style = style ?? VaultStyle()
  }
}

struct SettingsReplica: Codable, Equatable, Sendable {
  private struct Change<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    let time: Double
    let device: UUID
    // A reset has a timestamp too, so an offline Mac cannot bring the previous value back.
    let value: Value?
  }

  private struct StyleChanges: Codable, Equatable, Sendable {
    var names: [String: Change<String>] = [:]
    var sizes: [String: Change<Int>] = [:]
  }

  private var style: StyleChanges?
  private var version = 1
  private var appearances: [String: Change<FolderAppearance>] = [:]
  private var folderOrder: [String: Change<[String]>] = [:]
  private var folderOptions: [String: Change<LibraryOptions>] = [:]
  private var pins: [String: Change<Bool>] = [:]
  private var names: [String: Change<String>] = [:]

  var snapshot: SharedSettings {
    var result = SharedSettings()
    result.appearances = appearances.compactMapValues(\.value)
    result.folderOrder = folderOrder.compactMapValues(\.value)
    result.folderOptions = folderOptions.compactMapValues(\.value)
    result.pins = Set(pins.compactMap { $0.value.value == true ? $0.key : nil })
    result.displayName = names[""]?.value
    if let style {
      var current = VaultStyle()
      current.names = style.names.compactMapValues(\.value)
      current.sizes = style.sizes.compactMapValues(\.value)
      if current != VaultStyle() { result.style = current }
    }
    return result
  }

  mutating func record(_ next: SharedSettings, device: UUID, time: Double) {
    func update<T>(_ entries: inout [String: Change<T>], _ values: [String: T]) {
      for key in Set(entries.keys).union(values.keys) where entries[key]?.value != values[key] {
        let previous = entries[key]?.time ?? -1
        entries[key.precomposedStringWithCanonicalMapping] = Change(
          time: max(time, previous.nextUp), device: device, value: values[key])
      }
    }
    if style != nil || next.style != nil {
      var changes = style ?? StyleChanges()
      update(&changes.names, next.style?.names ?? [:])
      update(&changes.sizes, next.style?.sizes ?? [:])
      style = changes
    }
    update(&appearances, next.appearances)
    update(&folderOrder, next.folderOrder)
    update(&folderOptions, next.folderOptions)
    update(&pins, Dictionary(uniqueKeysWithValues: next.pins.map { ($0, true) }))
    update(&names, ["": next.displayName].compactMapValues { $0 })
  }

  private mutating func merge(_ other: Self, writer: UUID) throws {
    guard other.version == 1 else { throw VaultError.unsupportedEncoding }
    func combine<T>(_ entries: inout [String: Change<T>], _ incoming: [String: Change<T>]) throws {
      for (key, change) in incoming {
        guard change.device == writer, change.time >= 0,
          change.time < 253_402_300_800, !key.hasPrefix("/"),
          !key.split(separator: "/").contains("..")
        else { throw VaultError.invalidPath }
        if let current = entries[key],
          (current.time, current.device.uuidString) >= (change.time, writer.uuidString)
        {
          continue
        }
        entries[key] = change
      }
    }
    if let incoming = other.style {
      let uses = Set(FontChoice.Use.allCases.map(\.rawValue))
      guard incoming.names.keys.allSatisfy({ $0 == "accent" || uses.contains($0) }),
        incoming.sizes.keys.allSatisfy(uses.contains),
        incoming.names.values.allSatisfy({ ($0.value?.utf8.count ?? 0) <= 512 })
      else { throw VaultError.invalidPath }
      var changes = style ?? StyleChanges()
      try combine(&changes.names, incoming.names)
      try combine(&changes.sizes, incoming.sizes)
      style = changes
    }
    try combine(&appearances, other.appearances)
    try combine(&folderOrder, other.folderOrder)
    try combine(&folderOptions, other.folderOptions)
    try combine(&pins, other.pins)
    try combine(&names, other.names)
  }

  private func authored(by device: UUID) -> Self {
    var result = Self()
    if let style {
      let changes = StyleChanges(
        names: style.names.filter { $0.value.device == device },
        sizes: style.sizes.filter { $0.value.device == device })
      if changes != StyleChanges() { result.style = changes }
    }
    result.appearances = appearances.filter { $0.value.device == device }
    result.folderOrder = folderOrder.filter { $0.value.device == device }
    result.folderOptions = folderOptions.filter { $0.value.device == device }
    result.pins = pins.filter { $0.value.device == device }
    result.names = names.filter { $0.value.device == device }
    return result
  }

  @concurrent func exchange(in vault: Vault, device: UUID) async throws -> Self {
    let files = try vault.readSharedSettings()
    var merged = self
    var original = Self()
    for (writer, bytes) in files {
      let remote = try JSONDecoder().decode(Self.self, from: bytes)
      try merged.merge(remote, writer: writer)
      if writer == device { original = remote }
    }
    var outgoing = original
    try outgoing.merge(authored(by: device), writer: device)
    try Task.checkCancellation()
    if outgoing != original {
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
      try vault.writeSharedSettings(
        encoder.encode(outgoing), device: device, replacing: files[device])
    }
    return merged
  }
}

struct LocalSettingsSync: Codable {
  var device = UUID()
  var enabled = true
  var replica = SettingsReplica()
  var backup: SharedSettings?
  var snapshot = SharedSettings()

  static func load(_ defaults: UserDefaults, key: String, settings: VaultSettings) -> Self {
    if let data = defaults.data(forKey: key + ".sync"),
      let saved = try? JSONDecoder().decode(Self.self, from: data)
    {
      return saved
    }
    var state = Self()
    let legacy = SharedSettings(settings)
    if legacy != SharedSettings() {
      state.backup = legacy
      // Legacy preferences have no edit date. An explicit edit on either Mac takes priority.
      state.record(legacy, time: 0)
    }
    if let data = try? JSONEncoder().encode(state) {
      defaults.set(data, forKey: key + ".sync")
    }
    return state
  }

  mutating func record(_ next: SharedSettings, time: Double = Date().timeIntervalSince1970) {
    replica.record(next, device: device, time: time)
    snapshot = next
  }
}

// NSFilePresenter can miss atomic replacements inside a hidden subdirectory.
@MainActor final class SettingsWatcher {
  private let root: URL
  private let changed: @MainActor () -> Void
  private var source: DispatchSourceFileSystemObject?

  init(root: URL, changed: @escaping @MainActor () -> Void) {
    self.root = root
    self.changed = changed
    observe()
  }

  isolated deinit { source?.cancel() }

  private func observe() {
    let directory = root.appending(path: ".folio")
    let flags = O_EVTONLY | O_CLOEXEC | O_DIRECTORY | O_NOFOLLOW
    let settings = open(directory.path, flags)
    let descriptor = settings >= 0 ? settings : open(root.path, flags)
    guard descriptor >= 0 else { return }
    let next = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: descriptor, eventMask: [.write, .delete, .rename, .revoke], queue: .main)
    next.setCancelHandler { close(descriptor) }
    next.setEventHandler { [weak self] in
      guard let self else { return }
      if settings < 0
        || self.source?.data.intersection([.delete, .rename, .revoke]).isEmpty == false
      {
        self.observe()
      }
      self.changed()
    }
    source?.cancel()
    source = next
    next.resume()
  }
}
