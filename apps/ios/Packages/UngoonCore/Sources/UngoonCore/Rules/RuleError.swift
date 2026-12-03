import Foundation

/// Every way a rule can refuse an action. Pure value, safe to show (mapped to String Catalog keys by the app).
public enum RuleError: Error, Sendable, Hashable {
  // Lock periods (LV-8, LV-11)
  case lockPeriodTooShort
  case lockPeriodTooLong
  case lockPeriodCannotBeShortened
  case lockPeriodNotActive
  case lockPeriodActive(until: Date)
  /// A new lock period must start at the current trusted time (LV-8).
  case lockPeriodMustStartNow
  /// An extension must keep the start and only move the end later (LV-8).
  case lockPeriodChangeNotAnExtension
  /// A stored/decoded lock period is out of bounds (end before start, shorter than 1 day, longer than 365 days).
  case invalidLockPeriod
  /// A module's slot (identity) cannot be changed by an edit.
  case moduleIdentityChanged
  // Level / module validation (LV-12, MO-1, MO-4, SC-1, SC-3, LV-2, LV-3, LV-4)
  case lockdownWithoutPartnerNeedsLockPeriod
  case invalidSchedule
  case invalidAllowance
  case invalidOpenCap
  case invalidPause
  case invalidCooldown
  case invalidCustomLabel
  case customLabelOnPresetModule
  case invalidDomain
  case tooManyWebFilterDomains
  case tokenLimitExceeded([TokenType: Int])
  // Opening a target (LV-2 … LV-7)
  case notAllowedNow
  case dailyOpenCapReached
  case cooldownNotFinished(remainingSeconds: Int)
  case cooldownNotStarted
  case reasonTooShort(minimum: Int)
  // Unlock requests and grants (UR-1 … UR-4)
  case noPartner
  case invalidUnlockDuration
  case unlockRequestDailyLimitReached
  case unlockRequestTooSoon(retryAt: Date)
  case approvalExpiredUnused
  case approvalAlreadyApplied
  /// UR-3: the approval time is ahead of trusted time by more than the allowed skew.
  case approvalTimeInFuture
  /// UR-3: the grant belongs to another module.
  case grantForOtherModule
  // Pending weakening (LV-11)
  case noPendingChange
  case notAWeakening
  /// LV-11: the module changed after the weakening was requested, so it no longer applies.
  case pendingChangeOutdated
  // Payloads (PR-1)
  case invalidClientVersion
  case invalidStreakCount
  /// A payload count is outside the range the API accepts.
  case invalidPayloadCount
  /// TA-4: `level_weakened` needs a strictly weaker `level_to`.
  case levelNotLowered
}
