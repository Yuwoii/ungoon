import Foundation

/// Every tunable number of the rules engine, in one place.
///
/// Values come from `04 PRD.md`; nearly all are **Proposed — owner to confirm** there (the brief only fixes the
/// 24 h Lockdown weakening delay and the 1 day … 1 year lock period). Change a number here, then the PRD.
public enum RuleConstants {
  // MARK: Modules (MO-1, MO-4)
  /// MO-1: up to 3 Custom modules (**Proposed**).
  public static let maxCustomModules = 3
  /// MO-4: Custom label length 1–24 characters, on device only.
  public static let customLabelLength = 1...24

  // MARK: Nudge (LV-2, LV-3)
  /// LV-2: pause before the buttons activate, default 8 s (**Proposed**).
  public static let nudgePauseDefaultSeconds = 8
  /// LV-2: allowed pause range 3–30 s (**Proposed**).
  public static let nudgePauseRange = 3...30
  /// LV-2: "Open anyway" lifts the shield for a 10 min session (**Proposed**).
  public static let nudgeSessionMinutes = 10
  /// LV-3: default open cap per local day (**Proposed**).
  public static let nudgeOpenCapDefault = 10
  /// LV-3: allowed open cap range (**Proposed**).
  public static let nudgeOpenCapRange = 1...50

  // MARK: Commit (LV-4, LV-5, LV-6, SC-3)
  /// LV-4: first cooldown of the local day (**Proposed**).
  public static let commitCooldownBaseSeconds = 30
  /// LV-4: cooldown cap (**Proposed**).
  public static let commitCooldownCapSeconds = 15 * 60
  /// LV-4: growth factor per open (doubling, **Proposed**).
  public static let commitCooldownGrowth = 2
  /// Allowed range for a user-set cooldown base (**Proposed — new, not in the PRD**).
  public static let commitCooldownBaseRange = 15...300
  /// Allowed range for a user-set cooldown cap (**Proposed — new, not in the PRD**).
  public static let commitCooldownCapRange = 60...3600
  /// LV-4: leave the shield and come back within 10 min → the remaining cooldown continues; later → restart.
  public static let commitCooldownResumeWindowSeconds = 10 * 60
  /// LV-5: minimum typed-reason length in characters, after trimming whitespace (**Proposed**).
  public static let commitReasonMinimumCharacters = 15
  /// LV-6: an open after the allowance is used grants a 5 min extension (**Proposed**).
  public static let commitExtensionMinutes = 5
  /// Session length of a Commit open while allowance remains: `min(remaining allowance, this)`.
  /// **Proposed — new, not in the PRD** (mirrors the Nudge session).
  public static let commitSessionMaxMinutes = 10
  /// SC-3: allowance 0–480 min (**Proposed**).
  public static let allowanceRangeMinutes = 0...480
  /// SC-3: allowance steps of 5 min (**Proposed**).
  public static let allowanceStepMinutes = 5
  /// SC-3: default allowance (Gaming; used for every Commit module, **Proposed**).
  public static let allowanceDefaultMinutes = 30
  /// SC-5: warn when this many minutes are left (**Proposed**).
  public static let allowanceWarningMinutes = 5

  // MARK: Lockdown (LV-8, LV-11)
  /// LV-8: shortest lock period, in calendar days (brief D5: 1 day).
  public static let lockPeriodMinimumDays = 1
  /// LV-8: longest lock period, in calendar days (brief D5: 1 year; PRD: 365 days).
  public static let lockPeriodMaximumDays = 365
  /// LV-8: sanity bound on a stored period's total length (start → end after any number of extensions), used only
  /// to reject corrupted/forged decoded state. **Proposed — new, not in the PRD.**
  public static let lockPeriodSanityMaximumDays = 10 * 366
  /// LV-8: presets in days (custom end dates allowed in range).
  public static let lockPeriodPresetDays = [1, 7, 30, 90, 365]
  /// LV-8: a new lock period must start within this many seconds before the trusted `now` it is checked at
  /// (the time between building it on screen and saving it). **Proposed — new, not in the PRD.**
  public static let lockPeriodStartToleranceSeconds: TimeInterval = 5 * 60
  /// LV-11 / brief D5: weakening at Lockdown waits 24 h without partner approval.
  public static let lockdownWeakeningDelaySeconds: TimeInterval = 24 * 3600

  // MARK: Days (SC-4, SC-6)
  /// SC-6: a local day lasts at least 20 h of trusted time, so time-zone changes cannot close days faster
  /// (a real day is 23–25 h; flying east shortens it). **Proposed — new, not in the PRD.**
  public static let minimumLocalDaySeconds: TimeInterval = 20 * 3600
  /// ST-1: after a gap, at most this many skipped days are filled in (ST-6 history length).
  public static let maxSkippedDaysFilled = 366

  // MARK: Schedules (SC-1)
  /// SC-1: up to 4 windows per module (**Proposed**).
  public static let maxScheduleWindows = 4

  // MARK: Unlock requests (UR-1 … UR-4)
  /// UR-1: durations a user can ask for and a partner can approve (**Proposed**).
  public static let unlockDurationsMinutes = [5, 15, 30, 60]
  /// UR-1: default requested duration.
  public static let unlockDefaultMinutes = 15
  /// UR-3: an approval time may be at most this far ahead of trusted device time (clock skew). **Proposed — new.**
  public static let unlockApprovalMaxSkewSeconds: TimeInterval = 2 * 60
  /// UR-4: an unanswered request expires after 30 min (**Proposed**).
  public static let unlockRequestExpirySeconds: TimeInterval = 30 * 60
  /// UR-3: an approval not applied within 10 min expires unused (**Proposed**).
  public static let unlockApprovalApplyWindowSeconds: TimeInterval = 10 * 60
  /// UR-4: at most 6 requests in any rolling 24 h across all modules (**Proposed**; matches the backend).
  public static let unlockRequestsPerDay = 6
  /// UR-4: the rolling window `unlockRequestsPerDay` is counted over (24 h, same as the backend).
  public static let unlockRequestWindowSeconds: TimeInterval = 24 * 3600
  /// UR-4: at least 10 min between requests (**Proposed**).
  public static let unlockRequestMinimumGapSeconds: TimeInterval = 10 * 60

  // MARK: Shield → app flow (Improvement Round 1 Step 1; 05 User Flows G2, G11)
  /// G2: a hand-off record older than this is ignored (was S5-Stale, **Proposed**).
  public static let shieldHandoffStaleSeconds: TimeInterval = 10 * 60
  /// G11: shortest re-shield monitor interval. DeviceActivity rejects short intervals (`intervalTooShort`, verified
  /// API); the 15-min figure is **UNVERIFIED** (forum 783153, accessed 2026-12-05).
  public static let reshieldMinimumIntervalSeconds: TimeInterval = 15 * 60

  // MARK: Tamper (TA-3, TA-3a, TA-3b)
  /// TA-3: the silence threshold. **Fixed at 36 h**, not user-changeable (✅ Decided 2026-12-05, owner; brief D6).
  /// The server rejects any other value (CHECK `= 36`, no client grant); the partner sees it as information only.
  public static let heartbeatThresholdHours = 36
  /// TA-3a: the on-phone check-in reminder fires this long after the last successful heartbeat (36 h − 6 h).
  public static let checkInReminderOffsetHours = 30
  /// TA-3b: earliest start of the best-effort background check-in after a foreground. Apple guarantees only
  /// "won't begin sooner" (verified, BGTaskRequest.earliestBeginDate), so copy never promises timing.
  public static let backgroundHeartbeatEarliestHours = 8

  // MARK: Streaks (ST-6)
  /// ST-6: on-device calendar history length.
  public static let streakHistoryDays = 90
}
