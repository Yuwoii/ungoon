import Foundation

/// One module's counters for one local day (SC-4). Device-only.
public struct DayUsage: Sendable, Codable, Hashable {
  public var day: LocalDay
  /// LV-2 / LV-3: "Open anyway" taps.
  public var nudgeOpens = 0
  /// LV-2: "Close" taps (home screen + ST).
  public var nudgeCloses = 0
  /// LV-3 / ST-2: the open cap was reached at some point today.
  public var nudgeCapReached = false
  /// LV-4: completed Commit opens today = index of the next cooldown step.
  public var commitOpens = 0
  /// SC-3: allowance minutes used today (reported by the monitor extension).
  public var allowanceUsedMinutes = 0
  /// LV-6 / ST-2: extensions after the allowance was used.
  public var commitExtensions = 0
  /// ST-2: target opened while Lockdown-shielded without a partner grant (e.g. while authorisation was off).
  public var lockdownBypasses = 0
  /// ST-2: partner grants applied today (clean but assisted).
  public var approvedUnlocks = 0
  /// ST-5: Screen Time authorisation was revoked today.
  public var authorizationRevoked = false
  /// ST-1: the module was enabled at some point today.
  public var wasEnabled: Bool
  /// ST-2: strictest level the module held today ("a level change mid-day → the stricter level's rule").
  public var strictestLevel: Level

  public init(day: LocalDay, level: Level, enabled: Bool) {
    self.day = day
    self.strictestLevel = level
    self.wasEnabled = enabled
  }
}

/// Issue 11 §3: one reason the Commit open is not allowed yet (`ModuleRuntime.commitOpenBlockers`).
public enum CommitOpenBlocker: Sendable, Hashable {
  /// No wait runs for today's next open.
  case waitNotStarted
  /// The wait is not over (it counts only while the app is in front, LV-4).
  case waitRunning(remainingSeconds: Int)
  /// LV-5: under `minimum` characters after trimming.
  case reasonTooShort(minimum: Int)
}

/// A module's mutable runtime state: today's usage, the running cooldown, open sessions and the partner grant.
///
/// Every mutation takes `now` (use `TimeReference.trustedNow`, SC-6) and a `Calendar` in the current time zone.
public struct ModuleRuntime: Sendable, Codable, Hashable {
  public private(set) var usage: DayUsage
  /// LV-2 / LV-4 / LV-6: shield lifted until this time after an open.
  public private(set) var sessionUntil: Date?
  /// LV-4: the cooldown for the next Commit open, if started.
  public private(set) var cooldown: CooldownRun?
  /// UR-3.
  public private(set) var grant: UnlockGrant?
  /// SC-4 / SC-6: trusted instant at which `usage.day` ends, fixed with the calendar in effect when the day began
  /// (nil only for state created without a calendar; then computed at the next rollover).
  public private(set) var dayEndsAt: Date?

  public init(day: LocalDay, level: Level, enabled: Bool = true, dayEndsAt: Date? = nil) {
    self.usage = DayUsage(day: day, level: level, enabled: enabled)
    self.dayEndsAt = dayEndsAt
  }

  public init(module: Module, now: Date, calendar: Calendar) {
    let day = LocalDay(now, calendar: calendar)
    self.init(
      day: day, level: module.level, enabled: module.isEnabled,
      dayEndsAt: day.next(in: calendar).start(in: calendar))
  }

  // MARK: Day rollover (SC-4, SC-6)

  /// Rolls the counters to the local day of `now` once the stored day has really ended, and returns the closed
  /// day's usage followed by one entry per **skipped** day (oldest first; empty when nothing rolled over).
  ///
  /// Rules (SC-4, SC-6, ST-1):
  /// - The stored day ends at `dayEndsAt`, a trusted instant fixed when the day began (local midnight in the
  ///   calendar of that moment; a day opened by a rollover lasts at least 20 h). Changing the time zone or the clock therefore never closes
  ///   a day early; the day only rolls when trusted time passes that instant **and** the current local day is later
  ///   than the stored one (it only ever moves forward).
  /// - The ending day keeps its own counts and is returned exactly once. Cooldown steps and open counts reset with
  ///   the day; a running session or grant does not.
  /// - Days skipped while the app did not run (e.g. a 3-day gap) are filled in with no events, at the module's
  ///   current level and enabled state, so they count as clean (or frozen if the module is off), never as missing.
  @discardableResult
  public mutating func rollOver(module: Module, now: Date, calendar: Calendar) -> [DayUsage] {
    let today = LocalDay(now, calendar: calendar)
    guard today > usage.day else { return [] }
    let end =
      dayEndsAt ?? usage.day.next(in: calendar).start(in: calendar) ?? now
    guard now >= end else { return [] }
    var closed = [usage]
    var day = usage.day.next(in: calendar)
    while day < today, closed.count <= RuleConstants.maxSkippedDaysFilled {
      closed.append(DayUsage(day: day, level: module.level, enabled: module.isEnabled))
      let next = day.next(in: calendar)
      guard next > day else { break }
      day = next
    }
    usage = DayUsage(day: today, level: module.level, enabled: module.isEnabled)
    // The new day began at the later of the old day's end and today's local midnight; it lasts at least 20 h.
    let began = max(end, today.start(in: calendar) ?? end)
    let midnight = today.next(in: calendar).start(in: calendar) ?? now
    dayEndsAt = max(midnight, began.addingTimeInterval(RuleConstants.minimumLocalDaySeconds))
    cooldown = nil
    return closed
  }

  /// Keep the per-day level/enabled markers in step with edits (ST-1, ST-2).
  public mutating func noteModuleState(_ module: Module) {
    usage.strictestLevel = max(usage.strictestLevel, module.level)
    usage.wasEnabled = usage.wasEnabled || module.isEnabled
  }

  // MARK: Events

  /// ST-5: authorisation revoked.
  public mutating func noteAuthorizationRevoked() { usage.authorizationRevoked = true }

  /// ST-2: a target was opened while it should have been Lockdown-shielded (detected via self-check/monitor).
  public mutating func noteLockdownBypass() { usage.lockdownBypasses += 1 }

  /// SC-3: allowance minutes used (monitor threshold events); the value never goes down within a day.
  public mutating func recordAllowanceUsed(minutes: Int) {
    usage.allowanceUsedMinutes = max(usage.allowanceUsedMinutes, minutes)
  }

  /// LV-2: "Close".
  public mutating func recordNudgeClose() { usage.nudgeCloses += 1 }

  /// LV-2 / LV-3: "Open anyway" after the pause. Lifts the shield for a 10-min session and counts one open.
  /// Fails if the cap is already used. Reaching the cap with this open marks the day (ST-2).
  public mutating func recordNudgeOpen(module: Module, now: Date) throws(RuleError) {
    guard module.level == .nudge else { throw .notAllowedNow }
    guard usage.nudgeOpens < module.nudge.openCap else {
      usage.nudgeCapReached = true
      throw .dailyOpenCapReached
    }
    usage.nudgeOpens += 1
    if usage.nudgeOpens >= module.nudge.openCap { usage.nudgeCapReached = true }
    sessionUntil = now.addingTimeInterval(TimeInterval(RuleConstants.nudgeSessionMinutes) * 60)
  }

  /// TestFlight debug row "Opens left today = 0" (Improvement Round 1, shared conventions): marks today's Nudge
  /// opens as used up without opening anything (no session). Only for owner testing builds; the row is removed
  /// before the first App Store build.
  public mutating func useAllNudgeOpens(module: Module) {
    usage.nudgeOpens = max(usage.nudgeOpens, module.nudge.openCap)
    usage.nudgeCapReached = true
  }

  /// LV-4: start (or resume) the cooldown for the next Commit open.
  public mutating func startCommitCooldown(module: Module, now: Date) {
    let step = usage.commitOpens
    if var run = cooldown, run.step == step {
      run.resume(at: now)
      cooldown = run
      return
    }
    cooldown = CooldownRun(
      step: step, duration: CommitCooldown.cooldown(forOpenIndex: step, settings: module.commit),
      startedAt: now)
  }

  /// LV-4: the user left the cooldown screen.
  public mutating func leaveCommitCooldown(now: Date) { cooldown?.leave(at: now) }

  /// LV-4 + LV-5 + LV-6: open after the cooldown with a typed reason (≥ 15 characters after trimming).
  ///
  /// While allowance remains, the session lasts `min(remaining allowance, 10 min)` and those minutes are taken
  /// from today's allowance at once (SC-3: the open itself is the use, so the allowance is a real limit even where
  /// nothing measures use; the monitor extension can only raise the figure, see `recordAllowanceUsed`). Once the
  /// allowance is used, the open is an **extension** of 5 min and the day is no longer clean (ST-2). The reason
  /// itself is the caller's to store on device; it is never part of any payload (PR-2).
  public mutating func completeCommitOpen(module: Module, reason: String, now: Date)
    throws(RuleError)
  {
    guard module.level == .commit else { throw .notAllowedNow }
    guard let run = cooldown, run.step == usage.commitOpens else { throw .cooldownNotStarted }
    let remaining = run.remainingSeconds(at: now)
    guard remaining == 0 else { throw .cooldownNotFinished(remainingSeconds: remaining) }
    guard Self.isValidReason(reason) else {
      throw .reasonTooShort(minimum: RuleConstants.commitReasonMinimumCharacters)
    }
    let left = allowanceRemainingMinutes(module: module)
    let minutes: Int
    if left > 0 {
      minutes = min(left, RuleConstants.commitSessionMaxMinutes)
      usage.allowanceUsedMinutes += minutes
    } else {
      minutes = RuleConstants.commitExtensionMinutes
      usage.commitExtensions += 1
    }
    usage.commitOpens += 1
    cooldown = nil
    sessionUntil = now.addingTimeInterval(TimeInterval(minutes) * 60)
  }

  /// LV-10: passing the Commit weakening gate. Same cooldown run and reason rules as an open (start it with
  /// `startCommitCooldown`), and it **counts as an open** (the next cooldown step grows), but it never lifts the
  /// shield (no session, no allowance use).
  public mutating func completeWeakeningCooldown(module: Module, reason: String, now: Date)
    throws(RuleError)
  {
    guard module.level == .commit else { throw .notAllowedNow }
    guard let run = cooldown, run.step == usage.commitOpens else { throw .cooldownNotStarted }
    let remaining = run.remainingSeconds(at: now)
    guard remaining == 0 else { throw .cooldownNotFinished(remainingSeconds: remaining) }
    guard Self.isValidReason(reason) else {
      throw .reasonTooShort(minimum: RuleConstants.commitReasonMinimumCharacters)
    }
    usage.commitOpens += 1
    cooldown = nil
  }

  /// Issue 11 §3 (S6): what still stands between the user and "Open for 10 min". The reason may be typed while the
  /// wait runs, so both conditions are checked on their own; the open is allowed only when the list is empty.
  /// Order: the wait first, then the reason.
  public func commitOpenBlockers(reason: String, now: Date) -> [CommitOpenBlocker] {
    var blockers: [CommitOpenBlocker] = []
    if let run = cooldown, run.step == usage.commitOpens {
      let remaining = run.remainingSeconds(at: now)
      if remaining > 0 { blockers.append(.waitRunning(remainingSeconds: remaining)) }
    } else {
      blockers.append(.waitNotStarted)
    }
    if !Self.isValidReason(reason) {
      blockers.append(.reasonTooShort(minimum: RuleConstants.commitReasonMinimumCharacters))
    }
    return blockers
  }

  /// Issue 11 §3: the open button is enabled only when the wait has ended **and** the reason is long enough.
  public func canCompleteCommitOpen(reason: String, now: Date) -> Bool {
    commitOpenBlockers(reason: reason, now: now).isEmpty
  }

  /// Issue 11 §3: a reason typed during the wait is kept exactly as long as the wait itself is: it belongs to the
  /// cooldown run of `step`, and it is dropped when coming back at `now` would restart that run (away for more than
  /// 10 min), when the step was used (an open, a passed weakening gate) or when the day rolled over.
  public func keepsCommitReasonDraft(forStep step: Int, at now: Date) -> Bool {
    guard step == usage.commitOpens, let run = cooldown, run.step == step else { return false }
    return !run.restartsOnReturn(at: now)
  }

  /// LV-5: a reason counts when it has at least 15 characters after trimming whitespace.
  public static func isValidReason(_ reason: String) -> Bool {
    reason.trimmingCharacters(in: .whitespacesAndNewlines).count
      >= RuleConstants.commitReasonMinimumCharacters
  }

  public func allowanceRemainingMinutes(module: Module) -> Int {
    max(0, module.commit.allowanceMinutes - usage.allowanceUsedMinutes)
  }

  /// UR-3: store an approval for `module` (replaces any older grant for this module).
  public mutating func receiveGrant(_ grant: UnlockGrant, for module: Module) throws(RuleError) {
    guard grant.slot == module.id else { throw .grantForOtherModule }
    self.grant = grant
  }

  /// UR-3: apply the stored approval for `module` now.
  public mutating func applyGrant(module: Module, now: Date) throws(RuleError) {
    guard var current = grant else { throw .approvalExpiredUnused }
    guard current.slot == module.id else { throw .grantForOtherModule }
    try current.apply(at: now)
    grant = current
    usage.approvedUnlocks += 1
  }

  /// The shield is lifted at `now` by a session or an applied grant.
  public func exemptUntil(at now: Date) -> Date? {
    var until: Date?
    if let session = sessionUntil, now < session { until = session }
    if let grant, case .active(let end) = grant.state(at: now) { until = max(until ?? end, end) }
    return until
  }
}
