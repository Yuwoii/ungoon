import Foundation

/// Nudge settings (LV-2, LV-3).
public struct NudgeSettings: Sendable, Codable, Hashable {
  /// LV-2: pause before "Close" / "Open anyway" activate, 3–30 s.
  public var pauseSeconds: Int
  /// LV-3: opens per local day, 1–50.
  public var openCap: Int

  public init(
    pauseSeconds: Int = RuleConstants.nudgePauseDefaultSeconds,
    openCap: Int = RuleConstants.nudgeOpenCapDefault
  ) {
    self.pauseSeconds = pauseSeconds
    self.openCap = openCap
  }
}

/// Commit settings (LV-4, SC-3).
public struct CommitSettings: Sendable, Codable, Hashable {
  /// SC-3: daily allowance, 0–480 min in 5-min steps.
  public var allowanceMinutes: Int
  /// LV-4: first cooldown of the day.
  public var cooldownBaseSeconds: Int
  /// LV-4: cooldown cap.
  public var cooldownCapSeconds: Int

  public init(
    allowanceMinutes: Int = RuleConstants.allowanceDefaultMinutes,
    cooldownBaseSeconds: Int = RuleConstants.commitCooldownBaseSeconds,
    cooldownCapSeconds: Int = RuleConstants.commitCooldownCapSeconds
  ) {
    self.allowanceMinutes = allowanceMinutes
    self.cooldownBaseSeconds = cooldownBaseSeconds
    self.cooldownCapSeconds = cooldownCapSeconds
  }
}

/// One vice (MO-1): targets, schedule, allowance and level, plus the Lockdown lock period.
///
/// This is **device state**. It may hold the on-device Custom label (MO-4) and web-filter domains (WB-4); outbound
/// payloads are built only from `id` (slot), `level` and counts (PR-1).
public struct Module: Sendable, Codable, Hashable, Identifiable {
  public var id: ModuleSlot
  public var isEnabled: Bool
  public var level: Level
  /// SC-1 / SC-2.
  public var schedule: Schedule
  /// Opaque selection + counts (MO-2, MO-3).
  public var targets: ShieldTargetSet
  /// WB-1 … WB-5.
  public var webFilter: WebFilterSetting
  /// LV-2 / LV-3 (used while `level == .nudge`).
  public var nudge: NudgeSettings
  /// LV-4 / SC-3 (used while `level == .commit`).
  public var commit: CommitSettings
  /// LV-8 (Lockdown only). An ended period may stay stored; it no longer restricts anything.
  public var lockPeriod: LockPeriod?
  /// MO-4: Custom modules only, 1–24 characters, never uploaded.
  public var customLabel: String?

  public var kind: ModuleKind { id.kind }

  public init(
    id: ModuleSlot,
    isEnabled: Bool = true,
    level: Level? = nil,
    schedule: Schedule = .always,
    targets: ShieldTargetSet = .empty,
    webFilter: WebFilterSetting? = nil,
    nudge: NudgeSettings = NudgeSettings(),
    commit: CommitSettings = CommitSettings(),
    lockPeriod: LockPeriod? = nil,
    customLabel: String? = nil
  ) {
    self.id = id
    self.isEnabled = isEnabled
    self.level = level ?? id.kind.defaultLevel
    self.schedule = schedule
    self.targets = targets
    self.webFilter = webFilter ?? WebFilterSetting.defaultSetting(for: id.kind)
    self.nudge = nudge
    self.commit = commit
    self.lockPeriod = lockPeriod
    self.customLabel = customLabel
  }

  /// ON-6: a module pre-set to the brief's suggested level (D5), always-on schedule (SC-2).
  public static func withDefaults(_ slot: ModuleSlot) -> Module { Module(id: slot) }

  /// Whether a lock period restricts the module at `now` (LV-8).
  public func hasActiveLockPeriod(at now: Date) -> Bool {
    level == .lockdown && (lockPeriod?.isActive(at: now) ?? false)
  }

  /// Whether the module shields its targets at `now`: enabled and inside its schedule (SC-1).
  public func isActive(at now: Date, calendar: Calendar) -> Bool {
    isEnabled && schedule.isActive(at: now, calendar: calendar)
  }

  /// Field validation (MO-3, MO-4, SC-1, SC-3, LV-2, LV-3, LV-4, WB-4, PF-13). LV-12 needs the partner state
  /// and is checked by `ChangePolicy`.
  public func validate() throws(RuleError) {
    guard schedule.isValid else { throw .invalidSchedule }
    guard RuleConstants.nudgePauseRange.contains(nudge.pauseSeconds) else { throw .invalidPause }
    guard RuleConstants.nudgeOpenCapRange.contains(nudge.openCap) else { throw .invalidOpenCap }
    guard RuleConstants.allowanceRangeMinutes.contains(commit.allowanceMinutes),
      commit.allowanceMinutes % RuleConstants.allowanceStepMinutes == 0
    else { throw .invalidAllowance }
    guard RuleConstants.commitCooldownBaseRange.contains(commit.cooldownBaseSeconds),
      RuleConstants.commitCooldownCapRange.contains(commit.cooldownCapSeconds),
      commit.cooldownCapSeconds >= commit.cooldownBaseSeconds
    else { throw .invalidCooldown }
    if let label = customLabel {
      guard kind == .custom else { throw .customLabelOnPresetModule }
      let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
      guard RuleConstants.customLabelLength.contains(trimmed.count) else {
        throw .invalidCustomLabel
      }
    }
    for domain in webFilter.customDomains where DomainValidator.normalise(domain) != domain {
      throw .invalidDomain
    }
    guard webFilter.customDomains.count <= WebFilterPlanner.ownSiteCap else {
      throw .tooManyWebFilterDomains
    }
    guard webFilter.screenTimeSites.count <= WebFilterPlanner.customDomainCap,
      webFilter.screenTimeSites.isSubset(of: webFilter.customDomains)
    else { throw .tooManyWebFilterDomains }
    if case .overLimit(let excess) = TokenLimit.status(for: targets.counts) {
      throw .tokenLimitExceeded(excess)
    }
    if let lockPeriod, !lockPeriod.hasPlausibleLength { throw .invalidLockPeriod }
  }
}

/// Lockdown lock period (LV-8): 1 day … 1 year, extendable, never shortenable.
///
/// Bounds are **calendar days** in the injected calendar, so a "1 day" lock across a DST change (23 h or 25 h) is
/// valid. The upper bound for a new period is start + 365 days; for an extension it is `now` + 365 days.
///
/// Decoding (persisted state, App Group, pending-change snapshots) re-checks the length, so a stored value can never
/// bypass `make`. `ChangePolicy` additionally checks a new period against the trusted `now` (`validateNew`).
public struct LockPeriod: Sendable, Codable, Hashable {
  public let start: Date
  public let end: Date

  private init(start: Date, end: Date) {
    self.start = start
    self.end = end
  }

  enum CodingKeys: String, CodingKey { case start, end }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let start = try container.decode(Date.self, forKey: .start)
    let end = try container.decode(Date.self, forKey: .end)
    self.init(start: start, end: end)
    guard hasPlausibleLength else {
      throw DecodingError.dataCorruptedError(
        forKey: .end, in: container, debugDescription: "lock period out of bounds (LV-8)")
    }
  }

  /// Calendar-free sanity check for stored values: at least 1 calendar day (23 h, DST) and at most
  /// `lockPeriodSanityMaximumDays`. Extensions may legitimately make a period longer than 365 days in total (the
  /// end is bounded by `now` + 365 days at each extension, which only `ChangePolicy` can check), so this guards
  /// against corrupted or forged state, not against the LV-8 rule itself.
  public var hasPlausibleLength: Bool {
    let length = end.timeIntervalSince(start)
    let day: TimeInterval = 86_400
    return length >= TimeInterval(RuleConstants.lockPeriodMinimumDays) * day - 3600
      && length <= TimeInterval(RuleConstants.lockPeriodSanityMaximumDays) * day
  }

  /// LV-8: a **new** period (no active one to extend) must start at the trusted `now` (within
  /// `lockPeriodStartToleranceSeconds` before it, never after) and end between now + 1 and now + 365 calendar days.
  public func validateNew(now: Date, calendar: Calendar) throws(RuleError) {
    guard start <= now,
      now.timeIntervalSince(start) <= RuleConstants.lockPeriodStartToleranceSeconds
    else { throw .lockPeriodMustStartNow }
    guard
      let minEnd = calendar.date(
        byAdding: .day, value: RuleConstants.lockPeriodMinimumDays, to: start),
      let maxEnd = calendar.date(
        byAdding: .day, value: RuleConstants.lockPeriodMaximumDays, to: now)
    else { throw .lockPeriodTooShort }
    guard end >= minEnd else { throw .lockPeriodTooShort }
    guard end <= maxEnd else { throw .lockPeriodTooLong }
  }

  /// LV-8: creates a period from `start` to `end`, rejecting anything shorter than 1 day or longer than 365 days.
  public static func make(start: Date, end: Date, calendar: Calendar) throws(RuleError)
    -> LockPeriod
  {
    guard
      let minEnd = calendar.date(
        byAdding: .day, value: RuleConstants.lockPeriodMinimumDays, to: start),
      let maxEnd = calendar.date(
        byAdding: .day, value: RuleConstants.lockPeriodMaximumDays, to: start)
    else { throw .lockPeriodTooShort }
    guard end >= minEnd else { throw .lockPeriodTooShort }
    guard end <= maxEnd else { throw .lockPeriodTooLong }
    return LockPeriod(start: start, end: end)
  }

  /// LV-8 presets: `days` calendar days from `start`.
  public static func make(start: Date, days: Int, calendar: Calendar) throws(RuleError)
    -> LockPeriod
  {
    guard let end = calendar.date(byAdding: .day, value: days, to: start) else {
      throw .lockPeriodTooShort
    }
    return try make(start: start, end: end, calendar: calendar)
  }

  /// LV-8: still restricting at `now` (use `TimeReference.trustedNow`, SC-6).
  public func isActive(at now: Date) -> Bool { now < end }

  /// LV-8: extend to `newEnd` (immediate, a strengthening). Shortening — any `newEnd` before the current end — is
  /// rejected; an equal end is a no-op. The extended end may be at most 365 days after `now`.
  public func extended(to newEnd: Date, now: Date, calendar: Calendar) throws(RuleError)
    -> LockPeriod
  {
    guard newEnd >= end else { throw .lockPeriodCannotBeShortened }
    guard
      let maxEnd = calendar.date(
        byAdding: .day, value: RuleConstants.lockPeriodMaximumDays, to: now),
      newEnd <= maxEnd
    else { throw .lockPeriodTooLong }
    return LockPeriod(start: start, end: newEnd)
  }
}
