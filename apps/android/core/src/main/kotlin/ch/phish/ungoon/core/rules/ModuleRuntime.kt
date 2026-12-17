package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable
import java.time.Duration
import java.time.Instant

/** One reason why the Commit open is not allowed yet ([ModuleRuntime.commitOpenBlockers]). */
sealed interface CommitOpenBlocker {
    /** No wait runs for today's next open. */
    data object WaitNotStarted : CommitOpenBlocker

    /** The wait is not over; it only counts while the app is in front (LV-4). */
    data class WaitRunning(val remainingSeconds: Int) : CommitOpenBlocker

    /** LV-5: fewer than [minimum] characters after trimming. */
    data class ReasonTooShort(val minimum: Int) : CommitOpenBlocker
}

/** A new day began: the state for today, and every day that closed, oldest first (empty = still the same day). */
data class DayRollover(val runtime: ModuleRuntime, val closed: List<DayUsage>)

/**
 * A module's changing state: today's counts, the running wait, the open session and the partner's approval.
 *
 * Every function takes the trusted time ([TimeReference.trustedNow], SC-6) and returns the new state.
 */
@Serializable
@ConsistentCopyVisibility
data class ModuleRuntime internal constructor(
    val usage: DayUsage,
    /** LV-2, LV-4, LV-6: not blocked until then, after an open. */
    @Serializable(with = InstantSerializer::class) val sessionUntil: Instant? = null,
    /** LV-4: the wait for the next Commit open, once started. */
    val cooldown: CooldownRun? = null,
    /** UR-3. */
    val grant: UnlockGrant? = null,
    /**
     * SC-4, SC-6: the trusted moment [DayUsage.day] ends, fixed when the day began. Null only for state made without
     * a calendar; then it is worked out at the next rollover.
     */
    @Serializable(with = InstantSerializer::class) val dayEndsAt: Instant? = null,
) {
    constructor(day: LocalDay, level: Level, enabled: Boolean = true, dayEndsAt: Instant? = null) :
        this(DayUsage(day, level, enabled), dayEndsAt = dayEndsAt)

    constructor(module: Module, now: Instant, calendar: LocalCalendar) : this(
        day = calendar.day(now),
        level = module.level,
        enabled = module.isEnabled,
        dayEndsAt = calendar.start(calendar.day(now).next()),
    )

    /**
     * Moves the counters to the local day of [now] once the stored day has really ended (SC-4, SC-6, ST-1).
     *
     * - The stored day ends at [dayEndsAt]. A new time zone or a moved clock never closes it early: the day changes
     *   only when trusted time passes that moment **and** the local day is later than the stored one. A day that
     *   starts here lasts at least 20 h.
     * - The ending day is returned exactly once, with its counts. Waits and counts start again; a running session or
     *   approval goes on.
     * - Days on which the app never ran are filled in without events, so they count as clean (or frozen when the
     *   module is off), never as missing.
     */
    fun rollOver(module: Module, now: Instant, calendar: LocalCalendar): DayRollover {
        val today = calendar.day(now)
        val end = dayEndsAt ?: calendar.start(usage.day.next())
        if (today <= usage.day || now < end) return DayRollover(this, emptyList())

        fun emptyDay(day: LocalDay) = DayUsage(day, module.level, module.isEnabled)
        val skipped = generateSequence(usage.day.next()) { it.next() }
            .takeWhile { it < today }
            .take(RuleConstants.MAX_SKIPPED_DAYS_FILLED)
            .map(::emptyDay)
        val began = maxOf(end, calendar.start(today))
        val fresh = copy(
            usage = emptyDay(today),
            cooldown = null,
            dayEndsAt = maxOf(calendar.start(today.next()), began + RuleConstants.minimumLocalDay),
        )
        return DayRollover(fresh, listOf(usage) + skipped)
    }

    /** Keeps today's markers in step with an edit (ST-1, ST-2). */
    fun noteModuleState(module: Module): ModuleRuntime = withUsage {
        copy(
            strictestLevel = maxOf(strictestLevel, module.level),
            wasEnabled = wasEnabled || module.isEnabled,
        )
    }

    /** ST-5: a permission the blocking needs was taken away. */
    fun noteAuthorizationRevoked(): ModuleRuntime = withUsage { copy(authorizationRevoked = true) }

    /** ST-2: an app was open that Lockdown should have blocked. */
    fun noteLockdownBypass(): ModuleRuntime = withUsage { copy(lockdownBypasses = lockdownBypasses + 1) }

    /** SC-3: measured use; the number never goes down within a day. */
    fun recordAllowanceUsed(minutes: Int): ModuleRuntime =
        withUsage { copy(allowanceUsedMinutes = maxOf(allowanceUsedMinutes, minutes)) }

    /** LV-2: "Close". */
    fun recordNudgeClose(): ModuleRuntime = withUsage { copy(nudgeCloses = nudgeCloses + 1) }

    /**
     * LV-2, LV-3: "Open anyway" after the pause: open for 10 min, counts as one open. Reaching the cap marks the day
     * (ST-2). Store the state even when refused: a cap lowered during the day is only noticed here.
     */
    fun recordNudgeOpen(module: Module, now: Instant): Attempt<ModuleRuntime, Unit> {
        if (module.level != Level.NUDGE) return Attempt(this, refuse(RuleError.NotAllowedNow))
        val cap = module.nudge.openCap
        if (usage.nudgeOpens >= cap) {
            return Attempt(withUsage { copy(nudgeCapReached = true) }, refuse(RuleError.DailyOpenCapReached))
        }
        val opens = usage.nudgeOpens + 1
        val opened = copy(
            usage = usage.copy(nudgeOpens = opens, nudgeCapReached = usage.nudgeCapReached || opens >= cap),
            sessionUntil = now + minutes(RuleConstants.NUDGE_SESSION_MINUTES),
        )
        return Attempt(opened, Outcome.ok)
    }

    /** Test builds only: uses up today's Nudge opens without opening anything. */
    fun useAllNudgeOpens(module: Module): ModuleRuntime =
        withUsage { copy(nudgeOpens = maxOf(nudgeOpens, module.nudge.openCap), nudgeCapReached = true) }

    /** LV-4: starts the wait for the next Commit open, or goes on with it. */
    fun startCommitCooldown(module: Module, now: Instant): ModuleRuntime {
        val step = usage.commitOpens
        val run = currentRun?.resume(now) ?: CooldownRun(step, CommitCooldown.cooldown(step, module.commit), now)
        return copy(cooldown = run)
    }

    /** LV-4: the wait screen left the front. */
    fun leaveCommitCooldown(now: Instant): ModuleRuntime = copy(cooldown = cooldown?.leave(now))

    /**
     * LV-4, LV-5, LV-6: open after the wait, with a typed reason.
     *
     * While allowance is left the session lasts `min(allowance left, 10 min)` and those minutes are taken off at once:
     * the open itself is the use, so the allowance is a real limit even where nothing measures use. After that each
     * open is a 5 min **extension**, and the day is no longer clean (ST-2). The reason is the caller's to keep on the
     * phone; no payload has a field for it (PR-2).
     */
    fun completeCommitOpen(module: Module, reason: String, now: Instant): RuleOutcome<ModuleRuntime> {
        passedWaitError(module, reason, now)?.let { return refuse(it) }
        val left = allowanceRemainingMinutes(module)
        val length = if (left > 0) {
            minOf(left, RuleConstants.COMMIT_SESSION_MAX_MINUTES)
        } else {
            RuleConstants.COMMIT_EXTENSION_MINUTES
        }
        val after = usage.copy(
            commitOpens = usage.commitOpens + 1,
            allowanceUsedMinutes = usage.allowanceUsedMinutes + if (left > 0) length else 0,
            commitExtensions = usage.commitExtensions + if (left > 0) 0 else 1,
        )
        return Outcome.Success(copy(usage = after, cooldown = null, sessionUntil = now + minutes(length)))
    }

    /**
     * LV-10: passes the gate for a weakening at Commit. Same wait and reason as an open, and it **counts as an open**
     * (the next wait grows), but nothing opens and no allowance is used.
     */
    fun completeWeakeningCooldown(module: Module, reason: String, now: Instant): RuleOutcome<ModuleRuntime> {
        passedWaitError(module, reason, now)?.let { return refuse(it) }
        return Outcome.Success(copy(usage = usage.copy(commitOpens = usage.commitOpens + 1), cooldown = null))
    }

    /**
     * S6: what still stands between the user and "Open for 10 min", the wait first, then the reason. The reason may be
     * typed while the wait runs, so each is checked on its own.
     */
    fun commitOpenBlockers(reason: String, now: Instant): List<CommitOpenBlocker> = buildList {
        val remaining = currentRun?.remainingSeconds(now)
        if (remaining == null) add(CommitOpenBlocker.WaitNotStarted)
        if (remaining != null && remaining > 0) add(CommitOpenBlocker.WaitRunning(remaining))
        if (!isValidReason(reason)) {
            add(CommitOpenBlocker.ReasonTooShort(RuleConstants.COMMIT_REASON_MINIMUM_CHARACTERS))
        }
    }

    fun canCompleteCommitOpen(reason: String, now: Instant): Boolean = commitOpenBlockers(reason, now).isEmpty()

    /**
     * A reason typed during the wait lives exactly as long as that wait: it is dropped when coming back at [now] would
     * start the wait again, when the [step] was used, or when the day changed.
     */
    fun keepsCommitReasonDraft(step: Int, now: Instant): Boolean {
        val run = currentRun ?: return false
        return run.step == step && !run.restartsOnReturn(now)
    }

    fun allowanceRemainingMinutes(module: Module): Int =
        maxOf(0, module.commit.allowanceMinutes - usage.allowanceUsedMinutes)

    /** UR-3: keeps an approval for [module]; it replaces an older one. */
    fun receiveGrant(grant: UnlockGrant, module: Module): RuleOutcome<ModuleRuntime> =
        if (grant.slot == module.id) Outcome.Success(copy(grant = grant)) else refuse(RuleError.GrantForOtherModule)

    /** UR-3: applies the stored approval now. */
    fun applyGrant(module: Module, now: Instant): RuleOutcome<ModuleRuntime> {
        val current = grant ?: return refuse(RuleError.ApprovalExpiredUnused)
        if (current.slot != module.id) return refuse(RuleError.GrantForOtherModule)
        return current.apply(now).map { applied ->
            copy(grant = applied, usage = usage.copy(approvedUnlocks = usage.approvedUnlocks + 1))
        }
    }

    /** When the block returns, if a session or an applied approval lifts it at [now]. */
    fun exemptUntil(now: Instant): Instant? {
        val session = sessionUntil?.takeIf { now < it }
        val granted = (grant?.state(now) as? UnlockGrant.State.Active)?.until
        return listOfNotNull(session, granted).maxOrNull()
    }

    /** The stored wait, if it is the one for today's next open. */
    internal val currentRun: CooldownRun? get() = cooldown?.takeIf { it.step == usage.commitOpens }

    private fun passedWaitError(module: Module, reason: String, now: Instant): RuleError? {
        if (module.level != Level.COMMIT) return RuleError.NotAllowedNow
        val remaining = currentRun?.remainingSeconds(now) ?: return RuleError.CooldownNotStarted
        return when {
            remaining > 0 -> RuleError.CooldownNotFinished(remaining)
            !isValidReason(reason) -> RuleError.ReasonTooShort(RuleConstants.COMMIT_REASON_MINIMUM_CHARACTERS)
            else -> null
        }
    }

    private inline fun withUsage(change: DayUsage.() -> DayUsage) = copy(usage = usage.change())

    companion object {
        /** LV-5: at least 15 characters after trimming. */
        fun isValidReason(reason: String): Boolean =
            reason.trimWhitespaceLikeSwift().characterCount >= RuleConstants.COMMIT_REASON_MINIMUM_CHARACTERS

        private fun minutes(count: Int) = Duration.ofMinutes(count.toLong())
    }
}
