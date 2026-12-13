// Real Safari content blocker adapter (plan 09 §6.1, ADR-0003). Compiled ONLY with UNGOON_FAMILY_CONTROLS
// (project.screentime.yml, the device spec, where the SafariBlocker extension target exists). The Simulator build
// uses UngoonCore's FakeSafariBlockerAdapter and never imports SafariServices here.
//
// One system call per method; spacing, the retry and the Settings throttle are decided by UngoonCore
// (`SafariBlockerReloadGate`, `SafariBlockerSettingsThrottle`) and driven by `SafariBlockerCoordinator`.
//
// API names checked against the iOS 27.2 SDK headers (Xcode 27.2, SafariServices.framework):
// - `SFContentBlockerManager.getStateOfContentBlocker(withIdentifier:completionHandler:)`, read through
//   `SFContentBlockerState.isEnabled`;
// - `SFContentBlockerManager.reloadContentBlocker(withIdentifier:completionHandler:)`;
// - `SFSafariSettings.openExtensionsSettings(forIdentifiers:completionHandler:)` (iOS 26.2+; the app's minimum
//   is 26.5);
// - `SFErrorDomain`, `SFErrorCode.maximumAttemptsExceeded` = 6.
// UNVERIFIED on a device: which error Safari reports when it refuses to compile a rule file (mapped below from
// `WKErrorDomain` 6, `WKErrorContentRuleListStoreCompileFailed`, as the error itself or its underlying error); every
// other reload error is `.reloadFailed`. Both are shown as "Not working", so a wrong guess changes no behaviour.
//
// Privacy (D7): the rule file holds sites and stays in the App Group on this phone. Nothing here logs: an error
// description or a path could carry a site.
#if UNGOON_FAMILY_CONTROLS
  import Foundation
  import SafariServices
  import UngoonCore

  actor SafariContentBlockerAdapter: SafariBlockerAdapter {
    static let appGroupID = "group.ch.phish.ungoon"
    /// Kept next to the rule file while a reload runs, so a failed reload can put the last good rules back.
    private static let previousRulesFile = "rules.json.previous"

    init() {}

    // MARK: Files (App Group)

    /// `<App Group>/blocker`; nil without the App Group entitlement.
    nonisolated static var folderURL: URL? {
      FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
        .appendingPathComponent(SafariBlockerFiles.folder, isDirectory: true)
    }

    /// `<App Group>/blocker/meta.json` for `FileSafariBlockerMetaStore`.
    nonisolated static var metaURL: URL? {
      folderURL?.appendingPathComponent(SafariBlockerFiles.metaFile, isDirectory: false)
    }

    private static func file(_ name: String) -> URL? {
      folderURL?.appendingPathComponent(name, isDirectory: false)
    }

    // MARK: SafariBlockerAdapter

    func state() async -> SafariBlockerState {
      switch await Self.readSwitch() {
      case .enabled: .on
      // Whether it was ever on is not known here: `SafariBlockerTamperClassifier` settles `.off` with the meta.
      case .disabled: .off
      case .unavailable: .fault(.stateUnavailable)
      }
    }

    func apply(_ rules: Data) async throws(SafariBlockerError) {
      let hadPrevious = try Self.replaceRules(with: rules)
      if let failure = await Self.reload() {
        // The last good rules go back, so what the extension hands out matches what the meta says was applied.
        // Without an earlier file the new one stays: it is still better than the extension's canary-only fallback.
        if hadPrevious { Self.restorePreviousRules() }
        throw failure
      }
      Self.removePreviousRules()
    }

    func openSettings() async throws(SafariBlockerError) {
      if let failure = await Self.openExtensionSettings() { throw failure }
    }

    func hasStoredRules() async -> Bool {
      guard let rules = Self.file(SafariBlockerFiles.rulesFile) else { return false }
      return FileManager.default.isReadableFile(atPath: rules.path)
    }

    // MARK: Rule file

    /// Writes `rules.json.tmp`, sets the current file aside as `rules.json.previous`, then renames the new file into
    /// place (atomic on the same volume). Creates the folder. On a throw the current rule file is untouched.
    /// Returns whether a rule file existed before.
    private static func replaceRules(with rules: Data) throws(SafariBlockerError) -> Bool {
      guard let folder = folderURL, let current = file(SafariBlockerFiles.rulesFile),
        let temp = file(SafariBlockerFiles.rulesTempFile), let previous = file(previousRulesFile)
      else { throw .storageFailed }
      let files = FileManager.default
      do {
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        // Readable after the first unlock: Safari may ask the extension for the file while the phone is locked,
        // and an unreadable file would silently leave only the canary fallback loaded.
        try rules.write(to: temp, options: [.completeFileProtectionUntilFirstUserAuthentication])
      } catch {
        throw .storageFailed
      }
      let hadPrevious = files.fileExists(atPath: current.path)
      if hadPrevious {
        try? files.removeItem(at: previous)
        guard link(current.path, previous.path) == 0 else {
          try? files.removeItem(at: temp)
          throw .storageFailed
        }
      }
      guard rename(temp.path, current.path) == 0 else {
        try? files.removeItem(at: temp)
        if hadPrevious { try? files.removeItem(at: previous) }
        throw .storageFailed
      }
      return hadPrevious
    }

    private static func restorePreviousRules() {
      guard let current = file(SafariBlockerFiles.rulesFile), let previous = file(previousRulesFile)
      else { return }
      _ = rename(previous.path, current.path)
    }

    private static func removePreviousRules() {
      guard let previous = file(previousRulesFile) else { return }
      try? FileManager.default.removeItem(at: previous)
    }

    // MARK: System calls

    private static func readSwitch() async -> SafariBlockerSwitchReading {
      await withCheckedContinuation { continuation in
        SFContentBlockerManager.getStateOfContentBlocker(
          withIdentifier: SafariBlockerFiles.extensionIdentifier
        ) { state, _ in
          guard let state else {
            continuation.resume(returning: .unavailable)
            return
          }
          continuation.resume(returning: state.isEnabled ? .enabled : .disabled)
        }
      }
    }

    /// nil = the call reported no error. That does **not** prove the rules are loaded (plan 09 §9.1).
    private static func reload() async -> SafariBlockerError? {
      await withCheckedContinuation { continuation in
        SFContentBlockerManager.reloadContentBlocker(
          withIdentifier: SafariBlockerFiles.extensionIdentifier
        ) { error in
          continuation.resume(returning: error.map(reloadError))
        }
      }
    }

    private static func reloadError(_ error: any Error) -> SafariBlockerError {
      let cocoa = error as NSError
      let underlying = cocoa.userInfo[NSUnderlyingErrorKey] as? NSError
      let isCompileFailure = [cocoa, underlying].contains { candidate in
        candidate?.domain == "WKErrorDomain" && candidate?.code == 6
      }
      return isCompileFailure ? .rulesRejected : .reloadFailed
    }

    /// nil = Settings opened. `SFErrorDomain` 6 (`maximumAttemptsExceeded`) is the system's rate limit (§9.1).
    private static func openExtensionSettings() async -> SafariBlockerError? {
      await withCheckedContinuation { continuation in
        SFSafariSettings.openExtensionsSettings(
          forIdentifiers: [SafariBlockerFiles.extensionIdentifier]
        ) { error in
          guard let error = error as NSError? else {
            continuation.resume(returning: nil)
            return
          }
          let isRateLimit =
            error.domain == SFErrorDomain
            && error.code == SFError.Code.maximumAttemptsExceeded.rawValue
          continuation.resume(returning: isRateLimit ? .settingsRateLimited : .settingsUnavailable)
        }
      }
    }
  }
#endif
