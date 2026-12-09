import Foundation

/// In-memory Safari blocker for the Simulator, previews and tests (note 09 §6.1, ADR-0003). Models what the Mac
/// spike saw on iOS 27.2.1 (§9.1):
/// - a reload returns "ok" while the extension is off, and Safari does not take the rules then;
/// - Safari pulls the rules by itself when the switch goes on (the fake does it at once, the device after 3–4 s);
/// - delete + reinstall keeps the switch on but removes the rule file, so Safari serves the fallback (its own canary);
/// - `openSettings` is rate-limited to one call per 15 s.
public actor FakeSafariBlockerAdapter: SafariBlockerAdapter {
  /// Starting points (`not_set_up`, `on`, `off`, `fault`).
  public enum Scenario: Sendable, Hashable {
    /// Fresh install: the switch was never turned on.
    case notSetUp
    /// The switch is on (and was turned on before).
    case on
    /// The switch was on once and is off now.
    case off
    /// The state call fails (the switch itself is on).
    case fault
  }

  /// Safari's main "Allow Extension" switch.
  public private(set) var switchOn: Bool
  /// Whether the switch has ever been on (for `.notSetUp`).
  public private(set) var everSwitchedOn: Bool
  /// When true, `state()` answers `.fault(.stateCallFailed)`.
  public private(set) var stateCallFails: Bool
  /// How many of the next `reload()` calls fail.
  public private(set) var pendingReloadFailures = 0
  /// When true, `writeRules` fails with this error.
  public private(set) var writeError: SafariBlockerError?
  /// When set, the next `openSettings` fails with it (after the rate limit check).
  public private(set) var failNextOpenSettings: SafariBlockerError?
  /// The App Group `blocker/rules.json` (nil = missing).
  public private(set) var ruleFile: Data?
  /// What Safari runs now (nil = it never asked). The fallback when it asked while the file was missing.
  public private(set) var servedRules: Data?
  /// Counters for tests.
  public private(set) var stateReadCount = 0
  public private(set) var writeCount = 0
  public private(set) var reloadCount = 0
  public private(set) var openSettingsCount = 0
  public private(set) var removeCount = 0
  /// Every successful `openSettings`, oldest first.
  public private(set) var settingsOpenedAt: [Date] = []
  public private(set) var limiter = SafariSettingsOpenLimiter()
  private let now: @Sendable () -> Date

  /// - Parameters:
  ///   - scenario: where the switch starts.
  ///   - ruleFile: the App Group file at start (nil = missing).
  ///   - now: the clock the Settings rate limit uses (inject a fixed one in tests).
  public init(
    scenario: Scenario = .notSetUp, ruleFile: Data? = nil,
    now: @escaping @Sendable () -> Date = { Date() }
  ) {
    switch scenario {
    case .notSetUp: (switchOn, everSwitchedOn, stateCallFails) = (false, false, false)
    case .on: (switchOn, everSwitchedOn, stateCallFails) = (true, true, false)
    case .off: (switchOn, everSwitchedOn, stateCallFails) = (false, true, false)
    case .fault: (switchOn, everSwitchedOn, stateCallFails) = (true, true, true)
    }
    self.ruleFile = ruleFile
    self.now = now
    if switchOn { servedRules = ruleFile ?? SafariBlockerRules.fallbackRules }
  }

  // MARK: SafariBlockerAdapter

  public func state() async -> SafariBlockerState {
    stateReadCount += 1
    if stateCallFails { return .fault(.stateCallFailed) }
    if switchOn { return .on }
    return everSwitchedOn ? .off : .notSetUp
  }

  public func currentRules() async -> Data? { ruleFile }

  public func writeRules(_ rules: Data) async throws(SafariBlockerError) {
    if let writeError { throw writeError }
    writeCount += 1
    ruleFile = rules
  }

  public func removeRules() async {
    removeCount += 1
    ruleFile = nil
  }

  public func reload() async throws(SafariBlockerError) {
    reloadCount += 1
    if pendingReloadFailures > 0 {
      pendingReloadFailures -= 1
      throw .reloadFailed
    }
    // §9.1: "ok" while off, and Safari does not ask the extension then.
    if switchOn { serveRules() }
  }

  public func openSettings() async throws(SafariBlockerError) {
    let time = now()
    let wait = limiter.waitTime(now: time)
    // Like the real adapter (review L2): a rate-limited call never reaches the system, so it is not an attempt.
    guard wait == 0 else { throw .settingsRateLimited(retryAfter: wait) }
    limiter.recordAttempt(at: time)
    if let error = failNextOpenSettings {
      failNextOpenSettings = nil
      throw error
    }
    openSettingsCount += 1
    settingsOpenedAt.append(time)
  }

  // MARK: Script

  /// The user flips Safari's main switch in Settings. Switching on makes Safari pull the rules (§9.1).
  public func setSwitch(on: Bool) {
    switchOn = on
    if on {
      everSwitchedOn = true
      serveRules()
    }
  }

  /// The state call starts / stops failing (background-call failure).
  public func setStateCallFails(_ fails: Bool) { stateCallFails = fails }

  /// The next `count` reloads fail.
  public func failNextReloads(_ count: Int = 1) { pendingReloadFailures = max(0, count) }

  /// Writes fail with `error` until cleared with nil.
  public func setWriteError(_ error: SafariBlockerError?) { writeError = error }

  /// The next `openSettings` fails with `error` (when it is not rate-limited).
  public func failNextOpenSettings(with error: SafariBlockerError) { failNextOpenSettings = error }

  /// Delete + reinstall (§9.1): the switch keeps its state, the App Group file is gone, Safari keeps the rules it
  /// compiled until it asks again.
  public func simulateReinstall() { ruleFile = nil }

  /// Whether the "Test now" built-rules canary would be blocked: Safari runs a built rule file (review H2: the
  /// fallback holds only its own canary). The device answers this only through the visible Safari sheet (§6.4).
  public var blocksCanary: Bool { blocks(SafariBlockerRules.canaryURL) }

  /// Whether Safari would block `address` with the rules it runs now: only the two "Test now" canaries are modelled
  /// (a served file blocks a canary when it holds that canary's rule).
  public func blocks(_ address: String) -> Bool {
    guard switchOn, let servedRules else { return false }
    let served = String(decoding: servedRules, as: UTF8.self)
    switch address {
    case SafariBlockerRules.canaryURL: return served.contains(SafariBlockerRules.canaryRuleJSON)
    case SafariBlockerRules.fallbackCanaryURL:
      return served.contains(SafariBlockerRules.fallbackCanaryRuleJSON)
    default: return false
    }
  }

  private func serveRules() { servedRules = ruleFile ?? SafariBlockerRules.fallbackRules }
}
