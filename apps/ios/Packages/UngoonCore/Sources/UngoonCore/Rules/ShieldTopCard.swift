import Foundation

/// The top card of **X1 · Get help** when it was opened from a block screen (05 User Flows X1-Shield-*, Improvement
/// Round 1 Step 1). One case per X1-Shield state, built from `UnlockEngine.decide`.
public enum ShieldTopCard: Sendable, Hashable {
  /// X1-Shield-Nudge: "Open {Module} after a pause · N opens left today" → S10 (`pauseSeconds` from the module,
  /// default `RuleConstants.nudgePauseDefaultSeconds`).
  case nudge(pauseSeconds: Int, opensRemaining: Int)
  /// X1-Shield-CapReached: "No opens left today. It resets at midnight." No open.
  case capReached
  /// X1-Shield-Commit: "Wait {n}, then write one sentence. Then it opens for 10 min." → S6.
  /// `waitSeconds` 0 = the wait is done and S6 asks for the reason (S6-Entry). `allowanceRemainingMinutes` 0 = the
  /// open is a 5-min extension (LV-6, S6-AllowanceUsed).
  case commit(waitSeconds: Int, allowanceRemainingMinutes: Int)
  /// X1-Shield-Lockdown-Paired: "Ask {partner} to open it", **disabled** until Step 2D builds S8/S9.
  /// `lockedUntil` = end of an active lock period, if any.
  case lockdownPaired(lockedUntil: Date?)
  /// X1-Shield-Lockdown-Solo: no partner and no lock period. No way to open; "Lower the level: 24 h wait" (FL-06).
  case lockdownSolo
  /// X1-Shield-LockActive: no partner, active lock period: "Locked until 3 Mar, 14:00". No way to open.
  case lockActive(until: Date)
  /// X1-Shield-Open: "Social is open until 14:13" (`until` nil = not shielded right now, e.g. outside its schedule).
  case open(until: Date?)
  /// X1-Shield-Generic: the hand-off has no slot (PF-09): "This block needs a refresh. Re-pick its apps in Ungoon."
  case generic

  /// The 05 User Flows state ID (previews, tests, logs; never sent anywhere).
  public var stateID: String {
    switch self {
    case .nudge: "X1-Shield-Nudge"
    case .capReached: "X1-Shield-CapReached"
    case .commit: "X1-Shield-Commit"
    case .lockdownPaired: "X1-Shield-Lockdown-Paired"
    case .lockdownSolo: "X1-Shield-Lockdown-Solo"
    case .lockActive: "X1-Shield-LockActive"
    case .open: "X1-Shield-Open"
    case .generic: "X1-Shield-Generic"
    }
  }

  /// Whether the card offers a way to open the target from here (S10 or S6).
  public var canOpen: Bool {
    switch self {
    case .nudge, .commit: true
    case .capReached, .lockdownPaired, .lockdownSolo, .lockActive, .open, .generic: false
    }
  }

  /// Maps a decision onto its card. `nil` (no slot) → `.generic`.
  public init(_ decision: UnlockDecision?) {
    guard let decision else {
      self = .generic
      return
    }
    switch decision {
    case .open(let until, _):
      self = .open(until: until)
    case .pause(let seconds, let remaining):
      self = .nudge(pauseSeconds: seconds, opensRemaining: remaining)
    case .dailyLimitReached:
      self = .capReached
    case .cooldown(let remaining, _, let allowance, _):
      self = .commit(waitSeconds: remaining, allowanceRemainingMinutes: allowance)
    case .reasonRequired(_, let allowance, _):
      self = .commit(waitSeconds: 0, allowanceRemainingMinutes: allowance)
    case .lockedRequestPartner(let until):
      self = .lockdownPaired(lockedUntil: until)
    case .lockedNoPartner(let until):
      self = until.map { .lockActive(until: $0) } ?? .lockdownSolo
    }
  }
}

extension UnlockEngine {
  /// X1-Shield top card for a hand-off: `module` nil (the token matched no module, PF-09) → `.generic`. `runtime` nil
  /// = no counters yet today (a fresh runtime is used).
  public static func topCard(module: Module?, runtime: ModuleRuntime?, context: DecisionContext)
    -> ShieldTopCard
  {
    guard let module else { return .generic }
    let state =
      runtime ?? ModuleRuntime(module: module, now: context.now, calendar: context.calendar)
    return ShieldTopCard(decide(module: module, runtime: state, context: context))
  }
}
