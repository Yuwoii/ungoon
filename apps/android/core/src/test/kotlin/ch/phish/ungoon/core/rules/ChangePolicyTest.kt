package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.seconds
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

private val friday = TS.window(setOf(Weekday.FRIDAY), 0, 600)

private fun Module.commit(change: CommitSettings.() -> CommitSettings) = copy(commit = commit.change())

private fun Module.sites(vararg sites: String) = copy(webFilter = webFilter.copy(customDomains = sites.toSet()))

private fun rejected(error: RuleError) = ChangeGate.Rejected(error)

private fun gate(
    current: Module,
    proposed: Module,
    partner: Boolean = true,
    opens: Int = 0,
    removed: Int? = 0,
    now: Instant = TS.now,
): ChangeGate {
    val fresh = TS.runtime(current)
    val runtime = fresh.copy(usage = fresh.usage.copy(commitOpens = opens))
    return ChangePolicy.gate(current, proposed, partner, runtime, now, TS.cal, targetsRemoved = removed)
}

private fun deleteGate(module: Module) = ChangePolicy.deleteGate(module, hasPartner = true, null, TS.now, TS.cal)

/** LV-9, LV-10: what counts as a weakening. Twin of the first part of Swift `ChangePolicyTests`. */
class ModuleEditClassifierTest {
    private val gaming = TS.module(ModuleSlot.GAMING)

    private fun weakenings(from: Module, to: Module, removed: Int? = null) =
        ModuleEditClassifier.classify(from, to, removed).weakenings

    @Test
    fun classifiesWeakenings() {
        val before = gaming.sites("games.example")
        val edits = mapOf(
            before.copy(level = Level.NUDGE) to WeakeningReason.LOWER_LEVEL,
            before.copy(isEnabled = false) to WeakeningReason.DISABLE_MODULE,
            before.copy(targets = TS.targets(apps = 2)) to WeakeningReason.REMOVE_TARGETS,
            before.commit { copy(allowanceMinutes = 60) } to WeakeningReason.RAISE_ALLOWANCE,
            before.commit { copy(cooldownBaseSeconds = 15) } to WeakeningReason.SHORTEN_COOLDOWN,
            before.commit { copy(cooldownCapSeconds = 300) } to WeakeningReason.SHORTEN_COOLDOWN,
            before.copy(schedule = friday) to WeakeningReason.NARROW_SCHEDULE,
            before.sites() to WeakeningReason.REMOVE_CUSTOM_DOMAIN,
        )
        assertEquals(8, edits.size)
        for ((after, reason) in edits) assertEquals(listOf(reason), weakenings(before, after))
    }

    @Test
    fun nudgeSpecificWeakenings() {
        val before = TS.module(ModuleSlot.SOCIAL)
        val cap = before.copy(nudge = NudgeSettings(openCap = 20))
        assertEquals(listOf(WeakeningReason.RAISE_OPEN_CAP), weakenings(before, cap))
        val pause = before.copy(nudge = NudgeSettings(pauseSeconds = 3))
        assertEquals(listOf(WeakeningReason.SHORTEN_PAUSE), weakenings(before, pause))
    }

    @Test
    fun webFilterOffIsWeakening() {
        val off = TS.module(ModuleSlot.PORN)
        val adult = off.copy(webFilter = WebFilterSetting(adultFilter = true))
        val gambling = off.copy(webFilter = WebFilterSetting(gamblingList = true))
        for (before in listOf(adult, gambling)) {
            assertEquals(listOf(WeakeningReason.WEB_FILTER_OFF), weakenings(before, off))
        }
    }

    @Test
    fun strengtheningsAreNotWeakenings() {
        val stricter = gaming.copy(level = Level.LOCKDOWN).commit { copy(allowanceMinutes = 10) }.sites("new.example")
        val result = ModuleEditClassifier.classify(gaming, stricter, targetsRemoved = 0)
        assertFalse(result.isWeakening)
        assertTrue(result.strengthens)
    }

    @Test
    fun addingTargetsNeedsZeroRemovedHint() {
        val after = gaming.copy(targets = TS.targets(apps = 5, tag = 2))
        assertTrue(weakenings(gaming, after, removed = 0).isEmpty())
        // Unknown number of removed apps: to be safe, a weakening.
        assertFalse(weakenings(gaming, after, removed = null).isEmpty())
        // A swap: same counts, one removed.
        val swapped = gaming.copy(targets = TS.targets(tag = 9))
        assertEquals(listOf(WeakeningReason.REMOVE_TARGETS), weakenings(gaming, swapped, removed = 1))
        // Counts fell although the hint says nothing was removed: still a weakening.
        assertFalse(weakenings(gaming, gaming.copy(targets = TS.targets(apps = 1)), removed = 0).isEmpty())
    }

    @Test
    fun build8_changedSelectionWithUnknownRemovedCountIsRemoveTargets() {
        val before = TS.module(ModuleSlot.PORN)
        val after = before.copy(targets = TS.targets(apps = 5, tag = 2))
        val result = ModuleEditClassifier.classify(before, after, targetsRemoved = null)
        assertEquals(listOf(WeakeningReason.REMOVE_TARGETS), result.weakenings)
        assertTrue(result.isWeakening)
        // The default argument is the same safe null.
        assertEquals(result, ModuleEditClassifier.classify(before, after))
    }

    @Test
    fun build8_zeroRemovedWithTargetsAddedIsNotAWeakening() {
        val before = TS.module(ModuleSlot.PORN)
        val after = before.copy(targets = TS.targets(apps = 5, categories = 2, web = 1, tag = 2))
        val result = ModuleEditClassifier.classify(before, after, targetsRemoved = 0)
        assertEquals(emptyList<WeakeningReason>(), result.weakenings)
        assertTrue(result.strengthens)
    }

    @Test
    fun renamingCustomLabelIsNeutral() {
        val before = TS.module(ModuleSlot.CUSTOM_1).copy(customLabel = "Reddit")
        assertTrue(ModuleEditClassifier.classify(before, before.copy(customLabel = "News")).isNeutral)
    }

    @Test
    fun inactiveLevelSettingsAreStillWeakenings() {
        val current = TS.module(ModuleSlot.GAMBLING) // Lockdown with a partner
        val allowance = current.commit { copy(allowanceMinutes = 480, cooldownBaseSeconds = 15) }
        assertEquals(ChangeGate.PartnerApprovalOrDelay(TS.now + 24.hours), gate(current, allowance))
        val prepared = listOf(WeakeningReason.RAISE_ALLOWANCE, WeakeningReason.SHORTEN_COOLDOWN)
        assertEquals(prepared, weakenings(current, allowance))
        assertEquals(
            listOf(WeakeningReason.LOWER_LEVEL) + prepared,
            weakenings(current, allowance.copy(level = Level.COMMIT)),
        )
        val nudge = gaming.copy(nudge = NudgeSettings(pauseSeconds = 3, openCap = 50))
        assertEquals(
            listOf(WeakeningReason.RAISE_OPEN_CAP, WeakeningReason.SHORTEN_PAUSE),
            weakenings(gaming, nudge),
        )
    }

    /** Android only: package names are readable, so the removed count can be worked out instead of guessed. */
    @Test
    fun removedAppsAreCountedFromThePackages() {
        val old = ShieldTargetSet(setOf("com.example.a", "com.example.b"))
        val swapped = ShieldTargetSet(setOf("com.example.b", "com.example.c", "com.example.d"))
        assertEquals(1, swapped.removedSince(old))
        assertEquals(0, ShieldTargetSet(old.packages + "com.example.c").removedSince(old))
    }
}

/** LV-9 … LV-12 gates, MO-5, WB-5, PA-5. Twin of the second part of Swift `ChangePolicyTests`. */
class ChangePolicyTest {
    private val social = TS.module(ModuleSlot.SOCIAL)
    private val gambling = TS.module(ModuleSlot.GAMBLING)
    private val porn = TS.module(ModuleSlot.PORN)
    private val openPorn = TS.module(ModuleSlot.PORN, Level.COMMIT)
    private val needsLock = rejected(RuleError.LockdownWithoutPartnerNeedsLockPeriod)

    @Test
    fun strengtheningAppliesNow() {
        val nudge = TS.module(ModuleSlot.SOCIAL, Level.NUDGE)
        assertEquals(ChangeGate.ApplyNow, gate(nudge, nudge.copy(level = Level.COMMIT), partner = false))
        val commit = TS.module(ModuleSlot.SOCIAL, Level.COMMIT)
        val locked = commit.copy(level = Level.LOCKDOWN, lockPeriod = TS.lock(days = 1))
        assertEquals(ChangeGate.ApplyNow, gate(commit, locked, partner = false))
    }

    @Test
    fun nudgeWeakeningNeedsPause() {
        val proposed = social.copy(nudge = NudgeSettings(openCap = 30))
        assertEquals(ChangeGate.NudgePause(8), gate(social, proposed))
    }

    @Test
    fun commitWeakeningNeedsCurrentCooldownAndReason() {
        val current = TS.module(ModuleSlot.GAMING)
        for ((opens, seconds) in mapOf(0 to 30, 1 to 60, 5 to 900, 9 to 900)) {
            val result = gate(current, current.copy(level = Level.NUDGE), opens = opens)
            assertEquals(ChangeGate.CommitWait(seconds, 15), result)
        }
    }

    @Test
    fun lockdownWeakeningWithPartnerOffersApprovalOrDelay() {
        assertEquals(
            ChangeGate.PartnerApprovalOrDelay(TS.now + 24.hours),
            gate(gambling, gambling.copy(level = Level.COMMIT)),
        )
    }

    @Test
    fun lockdownWeakeningWithoutPartnerIsDelayOnlyAfterLockEnds() {
        val lock = TS.lock(days = 1)
        val current = gambling.copy(lockPeriod = lock)
        val afterLock = lock.end + 60.seconds
        assertEquals(
            ChangeGate.DelayOnly(afterLock + 24.hours),
            gate(current, current.copy(level = Level.COMMIT), partner = false, now = afterLock),
        )
    }

    @Test
    fun activeLockPeriodBlocksEveryWeakening() {
        val lock = TS.lock(days = 30)
        val current = porn.copy(lockPeriod = lock, webFilter = WebFilterSetting(adultFilter = true))
        val blocked = rejected(RuleError.LockPeriodActive(lock.end))
        val edits = listOf(
            current.copy(level = Level.NUDGE),
            current.copy(isEnabled = false),
            current.copy(targets = TS.targets(apps = 2)),
            current.copy(schedule = friday),
            current.copy(webFilter = WebFilterSetting.off),
        )
        for (proposed in edits) {
            for (partner in listOf(true, false)) {
                assertEquals(blocked, gate(current, proposed, partner = partner, removed = null))
            }
        }
        assertEquals(blocked, deleteGate(current))
    }

    @Test
    fun activeLockPeriodCannotBeShortenedOrRemoved() {
        val lock = TS.lock(days = 30)
        val current = porn.copy(lockPeriod = lock)
        val shortened = rejected(RuleError.LockPeriodCannotBeShortened)
        assertEquals(shortened, gate(current, current.copy(lockPeriod = TS.lock(days = 7))))
        assertEquals(shortened, gate(current, current.copy(lockPeriod = null)))
        val extended = lock.extended(lock.end + 240.hours, TS.now, TS.cal).value
        assertEquals(ChangeGate.ApplyNow, gate(current, current.copy(lockPeriod = extended)))
        val more = current.copy(targets = TS.targets(apps = 10, tag = 3))
        assertEquals(ChangeGate.ApplyNow, gate(current, more))
    }

    @Test
    fun lockdownWithoutPartnerNeedsLockPeriod() {
        val proposed = social.copy(level = Level.LOCKDOWN)
        assertEquals(needsLock, gate(social, proposed, partner = false))
        assertEquals(ChangeGate.ApplyNow, gate(social, proposed, partner = true))
        val withLock = proposed.copy(lockPeriod = TS.lock(days = 7))
        assertEquals(ChangeGate.ApplyNow, gate(social, withLock, partner = false))
    }

    @Test
    fun expiredLockWithoutPartnerRequiresNewPeriodOnNextEdit() {
        val lock = TS.lock(days = 1)
        val current = gambling.copy(lockPeriod = lock)
        val proposed = current.copy(targets = TS.targets(apps = 9, tag = 4))
        assertEquals(needsLock, gate(current, proposed, partner = false, now = lock.end + 1.seconds))
    }

    @Test
    fun invalidProposalRejected() {
        val proposed = social.copy(nudge = NudgeSettings(pauseSeconds = 99))
        assertEquals(rejected(RuleError.InvalidPause), gate(social, proposed))
    }

    @Test
    fun deleteIsAWeakeningOfTheCurrentLevel() {
        assertEquals(ChangeGate.NudgePause(8), deleteGate(social))
        assertEquals(ChangeGate.PartnerApprovalOrDelay(TS.now + 24.hours), deleteGate(gambling))
    }

    /** PA-5 (owner decision 2026-12-04): unpairing has no gate; the rule only says what it leaves behind. */
    @Test
    fun unpairLeavesLockdownModulesThatNeedALockPeriod() {
        fun left(vararg modules: Module, now: Instant = TS.now) =
            ChangePolicy.lockdownSlotsLeftByUnpair(modules.toList(), now)
        assertEquals(emptyList<ModuleSlot>(), left(social, TS.module(ModuleSlot.GAMING)))
        val lock = TS.lock(days = 7)
        val locked = gambling.copy(lockPeriod = lock)
        val disabled = TS.module(ModuleSlot.CUSTOM_1, Level.LOCKDOWN).copy(isEnabled = false)
        assertEquals(
            listOf(ModuleSlot.SOCIAL, ModuleSlot.PORN),
            left(porn, locked, disabled, social.copy(level = Level.LOCKDOWN)),
        )
        // A lock period that has ended no longer covers the module.
        assertEquals(listOf(ModuleSlot.GAMBLING), left(locked, now = lock.end + 1.seconds))
    }

    /** After unpairing, a Lockdown module is not easier to leave. */
    @Test
    fun partnerlessLockdownAfterUnpairStaysProtective() {
        val more = porn.copy(targets = TS.targets(apps = 9, tag = 4))
        assertEquals(needsLock, gate(porn, more, partner = false))
        assertEquals(
            ChangeGate.DelayOnly(TS.now + 24.hours),
            gate(porn, porn.copy(level = Level.COMMIT), partner = false),
        )
        val withLock = porn.copy(lockPeriod = TS.lock(days = 7))
        assertEquals(ChangeGate.ApplyNow, gate(porn, withLock, partner = false))
    }

    // Review regressions: identity and lock bounds

    @Test
    fun changingModuleIdentityIsRejected() {
        val current = TS.module(ModuleSlot.GAMING)
        assertEquals(
            rejected(RuleError.ModuleIdentityChanged),
            gate(current, current.copy(id = ModuleSlot.CUSTOM_1)),
        )
    }

    @Test
    fun backdatedNewLockPeriodIsRejected() {
        val lock = LockPeriod.make(TS.now - 24.hours + 1.seconds, TS.now + 1.seconds, TS.cal).value
        val proposed = openPorn.copy(level = Level.LOCKDOWN, lockPeriod = lock)
        assertEquals(rejected(RuleError.LockPeriodMustStartNow), gate(openPorn, proposed, partner = false))
    }

    @Test
    fun futureStartLockPeriodCannotReplaceAnActiveOne() {
        val current = porn.copy(lockPeriod = TS.lock(days = 7))
        val farAway = LockPeriod.make(TS.now + (24 * 3650).hours, 365, TS.cal).value
        assertEquals(
            rejected(RuleError.LockPeriodChangeNotAnExtension),
            gate(current, current.copy(lockPeriod = farAway), partner = false),
        )
        // A new lock that starts in the future is refused too.
        val soon = LockPeriod.make(TS.now + 48.hours, 7, TS.cal).value
        val future = openPorn.copy(level = Level.LOCKDOWN, lockPeriod = soon)
        assertEquals(rejected(RuleError.LockPeriodMustStartNow), gate(openPorn, future, partner = false))
    }

    @Test
    fun extensionBeyondOneYearFromNowIsRejected() {
        val lock = TS.lock(days = 300, from = TS.now - (24 * 200).hours)
        val current = porn.copy(lockPeriod = lock)
        val allowed = lock.extended(TS.now + (24 * 300).hours, TS.now, TS.cal).value
        assertEquals(ChangeGate.ApplyNow, gate(current, current.copy(lockPeriod = allowed)))
        val tooFar = lock.extended(TS.now + (24 * 400).hours, TS.now + (24 * 100).hours, TS.cal).value
        assertEquals(
            rejected(RuleError.LockPeriodTooLong),
            gate(current, current.copy(lockPeriod = tooFar)),
        )
    }

    @Test
    fun newLockPeriodWithinToleranceIsAccepted() {
        val lock = TS.lock(days = 1, from = TS.now - 60.seconds)
        val proposed = openPorn.copy(level = Level.LOCKDOWN, lockPeriod = lock)
        assertEquals(ChangeGate.ApplyNow, gate(openPorn, proposed, partner = false))
    }
}

/** LV-11 pending weakening. Twin of the third part of Swift `ChangePolicyTests`. */
class PendingChangesTest {
    private val gambling = TS.module(ModuleSlot.GAMBLING)
    private val porn = TS.module(ModuleSlot.PORN)

    private fun pending(current: Module, proposed: Module? = null, at: Instant = TS.now) =
        PendingChanges().submit(change(current, proposed, at))

    private fun change(current: Module, proposed: Module? = null, at: Instant = TS.now) =
        PendingChange(current, proposed ?: current.copy(level = Level.COMMIT), at)

    private fun PendingChanges.matured(current: Module, at: Instant, partner: Boolean = true, known: Boolean = true) =
        takeMatured(mapOf(current.id to current), partner, at, known)

    private fun assertNothingYet(pending: PendingChanges, result: PendingResolution) =
        assertEquals(PendingResolution(pending, emptyList(), emptyList()), result)

    @Test
    fun pendingChangeMaturesAfter24Hours() {
        val pending = pending(gambling)
        assertNothingYet(pending, pending.matured(gambling, TS.now + 24.hours - 1.seconds))
        val ready = pending.matured(gambling, TS.now + 24.hours)
        assertEquals(listOf(Level.COMMIT), ready.apply.map { it.proposed.level })
        assertTrue(ready.dropped.isEmpty())
        assertTrue(ready.remaining.bySlot.isEmpty())
    }

    @Test
    fun newerWeakeningReplacesAndRestartsDelay() {
        val pending = pending(gambling)
            .submit(change(gambling, gambling.copy(level = Level.NUDGE), TS.now + 20.hours))
        assertEquals(1, pending.bySlot.size)
        assertTrue(pending.matured(gambling, TS.now + 24.hours).apply.isEmpty())
        val ready = pending.matured(gambling, TS.now + 44.hours)
        assertEquals(Level.NUDGE, ready.apply.first().proposed.level)
    }

    @Test
    fun lockPeriodBlocksMaturityWhileActive() {
        val lock = TS.lock(days = 7)
        val current = gambling.copy(lockPeriod = lock)
        val pending = pending(current)
        assertNothingYet(pending, pending.matured(current, TS.now + 25.hours))
        assertEquals(1, pending.matured(current, lock.end).apply.size)
    }

    /** An edit during the delay must drop the old snapshot, never let it overwrite the newer settings. */
    @Test
    fun strengtheningDuringDelayDropsTheStaleSnapshot() {
        val edited = gambling.copy(targets = TS.targets(apps = 10, tag = 2))
        val result = pending(gambling, gambling.copy(schedule = friday)).matured(edited, TS.now + 25.hours)
        assertTrue(result.apply.isEmpty())
        assertEquals(listOf(PendingDropReason.ModuleChanged), result.dropped.map { it.reason })
        assertTrue(result.remaining.bySlot.isEmpty())
        // A lock period set after the request is an edit too.
        val locked = gambling.copy(lockPeriod = TS.lock(days = 7, from = TS.now + 1.hours))
        assertEquals(1, pending(gambling).matured(locked, TS.now + 25.hours).dropped.size)
    }

    @Test
    fun pendingChangeForMissingModuleIsDropped() {
        val result = pending(gambling).takeMatured(emptyMap(), hasPartner = true, TS.now + 25.hours)
        assertTrue(result.apply.isEmpty())
        assertEquals(listOf(PendingDropReason.ModuleMissing), result.dropped.map { it.reason })
    }

    /** LV-12 is checked again when the change applies: after unpairing it is dropped. */
    @Test
    fun maturedChangeRevalidatesLV12() {
        val stillLockdown = gambling.copy(targets = TS.targets(apps = 2))
        val result = pending(gambling, stillLockdown).matured(gambling, TS.now + 25.hours, partner = false)
        assertTrue(result.apply.isEmpty())
        val reason = PendingDropReason.NoLongerValid(RuleError.LockdownWithoutPartnerNeedsLockPeriod)
        assertEquals(listOf(reason), result.dropped.map { it.reason })
    }

    @Test
    fun cancelApproveAndEditRemovePending() {
        val none = PendingChanges()
        val pending = pending(porn)
        fun approve(changes: PendingChanges, current: Module) =
            changes.approve(ModuleSlot.PORN, current, hasPartner = true, TS.now)
        assertRefused(RuleError.NoPendingChange, none.cancel(ModuleSlot.PORN))
        assertEquals(none, pending.cancel(ModuleSlot.PORN).value)
        val approved = approve(pending, porn)
        assertEquals(Level.COMMIT, approved.outcome.value.level)
        assertEquals(none, approved.state)
        assertRefused(RuleError.NoPendingChange, approve(none, porn).outcome)
        val outdated = approve(pending, porn.copy(targets = TS.targets(apps = 9, tag = 3)))
        assertRefused(RuleError.PendingChangeOutdated, outdated.outcome)
        assertEquals(none, outdated.state)
        assertEquals(none, pending.moduleEdited(ModuleSlot.PORN))
        assertEquals(none, none.moduleEdited(ModuleSlot.PORN))
    }

    @Test
    fun clockForwardWithServerAnchorDoesNotMatureEarly() {
        val reference = TimeReference().recordServerTime(TS.now, 100.seconds)
        val trusted = reference.trustedNow(ClockReading(TS.now + 48.hours, 100.seconds + 1.hours))
        val pending = pending(gambling)
        assertNothingYet(pending, pending.matured(gambling, trusted))
    }

    /** LV-8, LV-11: without a server time a clock set forward does not mature a weakening early either. */
    @Test
    fun clockForwardWithoutAnchorDoesNotMatureEarly() {
        val reference = TimeReference().observe(ClockReading(TS.now, 500.seconds))
        val pending = pending(gambling)
        val trusted = reference.trustedNow(ClockReading(TS.now + 48.hours, 500.seconds + 1.hours))
        assertEquals(TS.now + 1.hours, trusted)
        assertNothingYet(pending, pending.matured(gambling, trusted))
        // After 24 h of real time it matures, whatever the wall clock says.
        val later = reference.trustedNow(ClockReading(TS.now - 100.hours, 500.seconds + 24.hours))
        assertEquals(1, pending.matured(gambling, later).apply.size)
    }

    /**
     * Twin of the case in Swift `SafariOnlySiteRemovalTests`: on a cold start "no partner" only means "not known
     * yet", so a change that keeps Lockdown is neither applied nor dropped.
     */
    @Test
    fun whileThePartnerStateIsNotKnownItStaysPendingInsteadOfBeingDropped() {
        val base = porn.sites("a.example")
        val due = TS.now + 25.hours
        val fewer = pending(base, base.sites())
        assertNothingYet(fewer, fewer.matured(base, due, partner = false, known = false))
        assertEquals(1, fewer.matured(base, due).apply.size)
        // A change that does not depend on the partner applies at once.
        val lower = pending(base).matured(base, due, partner = false, known = false)
        assertEquals(1, lower.apply.size)
        assertTrue(lower.dropped.isEmpty())
        assertTrue(lower.remaining.bySlot.isEmpty())
    }
}
