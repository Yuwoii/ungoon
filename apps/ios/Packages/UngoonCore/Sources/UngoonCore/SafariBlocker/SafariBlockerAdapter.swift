import Foundation

// Step 7 (plan 09 §6.1, ADR-0003): the big website list for Safari, loaded through a Safari content blocker
// extension. Everything in this folder is pure Swift: no SafariServices, no file I/O, no clock. Sites, lists and
// categories stay on the device (D7); only `SafariBlockerState` may be mapped to the heartbeat enum.

/// Why the Safari list is not working (plan 09 §7.1). A fault is shown to the user only; it never alerts the
/// partner (owner rule, §7.2).
public enum SafariBlockerFault: String, Sendable, Hashable, CaseIterable {
  /// The state call failed (for example in a background run): nothing is known about the switch.
  case stateUnavailable
  /// The reload call reported an error, also on the retry.
  case reloadFailed
  /// Safari refused to compile the rule file.
  case rulesRejected
  /// The rule file could not be written to the App Group.
  case storageFailed
}

/// What Ungoon knows about the content blocker (plan 09 §6.1). It reflects only Safari's main "Allow Extension"
/// switch: the Private Browsing, per-profile and per-site switches are invisible (§3, ADR-0003).
public enum SafariBlockerState: Sendable, Hashable {
  /// The switch is off and was never seen on.
  case notSetUp
  /// The switch is on. That alone does not prove the rules are loaded (§9.1).
  case on  // swiftlint:disable:this identifier_name
  /// The switch is off and was on before.
  case off
  /// Reload failed, rules rejected or the state call failed.
  case fault(SafariBlockerFault)
}

/// One raw answer of the system's state call, before Ungoon's own memory is applied.
public enum SafariBlockerSwitchReading: Sendable, Hashable, CaseIterable {
  /// `isEnabled == true`.
  case enabled
  /// `isEnabled == false`.
  case disabled
  /// The call returned an error.
  case unavailable
}

extension SafariBlockerState {
  /// Maps a raw reading to a state. A failed call is a **fault**, never "off" (§7.2): only a real "disabled"
  /// answer may lead to a partner alert. `everSeenOn` comes from `SafariBlockerMeta`.
  public static func resolve(
    _ reading: SafariBlockerSwitchReading, everSeenOn: Bool
  ) -> SafariBlockerState {
    switch reading {
    case .enabled: .on
    case .disabled: everSeenOn ? .off : .notSetUp
    case .unavailable: .fault(.stateUnavailable)
    }
  }
}

/// Errors the adapter can report. No Apple types cross the seam (ADR-0003).
public enum SafariBlockerError: Error, Sendable, Equatable, CaseIterable {
  /// `apply`: the rule file could not be written. The previous file stays in place.
  case storageFailed
  /// `apply`: the reload call reported an error.
  case reloadFailed
  /// `apply`: Safari refused the rule file.
  case rulesRejected
  /// `openSettings`: called again too soon (`SFErrorDomain` 6). About 15 s between calls works (§9.1).
  case settingsRateLimited
  /// `openSettings`: Settings could not be opened (not in the foreground, or not supported in this build).
  case settingsUnavailable

  /// The fault an `apply` error stands for; nil for the Settings errors.
  public var fault: SafariBlockerFault? {
    switch self {
    case .storageFailed: .storageFailed
    case .reloadFailed: .reloadFailed
    case .rulesRejected: .rulesRejected
    case .settingsRateLimited, .settingsUnavailable: nil
    }
  }
}

/// The only way UngoonCore and the app touch the Safari content blocker (plan 09 §6.1, ADR-0003).
///
/// The real adapter lives in the app target (device spec only) and wraps `SFContentBlockerManager` and
/// `SFSafariSettings`; `FakeSafariBlockerAdapter` serves the Simulator, previews and tests. Implementations never
/// log or upload a site, a list or a category (D7). They do one thing per call: spacing, the retry and the
/// Settings throttle are decided by `SafariBlockerReloadGate` and `SafariBlockerSettingsThrottle`.
public protocol SafariBlockerAdapter: Sendable {
  /// One read of the main switch. A failed call is `.fault(.stateUnavailable)`, never `.off`. An adapter that
  /// does not know whether the switch was ever on may answer `.off`: `SafariBlockerTamperClassifier` settles it
  /// to `.notSetUp` with the meta.
  func state() async -> SafariBlockerState
  /// Writes `rules` as the App Group rule file (atomically; on a throw the previous file stays) and asks Safari to
  /// reload it. One attempt. **Success does not prove the rules are loaded**: the call also returns without an
  /// error while the extension is switched off (§9.1).
  func apply(_ rules: Data) async throws(SafariBlockerError)
  /// Opens Settings on the extension's page. Foreground only, rate-limited by the system.
  func openSettings() async throws(SafariBlockerError)
  /// Whether the App Group rule file exists. After delete + reinstall the switch still reads on while the file
  /// is gone and the extension serves its fallback (`SafariBlockerRules.fallbackOnly`) (§9.1), so the app must rebuild.
  func hasStoredRules() async -> Bool
}

/// Names shared by the app, the extension and the list pipeline (plan 09 §4, §6.2).
public enum SafariBlockerFiles {
  /// Bundle identifier of the content blocker extension (final, brief D1).
  public static let extensionIdentifier = "ch.phish.ungoon.SafariBlocker"
  /// Folder inside the App Group container and inside the app bundle's resources.
  public static let folder = "blocker"
  /// App Group: the last good rule file the extension hands to Safari.
  public static let rulesFile = "rules.json"
  /// App Group: written first, then renamed over `rulesFile`.
  public static let rulesTempFile = "rules.json.tmp"
  /// App Group: `SafariBlockerMeta`.
  public static let metaFile = "meta.json"
  /// App bundle: `SafariBlockerManifest`.
  public static let manifestFile = "manifest.json"
}
