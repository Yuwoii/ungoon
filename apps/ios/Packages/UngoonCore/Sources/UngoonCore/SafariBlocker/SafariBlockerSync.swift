import Foundation

/// Why the rules are written and reloaded (plan 09 §6.1, §9.1). For the log: a reason, never a site.
public enum SafariBlockerReloadReason: String, Sendable, Hashable, CaseIterable {
  /// No rules were ever written by this install (fresh install, or delete + reinstall).
  case firstLaunch
  /// The rule file is gone although rules were written before.
  case ruleFileMissing
  /// An app update brought a new list version and the rule bytes changed with it.
  case listVersionChanged
  /// A category or an own site changed.
  case rulesChanged
}

/// What one sync has to do.
public struct SafariBlockerSyncPlan: Sendable, Hashable {
  /// nil = the stored rules are current: **no reload**.
  public var reload: SafariBlockerReloadReason?
  /// Save this when no reload is needed, or after the reload succeeded. Never save it after a failed reload.
  public var metaWhenDone: SafariBlockerMeta

  public init(reload: SafariBlockerReloadReason?, metaWhenDone: SafariBlockerMeta) {
    self.reload = reload
    self.metaWhenDone = metaWhenDone
  }
}

/// "Does this change need a reload?" (plan 09 §5.2, §6.1, §9.1). The app rebuilds the rules on launch /
/// foreground, after any web-filter change and after an update, then asks here.
public enum SafariBlockerSync {
  /// Ungoon wants the Safari list when a category is on or at least one valid own site exists.
  public static func expectedEnabled(
    categories: Set<SafariBlockerCategory>, ownSites: [String]
  ) -> Bool {
    !categories.isEmpty || !SafariBlockerOwnSites.split(ownSites).safari.isEmpty
  }

  /// - Parameters:
  ///   - meta: the stored `blocker/meta.json`.
  ///   - fingerprint: `SafariBlockerRuleSet.fingerprint` of the rules just built.
  ///   - listVersion: `SafariBlockerLists.version` they were built from.
  ///   - hasStoredRules: `SafariBlockerAdapter.hasStoredRules()`.
  public static func plan(
    meta: SafariBlockerMeta, fingerprint: String, listVersion: Int, hasStoredRules: Bool
  ) -> SafariBlockerSyncPlan {
    let done = meta.recordingApplied(fingerprint: fingerprint, listVersion: listVersion)
    let reason: SafariBlockerReloadReason?
    if meta.rulesFingerprint == nil {
      reason = .firstLaunch
    } else if !hasStoredRules {
      // Even when the bytes are the same and the switch reads on: only the extension's fallback is loaded.
      reason = .ruleFileMissing
    } else if meta.rulesFingerprint != fingerprint {
      reason = meta.listVersion == listVersion ? .rulesChanged : .listVersionChanged
    } else {
      // Same bytes: no reload, even after a list update that did not touch what is switched on.
      reason = nil
    }
    return SafariBlockerSyncPlan(reload: reason, metaWhenDone: done)
  }
}

/// Reload spacing and retry (plan 09 §6.1): never two reloads in quick succession (a second reload shortly
/// after a big one can be ignored), one retry after 2 s, then fault.
public struct SafariBlockerReloadPolicy: Sendable, Hashable {
  /// Seconds between the end of one reload and the start of the next.
  public var minimumSpacing: TimeInterval
  /// Seconds between a failed reload and its retry.
  public var retryDelay: TimeInterval
  /// Attempts per request, the retry included.
  public var maxAttempts: Int

  public init(
    minimumSpacing: TimeInterval = 2, retryDelay: TimeInterval = 2, maxAttempts: Int = 2
  ) {
    self.minimumSpacing = minimumSpacing
    self.retryDelay = retryDelay
    self.maxAttempts = max(1, maxAttempts)
  }

  public static let standard = SafariBlockerReloadPolicy()
}

/// What the caller of `SafariBlockerReloadGate` does next.
public enum SafariBlockerReloadStep: Sendable, Hashable {
  /// Nothing to load.
  case idle
  /// Call `SafariBlockerAdapter.apply` now with the newest rules, then `finished(error:at:)`.
  case reload(attempt: Int)
  /// Too soon after the previous reload: ask again at this time.
  case wait(until: Date)
  /// A reload is running; its `finished` call decides what follows.
  case inFlight
  /// Gave up after the retry. Shown as "Not working"; `request()` ("Try again") starts over.
  case fault(SafariBlockerFault)
}

/// The reload state machine. A value type with the clock injected: the owning store keeps one, calls `request()`
/// when `SafariBlockerSyncPlan.reload` is set, then follows `next(now:)`.
///
///     gate.request()
///     loop: switch gate.next(now: clock()) {
///       case .reload: do { try await adapter.apply(rules); gate.finished(error: nil, at: clock()) }
///                     catch { gate.finished(error: error, at: clock()) }
///       case .wait(let until): sleep until `until`
///       case .idle, .inFlight, .fault: break loop
///     }
public struct SafariBlockerReloadGate: Sendable, Hashable {
  private enum Phase: Sendable, Hashable {
    case idle
    case pending(failures: Int)
    case inFlight(failures: Int, again: Bool)
    case failed(SafariBlockerFault)
  }

  public let policy: SafariBlockerReloadPolicy
  /// When the last reload attempt ended (success or failure).
  public private(set) var lastFinishedAt: Date?
  private var phase: Phase = .idle

  public init(policy: SafariBlockerReloadPolicy = .standard, lastFinishedAt: Date? = nil) {
    self.policy = policy
    self.lastFinishedAt = lastFinishedAt
  }

  /// The fault the last request ended in, until the next `request()`.
  public var fault: SafariBlockerFault? {
    if case .failed(let fault) = phase { return fault }
    return nil
  }

  /// A reload is wanted or running.
  public var isBusy: Bool {
    switch phase {
    case .pending, .inFlight: true
    case .idle, .failed: false
    }
  }

  /// New rules are to be loaded (or "Try again"). While a reload runs, it is remembered and runs once
  /// afterwards with the then newest rules: requests are folded, never queued.
  public mutating func request() {
    switch phase {
    case .idle, .failed, .pending: phase = .pending(failures: 0)
    case .inFlight(let failures, _): phase = .inFlight(failures: failures, again: true)
    }
  }

  public mutating func next(now: Date) -> SafariBlockerReloadStep {
    switch phase {
    case .idle: return .idle
    case .failed(let fault): return .fault(fault)
    case .inFlight: return .inFlight
    case .pending(let failures):
      if let last = lastFinishedAt {
        if now < last {
          // The clock was set back: the old time means nothing any more.
          lastFinishedAt = nil
        } else {
          let gap =
            failures > 0 ? max(policy.retryDelay, policy.minimumSpacing) : policy.minimumSpacing
          let earliest = last.addingTimeInterval(gap)
          if now < earliest { return .wait(until: earliest) }
        }
      }
      phase = .inFlight(failures: failures, again: false)
      return .reload(attempt: failures + 1)
    }
  }

  /// The `apply` call that `.reload` asked for has ended. Ignored when no reload is in flight.
  public mutating func finished(error: SafariBlockerError?, at now: Date) {
    guard case .inFlight(let failures, let again) = phase else { return }
    lastFinishedAt = now
    if again {
      phase = .pending(failures: 0)
    } else if let error {
      let failed = failures + 1
      phase =
        failed >= policy.maxAttempts
        ? .failed(error.fault ?? .reloadFailed) : .pending(failures: failed)
    } else {
      phase = .idle
    }
  }
}

/// Whether the "Open Safari settings" button may call the system now.
public enum SafariBlockerSettingsDecision: Sendable, Hashable {
  case open
  /// Too soon: show "wait a few seconds" instead of a dead button (plan 09 §9.1).
  case wait(seconds: TimeInterval)
}

/// `openExtensionsSettings` is rate-limited (`SFErrorDomain` 6): a call 7 s after the previous one failed and
/// nothing opened; about 15 s worked (Mac spike 2026-12-07/08).
public enum SafariBlockerSettingsThrottle {
  public static let minimumInterval: TimeInterval = 15

  public static func decision(lastOpenAt: Date?, now: Date) -> SafariBlockerSettingsDecision {
    guard let lastOpenAt else { return .open }
    let elapsed = now.timeIntervalSince(lastOpenAt)
    // A clock that was set back must not lock the button; the system still refuses if it is too soon.
    guard elapsed >= 0, elapsed < minimumInterval else { return .open }
    return .wait(seconds: minimumInterval - elapsed)
  }

  public static func decision(meta: SafariBlockerMeta, now: Date) -> SafariBlockerSettingsDecision {
    decision(lastOpenAt: meta.lastSettingsOpenAt, now: now)
  }
}
