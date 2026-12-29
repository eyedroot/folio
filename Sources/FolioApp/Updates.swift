import AppKit
import Observation
import Sparkle

/// Finds and installs new versions with Sparkle, and remembers one the user put off.
@MainActor @Observable final class Updates: NSObject {
  private struct Pending: Codable {
    let build: String
    let version: String
  }
  private struct PutOff: Codable {
    let build: String
    let date: Date
  }
  private static let key = "pendingUpdate"
  private static let putOffKey = "putOffUpdate"
  /// Sparkle raises any shorter `SUScheduledCheckInterval` to an hour, so Folio starts these checks.
  nonisolated static let checkInterval: TimeInterval = 30 * 60
  /// How long the update window stays away after the user put a version off.
  nonisolated static let reminderInterval: TimeInterval = 24 * 60 * 60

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
  @ObservationIgnored private var nextCheck: Timer?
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

  func putOff(build: String, now: Date = Date()) {
    defaults.set(try? JSONEncoder().encode(PutOff(build: build, date: now)), forKey: Self.putOffKey)
  }

  /// Without this, a version the user put off would open its window again at every check.
  func isPutOff(build: String, now: Date = Date()) -> Bool {
    guard let data = defaults.data(forKey: Self.putOffKey),
      let last = try? JSONDecoder().decode(PutOff.self, from: data), last.build == build
    else { return false }
    return (0..<Self.reminderInterval).contains(now.timeIntervalSince(last.date))
  }

  /// Nil leaves the check to Sparkle, which waits longer than its own interval while a downloaded
  /// version is ready to install.
  nonisolated static func delay(
    sparkleDelay: TimeInterval, sparkleInterval: TimeInterval, lastCheck: Date?, now: Date = Date()
  ) -> TimeInterval? {
    guard sparkleDelay <= sparkleInterval else { return nil }
    let elapsed = lastCheck.map { max(0, now.timeIntervalSince($0)) } ?? checkInterval
    return min(sparkleDelay, max(1, checkInterval - elapsed))
  }

  private func schedule(after delay: TimeInterval?) {
    nextCheck?.invalidate()
    nextCheck = delay.map {
      let timer = Timer.scheduledTimer(withTimeInterval: $0, repeats: false) { [weak self] _ in
        MainActor.assumeIsolated { self?.checkInBackground() }
      }
      timer.tolerance = min(60, $0 / 10)
      return timer
    }
  }

  private func checkInBackground() {
    // The end of a running session schedules the next check.
    guard let updater = controller?.updater, updater.automaticallyChecksForUpdates,
      !updater.sessionInProgress
    else { return }
    updater.checkForUpdatesInBackground()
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
    if choice == .dismiss { putOff(build: updateItem.versionString) }
  }

  func updater(
    _ updater: SPUUpdater, shouldProceedWithUpdate updateItem: SUAppcastItem,
    updateCheck: SPUUpdateCheck
  ) throws {
    guard updateCheck == .updatesInBackground, isPutOff(build: updateItem.versionString) else {
      return
    }
    throw CocoaError(.userCancelled)
  }

  func updater(_ updater: SPUUpdater, willScheduleUpdateCheckAfterDelay delay: TimeInterval) {
    schedule(
      after: Self.delay(
        sparkleDelay: delay, sparkleInterval: updater.updateCheckInterval,
        lastCheck: updater.lastUpdateCheckDate))
  }

  func updaterWillNotScheduleUpdateCheck(_ updater: SPUUpdater) { schedule(after: nil) }

  func updater(
    _ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?
  ) {
    // The update window has its own checkbox for this.
    downloadsAutomatically = updater.automaticallyDownloadsUpdates
    checksAutomatically = updater.automaticallyChecksForUpdates
  }
}
