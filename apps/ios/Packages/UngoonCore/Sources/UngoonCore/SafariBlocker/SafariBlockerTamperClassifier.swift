import Foundation

/// What to do after one read of the content blocker state (plan 09 §7.2). Neutral: the app maps it to its own
/// tamper report and notification types. It never carries a site, a list or a category.
public enum SafariBlockerTamperDecision: Sendable, Hashable {
  /// Nothing to tell anyone.
  case nothing
  /// The main switch went off in Settings while the list was wanted: tell the partner at once.
  case alertPartnerSwitchedOff
  /// The switch is back on after a reported switch-off: quiet "restored".
  case notifyPartnerRestored
  /// Not working: shown to the user only, never a partner alert (owner rule).
  case showFaultToUser(SafariBlockerFault)

  /// True only for the two decisions that reach the partner.
  public var tellsPartner: Bool {
    switch self {
    case .alertPartnerSwitchedOff, .notifyPartnerRestored: true
    case .nothing, .showFaultToUser: false
    }
  }
}

/// The classifier's answer: the decision, the settled state for the UI and the heartbeat, and the meta to save.
public struct SafariBlockerTamperResult: Sendable, Hashable {
  public var decision: SafariBlockerTamperDecision
  /// The state after Ungoon's own memory is applied (`.off` without an earlier "on" is `.notSetUp`).
  public var state: SafariBlockerState
  /// Save this to `blocker/meta.json` before acting on the decision.
  public var meta: SafariBlockerMeta

  public init(
    decision: SafariBlockerTamperDecision, state: SafariBlockerState, meta: SafariBlockerMeta
  ) {
    self.decision = decision
    self.state = state
    self.meta = meta
  }
}

/// Plan 09 §7.2, the truth table:
///
/// | Situation | Decision |
/// |---|---|
/// | Switched off in Settings while wanted (the switch was on before) | `alertPartnerSwitchedOff`, once |
/// | Wanted again (a module turned on) while the switch is off (it was on before) | `alertPartnerSwitchedOff`, once |
/// | Fault (rules not loading, state call error) | `showFaultToUser`, never the partner |
/// | Back on after a reported switch-off | `notifyPartnerRestored` |
/// | Never set up | `nothing` |
/// | The list is no longer wanted (Ungoon's own change) | `nothing`; an open episode ends quietly |
///
/// Owner decision 2026-12-09: "switched off" no longer needs an "on" seen since the list became wanted; an "on"
/// seen at any time before (`everSeenOn`: setup was completed) is enough.
///
/// Only the main "Allow Extension" switch is seen. Run it on every foreground and in the heartbeat run.
public enum SafariBlockerTamperClassifier {
  public static func classify(
    state: SafariBlockerState, meta: SafariBlockerMeta
  ) -> SafariBlockerTamperResult {
    var meta = meta
    switch state {
    case .on:
      meta.everSeenOn = true
      // The alert is armed only by an "on" that was seen while the list was wanted.
      meta.seenOnSinceExpected = meta.expectedEnabled
      guard meta.switchedOffReported else {
        return SafariBlockerTamperResult(decision: .nothing, state: .on, meta: meta)
      }
      meta.switchedOffReported = false
      return SafariBlockerTamperResult(decision: .notifyPartnerRestored, state: .on, meta: meta)
    case .off, .notSetUp:
      let settled: SafariBlockerState = state == .off && meta.everSeenOn ? .off : .notSetUp
      let isTamper = settled == .off && meta.expectedEnabled && !meta.switchedOffReported
      guard isTamper else {
        return SafariBlockerTamperResult(decision: .nothing, state: settled, meta: meta)
      }
      meta.switchedOffReported = true
      return SafariBlockerTamperResult(
        decision: .alertPartnerSwitchedOff, state: .off, meta: meta)
    case .fault(let fault):
      // A fault says nothing about the switch: it opens no episode and closes none.
      let decision: SafariBlockerTamperDecision =
        meta.expectedEnabled ? .showFaultToUser(fault) : .nothing
      return SafariBlockerTamperResult(decision: decision, state: state, meta: meta)
    }
  }

  /// The state the heartbeat may carry, given the meta `classify` returned. "Off" is reported only while a
  /// switch-off episode is open, so the server can never raise a partner alert for a list that was never set up
  /// or that Ungoon itself turned off. Still only a state: no site, list or category (D7).
  public static func reportableState(
    _ state: SafariBlockerState, meta: SafariBlockerMeta
  ) -> SafariBlockerState {
    switch state {
    case .on, .notSetUp, .fault: state
    case .off: meta.switchedOffReported ? .off : .notSetUp
    }
  }
}
