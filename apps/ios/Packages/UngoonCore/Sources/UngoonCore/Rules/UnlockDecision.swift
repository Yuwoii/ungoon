import Foundation

/// Why a target is currently not shielded.
public enum OpenReason: String, Sendable, Codable, Hashable {
  /// Module disabled or outside its schedule (SC-1).
  case notShielded
  /// LV-2 Nudge session after "Open anyway".
  case nudgeSession
  /// LV-4 / LV-6 Commit session or extension.
  case commitSession
  /// UR-3 partner grant.
  case partnerGrant
}

/// What the shield (or the app's shield screen) shows for a target right now (LV-2 … LV-7, UR-1).
public enum UnlockDecision: Sendable, Hashable {
  /// Not shielded; `until` = when the shield returns (nil = not scheduled to return).
  case open(until: Date?, reason: OpenReason)
  /// LV-2: Nudge pause of `seconds`, then "Close" / "Open anyway"; `opensRemaining` today (LV-3).
  case pause(seconds: Int, opensRemaining: Int)
  /// LV-3: open cap used; only "Close" and "Ask partner" (if paired).
  case dailyLimitReached(canRequestPartner: Bool)
  /// LV-4: cooldown running/not yet started; `remainingSeconds` left at the current `step`.
  /// `allowanceRemainingMinutes` 0 means the next open is an extension (LV-6).
  case cooldown(
    remainingSeconds: Int, step: Int, allowanceRemainingMinutes: Int, canRequestPartner: Bool)
  /// LV-5: cooldown done; type a reason of at least `minimumCharacters`.
  case reasonRequired(
    minimumCharacters: Int, allowanceRemainingMinutes: Int, canRequestPartner: Bool)
  /// LV-7: hard shield, "Ask partner" available; `lockedUntil` = end of an active lock period (LV-8).
  case lockedRequestPartner(lockedUntil: Date?)
  /// LV-7 / LV-12: hard shield and no partner; only the lock period's end opens it.
  case lockedNoPartner(lockedUntil: Date?)

  /// Higher = more restrictive; used to pick the winner when a target is in two modules (MO-6).
  public var restrictiveness: Int {
    switch self {
    case .open: 0
    case .pause: 1
    case .reasonRequired: 2
    case .cooldown: 3
    case .dailyLimitReached: 4
    case .lockedRequestPartner: 5
    case .lockedNoPartner: 6
    }
  }

  public var isShielded: Bool {
    if case .open = self { return false }
    return true
  }
}

/// Context for a decision. `now` must be the trusted time (SC-6).
public struct DecisionContext: Sendable {
  public var now: Date
  public var calendar: Calendar
  public var hasPartner: Bool

  public init(now: Date, calendar: Calendar, hasPartner: Bool) {
    self.now = now
    self.calendar = calendar
    self.hasPartner = hasPartner
  }
}

/// Decides what a shielded target shows. Pure: same inputs, same answer.
public enum UnlockEngine {
  /// LV-2 … LV-7, UR-3. `runtime` should already be rolled over to today (`ModuleRuntime.rollOver`).
  public static func decide(module: Module, runtime: ModuleRuntime, context: DecisionContext)
    -> UnlockDecision
  {
    let now = context.now
    guard module.isActive(at: now, calendar: context.calendar) else {
      return .open(until: nil, reason: .notShielded)
    }
    // UR-3: an applied grant opens every level, including Lockdown inside a lock period (brief D5).
    if let grant = runtime.grant, case .active(let until) = grant.state(at: now) {
      return .open(until: until, reason: .partnerGrant)
    }
    let today = runtime.usage
    switch module.level {
    case .nudge:
      if let session = runtime.sessionUntil, now < session {
        return .open(until: session, reason: .nudgeSession)
      }
      let remaining = module.nudge.openCap - today.nudgeOpens
      guard remaining > 0 else { return .dailyLimitReached(canRequestPartner: context.hasPartner) }
      return .pause(seconds: module.nudge.pauseSeconds, opensRemaining: remaining)

    case .commit:
      if let session = runtime.sessionUntil, now < session {
        return .open(until: session, reason: .commitSession)
      }
      let allowanceLeft = runtime.allowanceRemainingMinutes(module: module)
      // UR-1: "Ask partner" is offered once the allowance is used.
      let canAsk = context.hasPartner && allowanceLeft == 0
      let step = today.commitOpens
      if let run = runtime.cooldown, run.step == step {
        let left = run.remainingSeconds(at: now)
        if left == 0 {
          return .reasonRequired(
            minimumCharacters: RuleConstants.commitReasonMinimumCharacters,
            allowanceRemainingMinutes: allowanceLeft, canRequestPartner: canAsk)
        }
        return .cooldown(
          remainingSeconds: left, step: step, allowanceRemainingMinutes: allowanceLeft,
          canRequestPartner: canAsk)
      }
      return .cooldown(
        remainingSeconds: CommitCooldown.cooldown(forOpenIndex: step, settings: module.commit),
        step: step,
        allowanceRemainingMinutes: allowanceLeft, canRequestPartner: canAsk)

    case .lockdown:
      // Sessions from a weaker level earlier today never open a Lockdown target (LV-9: strengthening is immediate).
      let until = module.hasActiveLockPeriod(at: now) ? module.lockPeriod?.end : nil
      return context.hasPartner
        ? .lockedRequestPartner(lockedUntil: until) : .lockedNoPartner(lockedUntil: until)
    }
  }

  /// MO-6: a target in several modules gets the strictest outcome. Ties on level go to the more restrictive
  /// decision, then to slot order. Returns nil for an empty list.
  public static func decide(
    overlapping entries: [(module: Module, runtime: ModuleRuntime)], context: DecisionContext
  ) -> (slot: ModuleSlot, decision: UnlockDecision)? {
    let decided = entries.map { entry in
      (
        slot: entry.module.id, level: entry.module.level,
        decision: decide(module: entry.module, runtime: entry.runtime, context: context)
      )
    }
    let shielding = decided.filter { $0.decision.isShielded }
    let pool = shielding.isEmpty ? decided : shielding
    let best = pool.max { lhs, rhs in
      if lhs.level != rhs.level { return lhs.level < rhs.level }
      if lhs.decision.restrictiveness != rhs.decision.restrictiveness {
        return lhs.decision.restrictiveness < rhs.decision.restrictiveness
      }
      return lhs.slot > rhs.slot
    }
    return best.map { (slot: $0.slot, decision: $0.decision) }
  }
}
