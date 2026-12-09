import Foundation

/// The one status row on M9, "Safari list" (plan 09 §6.4): Off · Not set up · On · Switched off in Settings ·
/// Not working. The strings live in the String Catalog; this is only the state.
public enum SafariBlockerRowStatus: String, Sendable, Hashable, CaseIterable {
  /// Ungoon does not want the list (no category on, no own site).
  case off
  case notSetUp
  case on  // swiftlint:disable:this identifier_name
  case switchedOff
  case notWorking

  /// - Parameters:
  ///   - state: the settled state (`SafariBlockerTamperResult.state`).
  ///   - expectedEnabled: `SafariBlockerMeta.expectedEnabled`.
  ///   - reloadFault: `SafariBlockerReloadGate.fault`, when the last reload gave up.
  ///   - lastTest: the last "Test now" result of this app run, if any.
  public static func resolve(
    state: SafariBlockerState, expectedEnabled: Bool, reloadFault: SafariBlockerFault? = nil,
    lastTest: SafariBlockerTestResult? = nil
  ) -> SafariBlockerRowStatus {
    guard expectedEnabled else { return .off }
    switch state {
    case .notSetUp: return .notSetUp
    case .off: return .switchedOff
    case .fault: return .notWorking
    case .on: return reloadFault != nil || lastTest == .rulesNotActive ? .notWorking : .on
    }
  }

  /// The row's button.
  public var action: SafariBlockerRowAction? {
    switch self {
    case .off: nil
    case .notSetUp: .setUp
    case .on: .testNow
    case .switchedOff: .openSettings
    case .notWorking: .tryAgain
    }
  }
}

/// What the M9 row offers (plan 09 §6.4, §7.2).
public enum SafariBlockerRowAction: String, Sendable, Hashable, CaseIterable {
  /// Show the setup sheet ("Open Safari settings").
  case setUp
  /// Repair: open Settings on the extension's page.
  case openSettings
  /// Rebuild and reload the rules.
  case tryAgain
  /// The "Test now" self-check.
  case testNow
}

/// One load in the visible Safari sheet of "Test now" (plan 09 §6.4).
public enum SafariBlockerProbeLoad: String, Sendable, Hashable, CaseIterable {
  /// The page loaded (`didCompleteInitialLoad` true).
  case loaded
  /// The load failed (`didCompleteInitialLoad` false): blocked by the rules, or offline.
  case blocked
  /// No answer in time.
  case timedOut
}

/// Result of "Test now".
public enum SafariBlockerTestResult: String, Sendable, Hashable, CaseIterable {
  /// The canary was blocked and the control page loaded.
  case working
  /// The canary loaded: the rules are not active.
  case rulesNotActive
  /// The control page did not load (offline?) or the canary gave no answer: nothing can be said.
  case inconclusive
}

/// The loads of one "Test now" run: `SafariBlockerRules.canaryURL` and `SafariBlockerRules.controlURL`, and
/// `SafariBlockerRules.fallbackCanaryURL` only when the first two loaded (`SafariBlockerSelfTest.needsFallbackLoad`).
public struct SafariBlockerProbe: Sendable, Hashable {
  public var canary: SafariBlockerProbeLoad
  public var control: SafariBlockerProbeLoad
  /// The fallback canary; nil when it was not loaded.
  public var fallback: SafariBlockerProbeLoad?

  public init(
    canary: SafariBlockerProbeLoad, control: SafariBlockerProbeLoad,
    fallback: SafariBlockerProbeLoad? = nil
  ) {
    self.canary = canary
    self.control = control
    self.fallback = fallback
  }

  public var result: SafariBlockerTestResult {
    SafariBlockerSelfTest.classify(canary: canary, control: control)
  }

  /// Safari runs the extension's bundled fallback only (the App Group file was missing when Safari asked): the
  /// full rules' canary loaded, the fallback's canary was blocked. The result is `.rulesNotActive`; the app then
  /// reloads the rules once.
  public var isBackupOnly: Bool { result == .rulesNotActive && fallback == .blocked }
}

/// "Test now" (plan 09 §6.4): runs only on the user's tap and once right after setup, never silently.
public enum SafariBlockerSelfTest {
  /// The fallback canary is loaded only when the full rules' canary and the control page both loaded: that is the
  /// one case where "only the fallback is active" is still open.
  public static func needsFallbackLoad(
    canary: SafariBlockerProbeLoad, control: SafariBlockerProbeLoad
  ) -> Bool {
    canary == .loaded && control == .loaded
  }

  public static func classify(
    canary: SafariBlockerProbeLoad, control: SafariBlockerProbeLoad
  ) -> SafariBlockerTestResult {
    // Without a control load a failed canary could just be "offline".
    guard control == .loaded else { return .inconclusive }
    switch canary {
    case .blocked: return .working
    case .loaded: return .rulesNotActive
    case .timedOut: return .inconclusive
    }
  }
}
