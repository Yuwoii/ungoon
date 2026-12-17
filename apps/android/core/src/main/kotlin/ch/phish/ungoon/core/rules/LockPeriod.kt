package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable
import java.time.Duration
import java.time.Instant

/**
 * Lockdown lock period (LV-8): 1 day … 1 year, can be extended, never shortened.
 *
 * Bounds are calendar days, so a "1 day" lock across a clock change (23 h or 25 h) is valid. A period out of all
 * bounds cannot exist: stored state that holds one fails to decode (`IllegalArgumentException`), so it cannot bypass
 * [make]. `ChangePolicy` also checks a new period against the trusted time ([validateNew]).
 */
@Serializable
@ConsistentCopyVisibility
data class LockPeriod private constructor(
    @Serializable(with = InstantSerializer::class) val start: Instant,
    @Serializable(with = InstantSerializer::class) val end: Instant,
) {
    init {
        require(isPlausible(start, end)) { "lock period out of bounds (LV-8)" }
    }

    /** Still restricting at [now] (trusted time, SC-6). */
    fun isActive(now: Instant): Boolean = now < end

    /** LV-8: a new period starts now (up to 5 min ago, never later) and ends between 1 and 365 days from now. */
    fun validateNew(now: Instant, calendar: LocalCalendar): RuleOutcome<Unit> {
        val age = Duration.between(start, now)
        if (age.isNegative || age > RuleConstants.lockPeriodStartTolerance) {
            return refuse(RuleError.LockPeriodMustStartNow)
        }
        return checkEnd(end, shortestFrom = start, longestFrom = now, calendar)
    }

    /**
     * LV-8: moves the end to [newEnd], at most 365 days from [now]. Takes effect at once. The same end changes
     * nothing; an earlier one is refused.
     */
    fun extended(newEnd: Instant, now: Instant, calendar: LocalCalendar): RuleOutcome<LockPeriod> = when {
        newEnd < end -> refuse(RuleError.LockPeriodCannotBeShortened)
        newEnd > calendar.plusDays(now, RuleConstants.LOCK_PERIOD_MAXIMUM_DAYS) ->
            refuse(RuleError.LockPeriodTooLong)
        !isPlausible(start, newEnd) -> refuse(RuleError.InvalidLockPeriod)
        else -> Outcome.Success(LockPeriod(start, newEnd))
    }

    companion object {
        /**
         * LV-8: a period from [start] to [end], between 1 and 365 calendar days long. A calendar day can be shorter
         * than any plausible period (22 h where the clocks move by two): that is a refusal, not a crash.
         */
        fun make(start: Instant, end: Instant, calendar: LocalCalendar): RuleOutcome<LockPeriod> {
            val error = checkEnd(end, shortestFrom = start, longestFrom = start, calendar).errorOrNull
                ?: RuleError.InvalidLockPeriod.takeIf { !isPlausible(start, end) }
            return if (error == null) Outcome.Success(LockPeriod(start, end)) else refuse(error)
        }

        /** LV-8: [days] calendar days from [start]. */
        fun make(start: Instant, days: Int, calendar: LocalCalendar): RuleOutcome<LockPeriod> =
            make(start, calendar.plusDays(start, days), calendar)

        private fun checkEnd(
            end: Instant,
            shortestFrom: Instant,
            longestFrom: Instant,
            calendar: LocalCalendar,
        ): RuleOutcome<Unit> = when {
            end < calendar.plusDays(shortestFrom, RuleConstants.LOCK_PERIOD_MINIMUM_DAYS) ->
                refuse(RuleError.LockPeriodTooShort)
            end > calendar.plusDays(longestFrom, RuleConstants.LOCK_PERIOD_MAXIMUM_DAYS) ->
                refuse(RuleError.LockPeriodTooLong)
            else -> Outcome.ok
        }

        /** At least one calendar day (23 h) and at most ten years: catches damaged state, not the LV-8 rule itself. */
        private fun isPlausible(start: Instant, end: Instant): Boolean {
            val length = Duration.between(start, end)
            return length >= Duration.ofDays(RuleConstants.LOCK_PERIOD_MINIMUM_DAYS.toLong()).minusHours(1) &&
                length <= Duration.ofDays(RuleConstants.LOCK_PERIOD_SANITY_MAXIMUM_DAYS.toLong())
        }
    }
}
