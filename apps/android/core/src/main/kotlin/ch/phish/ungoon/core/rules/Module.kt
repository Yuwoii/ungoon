package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable
import java.time.Instant

/** Nudge settings (LV-2, LV-3). */
@Serializable
data class NudgeSettings(
    /** The pause before the buttons work, 3–30 s. */
    val pauseSeconds: Int = RuleConstants.NUDGE_PAUSE_DEFAULT_SECONDS,
    /** Opens per local day, 1–50. */
    val openCap: Int = RuleConstants.NUDGE_OPEN_CAP_DEFAULT,
)

/** Commit settings (LV-4, SC-3). */
@Serializable
data class CommitSettings(
    /** Daily allowance, 0–480 min in steps of 5. */
    val allowanceMinutes: Int = RuleConstants.ALLOWANCE_DEFAULT_MINUTES,
    /** First wait of the day. */
    val cooldownBaseSeconds: Int = RuleConstants.COMMIT_COOLDOWN_BASE_SECONDS,
    /** Longest wait. */
    val cooldownCapSeconds: Int = RuleConstants.COMMIT_COOLDOWN_CAP_SECONDS,
)

/**
 * One vice (MO-1): targets, schedule, level and its settings, and the lock period.
 *
 * State of this phone only. What is sent is built from the slot, the level and counts alone (PR-1); [toString] leaves
 * out the label, the apps and the sites, so a log line or a crash text cannot carry them either.
 */
@Serializable
data class Module(
    val id: ModuleSlot,
    val isEnabled: Boolean = true,
    val level: Level = id.kind.defaultLevel,
    val schedule: Schedule = Schedule.Always,
    val targets: ShieldTargetSet = ShieldTargetSet.empty,
    val webFilter: WebFilterSetting = WebFilterSetting.off,
    /** Used while the level is Nudge. */
    val nudge: NudgeSettings = NudgeSettings(),
    /** Used while the level is Commit. */
    val commit: CommitSettings = CommitSettings(),
    /** LV-8. An ended period may stay stored; it restricts nothing any more. */
    val lockPeriod: LockPeriod? = null,
    /** MO-4: custom modules only, 1–24 characters, never sent. */
    val customLabel: String? = null,
) {
    val kind: ModuleKind get() = id.kind

    /** A lock period restricts the module at [now] (LV-8). */
    fun hasActiveLockPeriod(now: Instant): Boolean = level == Level.LOCKDOWN && lockPeriod?.isActive(now) == true

    /** The module blocks at [now]: switched on and inside its schedule (SC-1). */
    fun isActive(now: Instant, calendar: LocalCalendar): Boolean = isEnabled && schedule.isActive(now, calendar)

    /**
     * Checks every field (MO-3, MO-4, SC-1, SC-3, LV-2, LV-3, LV-4, WB-4). LV-12 needs the partner and is checked by
     * `ChangePolicy`. [limit] is the platform's cap on targets: none on Android.
     */
    fun validate(limit: TokenLimit = TokenLimit.none): RuleOutcome<Unit> {
        val error = settingsError() ?: labelError() ?: webFilterError() ?: limitError(limit)
        return if (error == null) Outcome.ok else refuse(error)
    }

    private fun settingsError(): RuleError? = when {
        !schedule.isValid -> RuleError.InvalidSchedule
        nudge.pauseSeconds !in RuleConstants.nudgePauseRange -> RuleError.InvalidPause
        nudge.openCap !in RuleConstants.nudgeOpenCapRange -> RuleError.InvalidOpenCap
        commit.allowanceMinutes !in RuleConstants.allowanceRangeMinutes ||
            commit.allowanceMinutes % RuleConstants.ALLOWANCE_STEP_MINUTES != 0 -> RuleError.InvalidAllowance
        commit.cooldownBaseSeconds !in RuleConstants.commitCooldownBaseRange ||
            commit.cooldownCapSeconds !in RuleConstants.commitCooldownCapRange ||
            commit.cooldownCapSeconds < commit.cooldownBaseSeconds -> RuleError.InvalidCooldown
        else -> null
    }

    private fun labelError(): RuleError? = when {
        customLabel == null -> null
        kind != ModuleKind.CUSTOM -> RuleError.CustomLabelOnPresetModule
        customLabel.trimWhitespaceLikeSwift().characterCount !in RuleConstants.customLabelLength ->
            RuleError.InvalidCustomLabel
        else -> null
    }

    private fun webFilterError(): RuleError? = when {
        webFilter.customDomains.any { DomainValidator.normalise(it) != it } -> RuleError.InvalidDomain
        webFilter.customDomains.size > RuleConstants.CUSTOM_DOMAIN_CAP -> RuleError.TooManyWebFilterDomains
        else -> null
    }

    private fun limitError(limit: TokenLimit): RuleError? =
        (limit.status(targets.counts) as? TokenLimitStatus.OverLimit)?.let { RuleError.TokenLimitExceeded(it.excess) }

    override fun toString(): String =
        "Module(id=$id, isEnabled=$isEnabled, level=$level, targets=${targets.counts}, lockPeriod=$lockPeriod)"
}
