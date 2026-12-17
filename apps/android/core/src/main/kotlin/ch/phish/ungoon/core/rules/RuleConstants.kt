package ch.phish.ungoon.core.rules

import java.time.Duration

/**
 * Every tunable number of the rules, copied unchanged from Swift's `RuleConstants` (values from the PRD). Change a
 * number in both, then in the PRD. iPhone-only numbers (shield hand-off, DeviceActivity monitor, background task) are
 * left out.
 */
object RuleConstants {
    // Modules (MO-1, MO-4)
    const val MAX_CUSTOM_MODULES = 3

    /** Characters as a person counts them; the label stays on the phone. */
    val customLabelLength = 1..24

    // Nudge (LV-2, LV-3)
    const val NUDGE_PAUSE_DEFAULT_SECONDS = 8
    val nudgePauseRange = 3..30
    const val NUDGE_SESSION_MINUTES = 10
    const val NUDGE_OPEN_CAP_DEFAULT = 10
    val nudgeOpenCapRange = 1..50

    // Commit (LV-4, LV-5, LV-6, SC-3)
    const val COMMIT_COOLDOWN_BASE_SECONDS = 30
    const val COMMIT_COOLDOWN_CAP_SECONDS = 15 * 60

    /** LV-4: the wait doubles with every open. */
    const val COMMIT_COOLDOWN_GROWTH = 2
    val commitCooldownBaseRange = 15..300
    val commitCooldownCapRange = 60..3600

    /** LV-4: back within 10 min → the rest of the wait continues; later → it starts again. */
    val commitCooldownResumeWindow: Duration = Duration.ofMinutes(10)
    const val COMMIT_REASON_MINIMUM_CHARACTERS = 15

    /** LV-6: an open after the allowance is used. */
    const val COMMIT_EXTENSION_MINUTES = 5

    /** An open while allowance remains lasts `min(allowance left, this)`. */
    const val COMMIT_SESSION_MAX_MINUTES = 10
    val allowanceRangeMinutes = 0..480
    const val ALLOWANCE_STEP_MINUTES = 5
    const val ALLOWANCE_DEFAULT_MINUTES = 30

    /** SC-5: warn when this many minutes are left. */
    const val ALLOWANCE_WARNING_MINUTES = 5

    // Lockdown (LV-8, LV-11), lock periods in calendar days
    const val LOCK_PERIOD_MINIMUM_DAYS = 1
    const val LOCK_PERIOD_MAXIMUM_DAYS = 365

    /** Bound on a stored period's total length after any number of extensions; only catches damaged state. */
    const val LOCK_PERIOD_SANITY_MAXIMUM_DAYS = 10 * 366
    val lockPeriodPresetDays = listOf(1, 7, 30, 90, 365)

    /** LV-8: time between building a lock period on screen and saving it. */
    val lockPeriodStartTolerance: Duration = Duration.ofMinutes(5)

    /** LV-11 / brief D5: weakening at Lockdown waits 24 h without the partner's approval. */
    val lockdownWeakeningDelay: Duration = Duration.ofHours(24)

    // Days (SC-4, SC-6)

    /** SC-6: a local day lasts at least this long in trusted time, so time-zone changes cannot close days faster. */
    val minimumLocalDay: Duration = Duration.ofHours(20)

    /** ST-1: at most this many skipped days are filled in after a gap. */
    const val MAX_SKIPPED_DAYS_FILLED = 366

    // Schedules (SC-1)
    const val MAX_SCHEDULE_WINDOWS = 4

    // Own sites (WB-4)
    /** Across all modules; also the most one module can hold. */
    const val CUSTOM_DOMAIN_CAP = 10

    // Unlock requests (UR-1 … UR-4)
    val unlockDurationsMinutes = listOf(5, 15, 30, 60)
    const val UNLOCK_DEFAULT_MINUTES = 15

    /** UR-3: an approval time may be at most this far ahead of trusted time. */
    val unlockApprovalMaxSkew: Duration = Duration.ofMinutes(2)
    val unlockRequestExpiry: Duration = Duration.ofMinutes(30)

    /** UR-3: an approval not applied within this time expires unused. */
    val unlockApprovalApplyWindow: Duration = Duration.ofMinutes(10)

    /** UR-4: requests in any rolling [unlockRequestWindow], across all modules and both kinds (same as the server). */
    const val UNLOCK_REQUESTS_PER_DAY = 6
    val unlockRequestWindow: Duration = Duration.ofHours(24)

    /** UR-4: between two **unlock** requests. */
    val unlockRequestMinimumGap: Duration = Duration.ofMinutes(10)

    // Check-in (TA-3, TA-3a)

    /** TA-3: fixed at 36 h, not a setting (owner decision 2026-12-05). The server rejects any other value. */
    const val HEARTBEAT_THRESHOLD_HOURS = 36

    /** TA-3a: the reminder on the phone, this long after the last successful heartbeat. */
    const val CHECK_IN_REMINDER_OFFSET_HOURS = 30

    /** TA-3b: earliest start of the background check-in after the app was in front. */
    const val BACKGROUND_HEARTBEAT_EARLIEST_HOURS = 8

    // Streaks (ST-6)
    const val STREAK_HISTORY_DAYS = 90
}
