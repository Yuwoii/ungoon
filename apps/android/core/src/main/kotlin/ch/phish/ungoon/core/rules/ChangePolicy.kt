package ch.phish.ungoon.core.rules

import java.time.Instant

/** What the user has to go through before an edit applies (LV-9 … LV-12, MO-5, WB-5). */
sealed interface ChangeGate {
    /** LV-9: stricter or the same. */
    data object ApplyNow : ChangeGate

    /** LV-10 at Nudge: the module's pause, then confirm. */
    data class NudgePause(val seconds: Int) : ChangeGate

    /** LV-10 at Commit: the current wait (it counts as an open) and a typed reason. */
    data class CommitWait(val seconds: Int, val reasonMinimumCharacters: Int) : ChangeGate

    /** LV-11 with a partner: ask now, or wait 24 h. */
    data class PartnerApprovalOrDelay(val delayUntil: Instant) : ChangeGate

    /** LV-11 without a partner: wait 24 h. */
    data class DelayOnly(val delayUntil: Instant) : ChangeGate

    data class Rejected(val error: RuleError) : ChangeGate
}

/**
 * The gate for edits (LV-9 … LV-12). The **current** level decides. Checked in this order:
 *
 * 0. another slot → rejected;
 * 1. invalid settings → rejected;
 * 2. a changed lock period (LV-8): while one is active it can only be extended (same start, later end, at most 365
 *    days from now); otherwise a new one has to start now and last 1 to 365 days;
 * 3. Lockdown without a partner and without an active lock period → rejected (LV-12), weakening or not;
 * 4. not a weakening → applies now (LV-9);
 * 5. weakening at Lockdown during a lock period → rejected until it ends (LV-11);
 * 6. weakening at Lockdown → the partner or 24 h (LV-11);
 * 7. weakening at Commit → the current wait and a reason ([ModuleRuntime.completeWeakeningCooldown], LV-10);
 * 8. weakening at Nudge → the pause (LV-10).
 *
 * `now` must be the trusted time (SC-6).
 */
object ChangePolicy {
    fun gate(
        from: Module,
        to: Module,
        hasPartner: Boolean,
        runtime: ModuleRuntime?,
        now: Instant,
        calendar: LocalCalendar,
        targetsRemoved: Int? = null,
        limit: TokenLimit = TokenLimit.none,
    ): ChangeGate {
        val error = identityError(from, to)
            ?: to.validate(limit).errorOrNull
            ?: lockPeriodError(from, to, now, calendar)
            ?: lockdownError(to, hasPartner, now)
        if (error != null) return ChangeGate.Rejected(error)
        if (!ModuleEditClassifier.classify(from, to, targetsRemoved).isWeakening) return ChangeGate.ApplyNow
        return weakeningGate(from, hasPartner, commitOpensToday = runtime?.usage?.commitOpens ?: 0, now)
    }

    /** MO-5: deleting a module has the same gate as switching it off. */
    fun deleteGate(
        module: Module,
        hasPartner: Boolean,
        runtime: ModuleRuntime?,
        now: Instant,
        calendar: LocalCalendar,
    ): ChangeGate = gate(module, module.copy(isEnabled = false), hasPartner, runtime, now, calendar)

    /**
     * PA-5 (owner decision 2026-12-04): unpairing is **always allowed and works at once**, at every level and for both
     * sides. It is no weakening and has no gate; the other person only gets an alert.
     *
     * What it leaves behind (LV-12): Lockdown modules without a lock period keep blocking with nobody to open them.
     * This returns them in slot order, so the unpair screen can say so first.
     */
    fun lockdownSlotsLeftByUnpair(modules: List<Module>, now: Instant): List<ModuleSlot> = modules
        .filter { it.isEnabled && it.level == Level.LOCKDOWN && !it.hasActiveLockPeriod(now) }
        .map { it.id }
        .sorted()

    /** LV-12: Lockdown needs a partner or a lock period, otherwise nothing could ever open it. */
    internal fun lockdownError(module: Module, hasPartner: Boolean, now: Instant): RuleError? {
        val hasNoWayOut = module.level == Level.LOCKDOWN && module.isEnabled && !hasPartner &&
            !module.hasActiveLockPeriod(now)
        return RuleError.LockdownWithoutPartnerNeedsLockPeriod.takeIf { hasNoWayOut }
    }

    private fun identityError(from: Module, to: Module): RuleError? =
        RuleError.ModuleIdentityChanged.takeIf { from.id != to.id }

    private fun lockPeriodError(from: Module, to: Module, now: Instant, calendar: LocalCalendar): RuleError? {
        if (from.lockPeriod == to.lockPeriod) return null
        val active = from.lockPeriod?.takeIf { from.hasActiveLockPeriod(now) }
        val next = to.lockPeriod
        return when {
            // Leaving Lockdown drops the period; rule 5 stops that while it is active.
            next == null ->
                RuleError.LockPeriodCannotBeShortened.takeIf { active != null && to.level == Level.LOCKDOWN }
            active == null -> next.validateNew(now, calendar).errorOrNull
            next.start != active.start -> RuleError.LockPeriodChangeNotAnExtension
            else -> active.extended(next.end, now, calendar).errorOrNull
        }
    }

    private fun weakeningGate(current: Module, hasPartner: Boolean, commitOpensToday: Int, now: Instant): ChangeGate {
        val lockEnd = current.lockPeriod?.end?.takeIf { current.hasActiveLockPeriod(now) }
        val delayUntil = now + RuleConstants.lockdownWeakeningDelay
        return when (current.level) {
            Level.LOCKDOWN -> when {
                lockEnd != null -> ChangeGate.Rejected(RuleError.LockPeriodActive(lockEnd))
                hasPartner -> ChangeGate.PartnerApprovalOrDelay(delayUntil)
                else -> ChangeGate.DelayOnly(delayUntil)
            }
            Level.COMMIT -> ChangeGate.CommitWait(
                seconds = CommitCooldown.cooldown(commitOpensToday, current.commit),
                reasonMinimumCharacters = RuleConstants.COMMIT_REASON_MINIMUM_CHARACTERS,
            )
            Level.NUDGE -> ChangeGate.NudgePause(current.nudge.pauseSeconds)
        }
    }
}
