import Foundation

// Step 7 (Safari blocker), note 09 §6.1, ADR-0003. No Apple types cross this seam: the real
// `SafariContentBlockerAdapter` (app target, device spec only) maps `SFContentBlockerManager` and `SFSafariSettings`
// onto it; `FakeSafariBlockerAdapter` serves the Simulator, previews and tests.

/// Why the Safari blocker is "Not working" (note 09 §6.1, §7.1). Device-only detail for M9; the heartbeat carries
/// only `fault` (§8).
public enum SafariBlockerFault: String, Sendable, Codable, Hashable, CaseIterable {
  /// `getStateOfContentBlocker` returned an error (e.g. in the background).
  case stateCallFailed = "state_call_failed"
  /// `reloadContentBlocker` failed, also after the one retry (rules rejected, Cocoa error 4097, …).
  case reloadFailed = "reload_failed"
  /// The rule file could not be written to the App Group (no container, disk full, …).
  case writeFailed = "write_failed"
}

/// The four heartbeat values of `heartbeats.web_blocker_state` (note 09 §8). Raw values ARE the wire values, the
/// same ones WP3 uses in the backend enum and the payload.
public enum SafariBlockerStateKind: String, Sendable, Codable, Hashable, CaseIterable {
  case notSetUp = "not_set_up"
  case on
  case off
  case fault
}

/// The Safari blocker's state (note 09 §6.1, §7).
///
/// - `notSetUp`: never seen on (while Ungoon wanted it on);
/// - `on`: Safari's main "Allow Extension" switch is on (`isEnabled`);
/// - `off`: that switch is off after it was seen on;
/// - `fault`: the state call failed, or the rules could not be written or reloaded.
///
/// `on` is NOT proof that the rules are loaded: a reload returns "ok" even while the extension is off, and after a
/// delete + reinstall the switch reads on while only the canary fallback is served (§9.1). Only the visible
/// "Test now" sheet proves the rules block.
public enum SafariBlockerState: Sendable, Codable, Hashable {
  case notSetUp
  case on
  case off
  case fault(SafariBlockerFault)

  public var kind: SafariBlockerStateKind {
    switch self {
    case .notSetUp: .notSetUp
    case .on: .on
    case .off: .off
    case .fault: .fault
    }
  }

  /// The heartbeat value (`web_blocker_state`): `not_set_up`, `on`, `off` or `fault`.
  public var wireValue: String { kind.rawValue }
}

/// Errors the adapter reports. No Apple types (ADR-0003).
public enum SafariBlockerError: Error, Sendable, Hashable {
  /// The App Group container is not available (missing entitlement, or a Simulator build without it).
  case appGroupUnavailable
  /// Writing `blocker/rules.json` failed; the previous file (last good) is untouched.
  case writeFailed
  /// `reloadContentBlocker` returned an error.
  case reloadFailed
  /// `openExtensionsSettings` is rate-limited (`SFErrorDomain` 6, `SFErrorMaximumAttemptsExceeded`, §9.1): wait
  /// `retryAfter` seconds. The UI shows "wait a few seconds" instead of a dead button.
  case settingsRateLimited(retryAfter: TimeInterval)
  /// Settings could not be opened for another reason (app in the background, iOS before 26.2, …).
  case settingsUnavailable

  /// The fault M9 shows for an error of the write + reload path; nil for the Settings errors (those never change
  /// the blocker's state).
  public var fault: SafariBlockerFault? {
    switch self {
    case .appGroupUnavailable, .writeFailed: .writeFailed
    case .reloadFailed: .reloadFailed
    case .settingsRateLimited, .settingsUnavailable: nil
    }
  }
}

/// The only way UngoonCore and the app touch Safari's content blocker (note 09 §6.1, ADR-0003).
///
/// The real adapter (`App/Sources/SafariBlocker/SafariContentBlockerAdapter.swift`, compiled only with the device
/// spec) uses the extension ID `ch.phish.ungoon.SafariBlocker` and the App Group file
/// `group.ch.phish.ungoon/blocker/rules.json`. Implementations never log a domain or a rule (D7); a log line may
/// hold counts, times, error codes and the list version only.
public protocol SafariBlockerAdapter: Sendable {
  /// One read of Safari's main "Allow Extension" switch (`getStateOfContentBlocker` → `isEnabled`). Returns `.on`,
  /// `.off` or `.fault(.stateCallFailed)`. An adapter MAY return `.notSetUp` for "off and never seen on"; the
  /// classifier treats it like `.off` and decides "never set up" from its own record
  /// (`SafariBlockerTamperClassifier`). Works in the background with the phone locked (§9.1, test 9).
  func state() async -> SafariBlockerState
  /// The bytes of the App Group rule file, or nil when it is missing or unreadable (fresh install, delete +
  /// reinstall: the switch stays on but the file is gone, §9.1). Used (with the last reloaded digest) to skip
  /// unchanged reloads, to put the last good file back and to rebuild on first launch.
  func currentRules() async -> Data?
  /// Writes the rule file atomically (`blocker/rules.json.tmp` → rename), creating the `blocker/` folder when
  /// needed. On failure the previous file stays as the last good one.
  func writeRules(_ rules: Data) async throws(SafariBlockerError)
  /// Deletes the App Group rule file (best effort; missing is fine). Review H3: a file Safari never reloaded is not
  /// left behind when there is no previous file to put back; the extension then serves its fallback.
  func removeRules() async
  /// `reloadContentBlocker`. Success proves nothing: it is also "ok" while the extension is off (§9.1). Callers never
  /// reload twice in quick succession (a second reload right after a big one can be ignored, §6.1); use
  /// `applyRules(_:retryDelay:)`.
  func reload() async throws(SafariBlockerError)
  /// Opens Settings on the extension's page (`SFSafariSettings.openExtensionsSettings`, iOS 26.2+, foreground only).
  /// Rate-limited by the system: calls closer than `SafariSettingsOpenLimiter.minimumInterval` (15 s) apart fail
  /// with `.settingsRateLimited`. Implementations check a `SafariSettingsOpenLimiter` before calling the system and
  /// also map `SFErrorDomain` 6 to `.settingsRateLimited`.
  func openSettings() async throws(SafariBlockerError)
}

/// What `applyRules(_:lastAppliedDigest:retryDelay:)` did.
public enum SafariBlockerApplyOutcome: Sendable, Hashable {
  /// These exact bytes were reloaded successfully before (digest stored in `SafariBlockerMeta`) and the file still
  /// holds them: nothing written, no reload (note 09 §5.2 "unchanged means no reload").
  case unchanged
  /// Written and reloaded on the first try.
  case applied
  /// Written; the first reload failed, the retry after `retryDelay` succeeded.
  case appliedAfterRetry
}

extension SafariBlockerAdapter {
  /// Note 09 §6.1: write the rule file and reload, the one path the app uses after a web-filter change, on launch
  /// (rebuilds a file lost by delete + reinstall), after an app update (new list version) and on foreground.
  ///
  /// - Skips both steps only when `rules` are the bytes of the last SUCCESSFUL reload (`lastAppliedDigest`, kept in
  ///   `SafariBlockerMeta.appliedRulesDigest`) and the file still holds them (review H3). Equal file bytes alone are
  ///   not enough: a process killed between the write and the reload, or a failed reload, leaves the new bytes in the
  ///   file although Safari never took them.
  /// - On a reload error retries once after `retryDelay` (2 s on the device); when that fails too, puts the previous
  ///   file back as the last good one, or deletes the new file when there was none (best effort, no extra reload:
  ///   Safari still runs the rules it compiled before), and throws `.reloadFailed`. The digest is not stored, so the
  ///   next call tries again.
  /// - A write error throws at once (`.writeFailed` / `.appGroupUnavailable`); the old file was never replaced.
  ///
  /// The caller stores `digest` (default: computed here) as the new `lastAppliedDigest` after any non-throwing
  /// return. Success does not mean the rules are active (§9.1); the state read and "Test now" tell that.
  public func applyRules(
    _ rules: Data, digest: String? = nil, lastAppliedDigest: String?,
    retryDelay: Duration = .seconds(2)
  ) async throws(SafariBlockerError) -> SafariBlockerApplyOutcome {
    let digest = digest ?? SHA256Digest.hex(rules)
    let previous = await currentRules()
    if digest == lastAppliedDigest, previous == rules { return .unchanged }
    try await writeRules(rules)
    do {
      try await reload()
      return .applied
    } catch {
      try? await Task.sleep(for: retryDelay)
    }
    do {
      try await reload()
      return .appliedAfterRetry
    } catch {
      if let previous, previous != rules {
        try? await writeRules(previous)
      } else if previous == nil {
        await removeRules()
      }
      throw error
    }
  }
}

/// §9.1: `openExtensionsSettings` is rate-limited (`SFErrorDomain` 6). About 15 s between calls worked on the
/// device; a call 7 s after the previous one failed and nothing opened. Every attempt counts (whether the system's
/// own window restarts on a failed call is unknown, so the limiter assumes it does). Inject `now`; never reads the
/// clock itself.
public struct SafariSettingsOpenLimiter: Sendable, Codable, Hashable {
  /// Seconds between two `openExtensionsSettings` calls (§9.1).
  public static let minimumInterval: TimeInterval = 15

  /// When Settings was last asked to open (nil = never in this run).
  public private(set) var lastAttempt: Date?

  public init(lastAttempt: Date? = nil) {
    self.lastAttempt = lastAttempt
  }

  /// Seconds until the next call may be made; 0 = now. A clock that went backwards counts as "wait the full
  /// interval".
  public func waitTime(now: Date) -> TimeInterval {
    guard let lastAttempt else { return 0 }
    let elapsed = now.timeIntervalSince(lastAttempt)
    guard elapsed >= 0 else { return Self.minimumInterval }
    return max(0, Self.minimumInterval - elapsed)
  }

  public func canOpen(now: Date) -> Bool { waitTime(now: now) == 0 }

  /// Call right before asking the system.
  public mutating func recordAttempt(at now: Date) { lastAttempt = now }
}
