// Real Safari content-blocker adapter (note 09 §6.1, ADR-0003). Compiled ONLY with UNGOON_FAMILY_CONTROLS
// (project.screentime.yml, the device build that also embeds the SafariBlocker extension); the Simulator build uses
// `FakeSafariBlockerAdapter`.
//
// Mapping:
// - `state()`: `SFContentBlockerManager.getStateOfContentBlocker` → `isEnabled` → `.on` / `.off`; an error (or no
//   state) → `.fault(.stateCallFailed)`. Works in the background with the phone locked (spike test 9).
// - `writeRules`: `<App Group>/blocker/rules.json.tmp`, then `rename` over `rules.json` (atomic); the folder is
//   created when missing. A failed write leaves the previous file as the last good one.
// - `writeRules` also marks `rules.json` `isExcludedFromBackup` (rebuildable; holds the own sites).
// - `removeRules()`: deletes `rules.json` (review H3: a never-reloaded file with no last good one to put back).
// - `reload()`: `SFContentBlockerManager.reloadContentBlocker`. "ok" proves nothing (§9.1); callers use
//   `applyRules(_:lastAppliedDigest:retryDelay:)` (one retry after 2 s, last good file put back).
// - `openSettings()`: `SFSafariSettings.openExtensionsSettings(forIdentifiers:)` (iOS 26.2+, foreground only) behind
//   `SafariSettingsOpenLimiter` (15 s); `SFErrorDomain` 6 (maximum attempts exceeded) → `.settingsRateLimited`.
// The completion-handler forms are the ones the spike ran on the device (the async forms are documented too).
// Logs carry counts, durations and error codes only, never a domain or a rule (D7).
#if UNGOON_FAMILY_CONTROLS
  import Foundation
  import SafariServices
  import UngoonCore
  import os

  actor SafariContentBlockerAdapter: SafariBlockerAdapter {
    nonisolated static let extensionID = "ch.phish.ungoon.SafariBlocker"
    /// `SFErrorDomain` code 6 = `SFErrorMaximumAttemptsExceeded` (seen on the device, §9.1).
    nonisolated static let rateLimitedCode = 6

    private var limiter = SafariSettingsOpenLimiter()
    private let log = Logger(subsystem: "ch.phish.ungoon", category: "safari-blocker")

    init() {}

    // MARK: State, reload

    func state() async -> SafariBlockerState {
      let result = await Self.readState()
      if case .fault = result { log.error("state call failed") }
      return result
    }

    func reload() async throws(SafariBlockerError) {
      let start = ContinuousClock.now
      if let error = await Self.reloadBlocker() {
        log.error(
          "reload failed: \(error.domain, privacy: .public) \(error.code, privacy: .public)")
        throw .reloadFailed
      }
      log.info("reload ok in \(String(describing: ContinuousClock.now - start), privacy: .public)")
    }

    // MARK: App Group rule file

    func currentRules() async -> Data? {
      guard let folder = Self.folder() else { return nil }
      return try? Data(contentsOf: folder.appendingPathComponent(SafariBlockerFiles.rulesName))
    }

    func writeRules(_ rules: Data) async throws(SafariBlockerError) {
      guard let folder = Self.folder() else {
        log.error("App Group container unavailable")
        throw .appGroupUnavailable
      }
      let files = FileManager.default
      let temp = folder.appendingPathComponent(SafariBlockerFiles.rulesTempName)
      let target = folder.appendingPathComponent(SafariBlockerFiles.rulesName)
      do {
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        // Readable after the first unlock: Safari may ask the extension while the phone is locked.
        try rules.write(to: temp, options: [.completeFileProtectionUntilFirstUserAuthentication])
      } catch {
        try? files.removeItem(at: temp)
        log.error("rule file write failed")
        throw .writeFailed
      }
      // rename(2) replaces the old file atomically: Safari never reads a half-written file.
      guard rename(temp.path, target.path) == 0 else {
        try? files.removeItem(at: temp)
        log.error("rule file rename failed: errno \(errno, privacy: .public)")
        throw .writeFailed
      }
      // Rebuildable, and it holds the own sites: never in an iCloud / computer backup.
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      var excluded = target
      do {
        try excluded.setResourceValues(values)
      } catch {
        log.error("rule file backup exclusion failed")
      }
      log.info("rule file written: \(rules.count, privacy: .public) bytes")
    }

    /// Review H3: deletes a rule file Safari never reloaded when there is no last good one to put back.
    func removeRules() async {
      guard let folder = Self.folder() else { return }
      let target = folder.appendingPathComponent(SafariBlockerFiles.rulesName)
      do {
        try FileManager.default.removeItem(at: target)
        log.notice("rule file removed after a failed reload")
      } catch {
        // Missing is fine.
      }
    }

    // MARK: Settings

    func openSettings() async throws(SafariBlockerError) {
      let now = Date()
      let wait = limiter.waitTime(now: now)
      guard wait == 0 else { throw .settingsRateLimited(retryAfter: wait) }
      limiter.recordAttempt(at: now)
      guard let error = await Self.openExtensionSettings() else { return }
      log.error(
        "open settings failed: \(error.domain, privacy: .public) \(error.code, privacy: .public)")
      if error.domain == "SFErrorDomain" && error.code == Self.rateLimitedCode {
        throw .settingsRateLimited(retryAfter: SafariSettingsOpenLimiter.minimumInterval)
      }
      throw .settingsUnavailable
    }

    // MARK: System calls (nonisolated; completion handlers may run on any queue, so they are @Sendable and only
    // resume a continuation)

    private nonisolated static func folder() -> URL? {
      FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: SafariBlockerFiles.appGroupID)?
        .appendingPathComponent(SafariBlockerFiles.folderName, isDirectory: true)
    }

    private nonisolated static func readState() async -> SafariBlockerState {
      await withCheckedContinuation {
        (continuation: CheckedContinuation<SafariBlockerState, Never>) in
        SFContentBlockerManager.getStateOfContentBlocker(withIdentifier: extensionID) {
          @Sendable state, _ in
          guard let state else {
            continuation.resume(returning: .fault(.stateCallFailed))
            return
          }
          continuation.resume(returning: state.isEnabled ? .on : .off)
        }
      }
    }

    /// nil = success.
    private nonisolated static func reloadBlocker() async -> NSError? {
      await withCheckedContinuation { (continuation: CheckedContinuation<NSError?, Never>) in
        SFContentBlockerManager.reloadContentBlocker(withIdentifier: extensionID) {
          @Sendable error in
          continuation.resume(returning: error.map { $0 as NSError })
        }
      }
    }

    /// nil = Settings opened. Called on the main actor: the API is foreground-only.
    private nonisolated static func openExtensionSettings() async -> NSError? {
      await withCheckedContinuation { (continuation: CheckedContinuation<NSError?, Never>) in
        Task { @MainActor in
          SFSafariSettings.openExtensionsSettings(forIdentifiers: [extensionID]) {
            @Sendable error in
            continuation.resume(returning: error.map { $0 as NSError })
          }
        }
      }
    }
  }
#endif
