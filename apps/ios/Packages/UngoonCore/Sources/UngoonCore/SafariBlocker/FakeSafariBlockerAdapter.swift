import Foundation

/// In-memory adapter for the Simulator, previews and tests (plan 09 §6.1, ADR-0003). It plays the behaviour the
/// spike found on the device (§9.1): a reload returns "ok" while the extension is off, Safari pulls the stored
/// file itself when the switch goes on, and a reinstall keeps the switch but loses the rule file. Scriptable:
/// switch on / off, not set up, faults, apply failures, the Settings rate limit.
public actor FakeSafariBlockerAdapter: SafariBlockerAdapter {
  /// Safari's "Allow Extension" switch.
  public private(set) var isSwitchOn: Bool
  /// The switch was on at least once ("switched off" instead of "not set up").
  public private(set) var everSwitchedOn: Bool
  /// While set, `state()` answers this fault (a failing state call says nothing about the switch).
  public private(set) var scriptedFault: SafariBlockerFault?
  /// What the App Group rule file would hold (the last good rules); nil = no file.
  public private(set) var storedRules: Data?
  /// What Safari has compiled and enforces; nil = nothing (the extension is off).
  public private(set) var loadedRules: Data?
  /// The rule bytes of every `apply` that succeeded, oldest first.
  public private(set) var appliedRules: [Data] = []
  /// Every `apply` call, failed ones included.
  public private(set) var applyCallCount = 0
  public private(set) var stateCallCount = 0
  /// Every `openSettings` call, failed ones included.
  public private(set) var openSettingsCallCount = 0
  /// The `openSettings` calls that opened Settings.
  public private(set) var settingsOpenedCount = 0

  private var applyFailures: [SafariBlockerError] = []
  private var nextSettingsError: SafariBlockerError?
  private var switchOnWhenSettingsOpen = false
  private let settingsClock: (@Sendable () -> Date)?
  private var lastSettingsOpenAt: Date?

  /// - Parameters:
  ///   - state: the state to start in. `.fault` starts with the switch on underneath.
  ///   - storedRules: an existing rule file.
  ///   - settingsClock: when given, `openSettings` is rate-limited like the system
  ///     (`SafariBlockerSettingsThrottle.minimumInterval` between calls) on this clock.
  public init(
    state: SafariBlockerState = .notSetUp, storedRules: Data? = nil,
    settingsClock: (@Sendable () -> Date)? = nil
  ) {
    switch state {
    case .notSetUp:
      isSwitchOn = false
      everSwitchedOn = false
    case .off:
      isSwitchOn = false
      everSwitchedOn = true
    case .on:
      isSwitchOn = true
      everSwitchedOn = true
    case .fault(let fault):
      isSwitchOn = true
      everSwitchedOn = true
      scriptedFault = fault
    }
    self.storedRules = storedRules
    self.loadedRules = isSwitchOn ? storedRules ?? SafariBlockerRules.fallbackOnly : nil
    self.settingsClock = settingsClock
  }

  // MARK: Script

  /// The user flips "Allow Extension" in Settings. Switching on makes Safari pull the stored file (or the
  /// extension's fallback, `SafariBlockerRules.fallbackOnly`); switching off unloads everything.
  public func setSwitch(on isOn: Bool) {
    isSwitchOn = isOn
    if isOn {
      everSwitchedOn = true
      loadedRules = storedRules ?? SafariBlockerRules.fallbackOnly
    } else {
      loadedRules = nil
    }
  }

  /// `state()` answers `.fault(fault)` until it is cleared with nil.
  public func setFault(_ fault: SafariBlockerFault?) { scriptedFault = fault }

  /// The next `times` calls of `apply` throw `error` and leave the stored and loaded rules untouched.
  public func failNextApply(_ error: SafariBlockerError, times: Int = 1) {
    applyFailures.append(contentsOf: Array(repeating: error, count: max(0, times)))
  }

  /// Delete + reinstall: the switch stays as it is, the rule file is gone, Safari is left with the extension's
  /// fallback (`SafariBlockerRules.fallbackOnly`).
  public func removeStoredRules() {
    storedRules = nil
    if isSwitchOn { loadedRules = SafariBlockerRules.fallbackOnly }
  }

  /// The next `openSettings` throws `error` (for example `.settingsRateLimited`).
  public func failNextOpenSettings(_ error: SafariBlockerError) { nextSettingsError = error }

  /// When true, a successful `openSettings` plays the user switching the extension on (the Simulator has no
  /// Settings page for it).
  public func setSwitchOnWhenSettingsOpen(_ value: Bool) { switchOnWhenSettingsOpen = value }

  /// What "Test now" would see in Safari: a canary is blocked only while the switch is on and the loaded rules
  /// hold its rule. The fallback canary is loaded only when the first canary loaded
  /// (`SafariBlockerSelfTest.needsFallbackLoad`). Offline, neither page loads.
  public func probe(online: Bool = true) -> SafariBlockerProbe {
    guard online else { return SafariBlockerProbe(canary: .blocked, control: .blocked) }
    func load(_ rule: String) -> SafariBlockerProbeLoad {
      isSwitchOn && loadedRules?.range(of: Data(rule.utf8)) != nil ? .blocked : .loaded
    }
    let canary = load(SafariBlockerRules.canaryRule)
    let fallback: SafariBlockerProbeLoad? =
      SafariBlockerSelfTest.needsFallbackLoad(canary: canary, control: .loaded)
      ? load(SafariBlockerRules.fallbackCanaryRule) : nil
    return SafariBlockerProbe(canary: canary, control: .loaded, fallback: fallback)
  }

  // MARK: SafariBlockerAdapter

  public func state() async -> SafariBlockerState {
    stateCallCount += 1
    if let scriptedFault { return .fault(scriptedFault) }
    if isSwitchOn { return .on }
    return everSwitchedOn ? .off : .notSetUp
  }

  public func apply(_ rules: Data) async throws(SafariBlockerError) {
    applyCallCount += 1
    if !applyFailures.isEmpty { throw applyFailures.removeFirst() }
    storedRules = rules
    appliedRules.append(rules)
    // Returns without an error while the extension is off, and Safari loads nothing then (§9.1).
    if isSwitchOn { loadedRules = rules }
  }

  public func openSettings() async throws(SafariBlockerError) {
    openSettingsCallCount += 1
    if let error = nextSettingsError {
      nextSettingsError = nil
      throw error
    }
    if let settingsClock {
      let now = settingsClock()
      let decision = SafariBlockerSettingsThrottle.decision(
        lastOpenAt: lastSettingsOpenAt, now: now)
      guard decision == .open else { throw .settingsRateLimited }
      lastSettingsOpenAt = now
    }
    settingsOpenedCount += 1
    if switchOnWhenSettingsOpen { setSwitch(on: true) }
  }

  public func hasStoredRules() async -> Bool { storedRules != nil }
}
