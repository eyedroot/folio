import AppKit
import Observation
import Sparkle

/// Finds and installs new versions with Sparkle, and remembers one the user put off.
@MainActor @Observable final class Updates: NSObject {
  private struct Pending: Codable {
    let build: String
    let version: String
  }
  private static let key = "pendingUpdate"

  /// The new version, until it is installed or skipped.
  private(set) var version: String?
  var checksAutomatically = false {
    didSet { controller?.updater.automaticallyChecksForUpdates = checksAutomatically }
  }
  var downloadsAutomatically = false {
    didSet { controller?.updater.automaticallyDownloadsUpdates = downloadsAutomatically }
  }
  private(set) var isActive = false
  @ObservationIgnored private var controller: SPUStandardUpdaterController?
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let build: String

  init(defaults: UserDefaults, build: String = Updates.bundleBuild) {
    self.defaults = defaults
    self.build = build
    super.init()
    if let data = defaults.data(forKey: Self.key),
      let pending = try? JSONDecoder().decode(Pending.self, from: data),
      Self.isNewer(pending.build, than: build)
    {
      version = pending.version
    }
  }

  nonisolated static var bundleBuild: String {
    Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
  }

  private static func isNewer(_ build: String, than current: String) -> Bool {
    SUStandardVersionComparator.default.compareVersion(current, toVersion: build)
      == .orderedAscending
  }

  /// Does nothing in a build without the public key, which could not verify an update.
  func start() {
    guard controller == nil,
      Bundle.main.infoDictionary?["SUPublicEDKey"] as? String != nil,
      Bundle.main.infoDictionary?["SUFeedURL"] as? String != nil
    else { return }
    let controller = SPUStandardUpdaterController(
      startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    checksAutomatically = controller.updater.automaticallyChecksForUpdates
    downloadsAutomatically = controller.updater.automaticallyDownloadsUpdates
    self.controller = controller
    isActive = true
  }

  /// Opens the update window, also for a version the user put off before.
  func check() { controller?.checkForUpdates(nil) }

  func found(build: String, version: String) {
    guard Self.isNewer(build, than: self.build) else { return clear() }
    self.version = version
    defaults.set(
      try? JSONEncoder().encode(Pending(build: build, version: version)), forKey: Self.key)
  }

  func clear() {
    version = nil
    defaults.removeObject(forKey: Self.key)
  }
}

extension Updates: @MainActor SPUUpdaterDelegate {
  func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
    found(build: item.versionString, version: item.displayVersionString)
  }

  func updaterDidNotFindUpdate(_ updater: SPUUpdater) { clear() }

  func updater(
    _ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice,
    forUpdate updateItem: SUAppcastItem, state: SPUUserUpdateState
  ) {
    if choice == .skip { clear() }
  }

  func updater(
    _ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?
  ) {
    // The update window has its own checkbox for this.
    downloadsAutomatically = updater.automaticallyDownloadsUpdates
    checksAutomatically = updater.automaticallyChecksForUpdates
  }
}
