package ch.phish.ungoon.core.rules

import java.time.Instant

/**
 * Every way a rule can refuse an action. Safe to show (the app maps it to texts) and to log: it names no app or site.
 */
sealed interface RuleError {
    // Lock periods (LV-8, LV-11)
    data object LockPeriodTooShort : RuleError
    data object LockPeriodTooLong : RuleError
    data object LockPeriodCannotBeShortened : RuleError
    data object LockPeriodNotActive : RuleError
    data class LockPeriodActive(val until: Instant) : RuleError

    /** A new lock period must start at the current trusted time (LV-8). */
    data object LockPeriodMustStartNow : RuleError

    /** An extension must keep the start and only move the end later (LV-8). */
    data object LockPeriodChangeNotAnExtension : RuleError

    /** The length is out of bounds altogether (end before start, shorter than a day, longer than ten years). */
    data object InvalidLockPeriod : RuleError

    /** A module's slot cannot be changed by an edit. */
    data object ModuleIdentityChanged : RuleError

    // Level and module validation (LV-12, MO-1, MO-4, SC-1, SC-3, LV-2, LV-3, LV-4)
    data object LockdownWithoutPartnerNeedsLockPeriod : RuleError
    data object InvalidSchedule : RuleError
    data object InvalidAllowance : RuleError
    data object InvalidOpenCap : RuleError
    data object InvalidPause : RuleError
    data object InvalidCooldown : RuleError
    data object InvalidCustomLabel : RuleError
    data object CustomLabelOnPresetModule : RuleError
    data object InvalidDomain : RuleError
    data object TooManyWebFilterDomains : RuleError

    /** How many items are too many, per type. */
    data class TokenLimitExceeded(val excess: Map<TokenType, Int>) : RuleError

    // Opening a target (LV-2 … LV-7)
    data object NotAllowedNow : RuleError
    data object DailyOpenCapReached : RuleError
    data class CooldownNotFinished(val remainingSeconds: Int) : RuleError
    data object CooldownNotStarted : RuleError
    data class ReasonTooShort(val minimum: Int) : RuleError

    // Unlock requests and grants (UR-1 … UR-4)
    data object NoPartner : RuleError
    data object InvalidUnlockDuration : RuleError
    data object UnlockRequestDailyLimitReached : RuleError
    data class UnlockRequestTooSoon(val retryAt: Instant) : RuleError
    data object ApprovalExpiredUnused : RuleError
    data object ApprovalAlreadyApplied : RuleError

    /** UR-3: the approval time is ahead of trusted time by more than the allowed skew. */
    data object ApprovalTimeInFuture : RuleError

    /** UR-3: the grant belongs to another module. */
    data object GrantForOtherModule : RuleError

    // Pending weakening (LV-11)
    data object NoPendingChange : RuleError
    data object NotAWeakening : RuleError

    /** LV-11: the module changed after the weakening was requested, so it no longer applies. */
    data object PendingChangeOutdated : RuleError

    // Payloads (PR-1)
    data object InvalidClientVersion : RuleError
    data object InvalidStreakCount : RuleError

    /** A payload count is outside the range the API accepts. */
    data object InvalidPayloadCount : RuleError

    /** TA-4: `lower_level` needs a strictly weaker `level_to`. */
    data object LevelNotLowered : RuleError
}

internal fun refuse(error: RuleError): Outcome.Refused<RuleError> = Outcome.Refused(error)
