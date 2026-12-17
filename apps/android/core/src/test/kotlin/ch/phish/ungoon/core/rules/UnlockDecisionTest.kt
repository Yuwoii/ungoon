package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.done
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.minutes
import ch.phish.ungoon.core.seconds
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

private const val REASON = "reason long enough!"

/** LV-2 … LV-7 unlock decisions, SC-3, SC-4, SC-6 daily counters. Twin of Swift `UnlockDecisionTests`. */
class UnlockDecisionTest {
    private val social = TS.module(ModuleSlot.SOCIAL)
    private val gaming = TS.module(ModuleSlot.GAMING)
    private val night = TS.window(Weekday.everyDay, 22 * 60, 6 * 60)

    private fun nudge(cap: Int) = social.copy(nudge = NudgeSettings(openCap = cap))

    private fun commit(allowance: Int) = gaming.copy(commit = CommitSettings(allowanceMinutes = allowance))

    private fun decide(module: Module, runtime: ModuleRuntime, now: Instant = TS.now, partner: Boolean = true) =
        UnlockEngine.decide(module, runtime, TS.context(now, partner))

    private fun cooldown(seconds: Int, step: Int, allowance: Int, ask: Boolean = false) =
        UnlockDecision.Cooldown(seconds, step, allowance, ask)

    /** Waits out the current step from [from] and opens; returns the state and the time of the open. */
    private fun ModuleRuntime.openAfterWait(module: Module, from: Instant): Pair<ModuleRuntime, Instant> {
        val ready = from + CommitCooldown.cooldown(usage.commitOpens).seconds
        return startCommitCooldown(module, from).completeCommitOpen(module, REASON, ready).value to ready
    }

    // Nudge

    @Test
    fun nudgeShowsPauseThenSessionThenCap() {
        val module = nudge(cap = 2)
        val fresh = TS.runtime(module)
        assertEquals(UnlockDecision.Pause(8, 2), decide(module, fresh))

        val first = fresh.recordNudgeOpen(module, TS.now).done
        assertEquals(
            UnlockDecision.Open(TS.now + 10.minutes, OpenReason.NUDGE_SESSION),
            decide(module, first, TS.now + 60.seconds),
        )
        val afterSession = TS.now + 10.minutes
        assertEquals(UnlockDecision.Pause(8, 1), decide(module, first, afterSession))
        assertFalse(first.usage.nudgeCapReached)

        val second = first.recordNudgeOpen(module, afterSession).done
        assertTrue(second.usage.nudgeCapReached)
        val later = afterSession + 11.minutes
        assertEquals(UnlockDecision.DailyLimitReached(true), decide(module, second, later))
        assertEquals(UnlockDecision.DailyLimitReached(false), decide(module, second, later, partner = false))
        val third = second.recordNudgeOpen(module, later)
        assertRefused(RuleError.DailyOpenCapReached, third.outcome)
        assertEquals(2, third.state.usage.nudgeOpens)
    }

    @Test
    fun nudgeCountResetsAtLocalMidnight() {
        val module = nudge(cap = 1)
        val late = TS.date(2026, 12, 3, 23, 50)
        val runtime = TS.runtime(module, late).recordNudgeOpen(module, late).done
        assertTrue(runtime.rollOver(module, TS.date(2026, 12, 3, 23, 59, 59), TS.cal).closed.isEmpty())
        val (next, closed) = runtime.rollOver(module, TS.date(2026, 12, 4), TS.cal)
        assertEquals(1, closed.size)
        assertEquals(1, closed.first().nudgeOpens)
        assertEquals(day(2026, 12, 3), closed.first().day)
        assertEquals(0, next.usage.nudgeOpens)
        assertEquals(day(2026, 12, 4), next.usage.day)
    }

    @Test
    fun clockSetBackDoesNotResetCounts() {
        val reference = TimeReference().observe(ClockReading(TS.now, 1_000.seconds))
        val runtime = TS.runtime(social).recordNudgeOpen(social, TS.now).done
        // The user sets the clock back two days a minute later: trusted time moves on by that minute only.
        val fake = TS.now - 48.hours
        val trusted = reference.trustedNow(ClockReading(fake, 1_060.seconds))
        assertEquals(TS.now + 60.seconds, trusted)
        assertTrue(runtime.rollOver(social, trusted, TS.cal).closed.isEmpty())
        // Even if an earlier date reached rollOver, the day never moves back.
        val rolled = runtime.rollOver(social, fake, TS.cal)
        assertTrue(rolled.closed.isEmpty())
        assertEquals(1, rolled.runtime.usage.nudgeOpens)
    }

    /** 00:30 on 4 December in Zurich; fly to New York, where it is still 3 December. */
    @Test
    fun westwardTimeZoneChangeNeverReopensADay() {
        val instant = TS.date(2026, 12, 4, 0, 30)
        val runtime = TS.runtime(social, instant).recordNudgeOpen(social, instant).done
        val newYork = TS.calendar("America/New_York")
        val (moved, none) = runtime.rollOver(social, instant + 1.hours, newYork)
        assertTrue(none.isEmpty())
        assertEquals(day(2026, 12, 4), moved.usage.day)
        assertEquals(1, moved.usage.nudgeOpens)
        // The next real midnight in New York closes 4 December exactly once.
        val midnight = TS.date(2026, 12, 5, tz = "America/New_York")
        val (next, closed) = moved.rollOver(social, midnight, newYork)
        assertEquals(1, closed.first().nudgeOpens)
        assertTrue(next.rollOver(social, midnight + 1.seconds, newYork).closed.isEmpty())
    }

    /** SC-6: Honolulu to Kiritimati (+24 h) by hand must not close the day early and give the counts back. */
    @Test
    fun eastwardTimeZoneChangeDoesNotResetCounters() {
        val module = nudge(cap = 1)
        val honolulu = TS.calendar("Pacific/Honolulu")
        val kiritimati = TS.calendar("Pacific/Kiritimati")
        val instant = TS.date(2026, 12, 3, 22, tz = "Pacific/Honolulu")
        val runtime = TS.runtime(module, instant, honolulu).recordNudgeOpen(module, instant).done
        val commit = TS.runtime(gaming, instant, honolulu).recordAllowanceUsed(30)
        // One minute later the user picks Kiritimati: it is 4 December, 22:01 there.
        val switched = instant + 60.seconds
        assertEquals(DayRollover(runtime, emptyList()), runtime.rollOver(module, switched, kiritimati))
        assertEquals(DayRollover(commit, emptyList()), commit.rollOver(gaming, switched, kiritimati))
        assertEquals(0, commit.allowanceRemainingMinutes(gaming))
        // After the 10 min session the cap still holds.
        val later = instant + 11.minutes
        assertTrue(runtime.rollOver(module, later, kiritimati).closed.isEmpty())
        assertEquals(
            UnlockDecision.DailyLimitReached(false),
            UnlockEngine.decide(module, runtime, TS.context(later, partner = false, calendar = kiritimati)),
        )
        // The Honolulu day still ends at Honolulu midnight, and only then.
        val midnight = TS.date(2026, 12, 4, tz = "Pacific/Honolulu")
        assertTrue(runtime.rollOver(module, midnight - 1.seconds, kiritimati).closed.isEmpty())
        val closed = runtime.rollOver(module, midnight, kiritimati).closed
        assertEquals(day(2026, 12, 3), closed.first().day)
        assertEquals(1, closed.first().nudgeOpens)
    }

    /** SC-6: a day lasts at least 20 h of trusted time, whatever time zone is picked. */
    @Test
    fun zoneHoppingCannotCloseTwoDaysInARow() {
        val kiritimati = TS.calendar("Pacific/Kiritimati")
        val start = TS.date(2026, 12, 3, 12, tz = "Pacific/Marquesas")
        val end = TS.date(2026, 12, 4, tz = "Pacific/Marquesas")
        val first = TS.runtime(social, start, TS.calendar("Pacific/Marquesas")).rollOver(social, end, kiritimati)
        assertTrue(first.closed.isNotEmpty())
        // The Kiritimati day would end 30 min later. The 20 h minimum holds it.
        assertTrue(first.runtime.rollOver(social, end + 1.hours, kiritimati).closed.isEmpty())
        assertTrue(first.runtime.rollOver(social, end + 19.hours, kiritimati).closed.isEmpty())
        assertTrue(first.runtime.rollOver(social, end + 20.hours, kiritimati).closed.isNotEmpty())
    }

    @Test
    fun midnightOnDSTDays() {
        val spring = TS.runtime(social, TS.date(2027, 3, 27, 23, 59))
            .rollOver(social, TS.date(2027, 3, 28, 1, 59), TS.cal)
        assertTrue(spring.closed.isNotEmpty())
        assertTrue(spring.runtime.rollOver(social, TS.date(2027, 3, 28, 3), TS.cal).closed.isEmpty())
        assertTrue(spring.runtime.rollOver(social, TS.date(2027, 3, 29), TS.cal).closed.isNotEmpty())
        val repeatedHour = TS.date(2027, 10, 31, 2, 30)
        val autumn = TS.runtime(social, TS.date(2027, 10, 30, 23)).rollOver(social, repeatedHour, TS.cal)
        assertTrue(autumn.closed.isNotEmpty())
        assertTrue(autumn.runtime.rollOver(social, repeatedHour + 1.hours, TS.cal).closed.isEmpty())
    }

    @Test
    fun nudgeOpenRefusedAtOtherLevels() {
        assertRefused(RuleError.NotAllowedNow, TS.runtime(gaming).recordNudgeOpen(gaming, TS.now).outcome)
    }

    // Commit

    @Test
    fun commitFullFlow() {
        val module = commit(allowance = 15)
        val fresh = TS.runtime(module)
        assertEquals(cooldown(30, 0, 15), decide(module, fresh))
        val started = fresh.startCommitCooldown(module, TS.now)
        val early = TS.now + 12.seconds
        assertEquals(cooldown(18, 0, 15), decide(module, started, early))
        assertRefused(
            RuleError.CooldownNotFinished(18),
            started.completeCommitOpen(module, "I really need this now", early),
        )
        val ready = TS.now + 30.seconds
        assertEquals(UnlockDecision.ReasonRequired(15, 15, false), decide(module, started, ready))
        assertRefused(
            RuleError.ReasonTooShort(15),
            started.completeCommitOpen(module, "   too short   ", ready),
        )
        val opened = started.completeCommitOpen(module, "Playing with my brother", ready).value
        assertEquals(1, opened.usage.commitOpens)
        assertEquals(0, opened.usage.commitExtensions)
        assertEquals(
            UnlockDecision.Open(ready + 10.minutes, OpenReason.COMMIT_SESSION),
            decide(module, opened, ready + 1.seconds),
        )
        // Second open: step 1 is 60 s.
        assertEquals(cooldown(60, 1, 5), decide(module, opened, ready + 10.minutes))
    }

    @Test
    fun reasonLengthBoundary() {
        for ((length, valid) in mapOf(14 to false, 15 to true, 16 to true)) {
            assertEquals(valid, ModuleRuntime.isValidReason("  " + "a".repeat(length) + "\n"))
        }
    }

    @Test
    fun sessionIsCappedByRemainingAllowance() {
        val (opened, ready) = TS.runtime(gaming).recordAllowanceUsed(27).openAfterWait(gaming, TS.now)
        assertEquals(ready + 3.minutes, opened.sessionUntil)
    }

    @Test
    fun afterAllowanceOpensAreExtensions() {
        val runtime = TS.runtime(gaming).recordAllowanceUsed(30).recordAllowanceUsed(12) // never goes down
        assertEquals(0, runtime.allowanceRemainingMinutes(gaming))
        assertEquals(cooldown(30, 0, 0, ask = true), decide(gaming, runtime))
        val (opened, ready) = runtime.openAfterWait(gaming, TS.now)
        assertEquals(1, opened.usage.commitExtensions)
        assertEquals(ready + 5.minutes, opened.sessionUntil)
    }

    /** SC-3, LV-6: opens use up the allowance (30 = 10 + 10 + 10), and the fourth is the 5 min extension. */
    @Test
    fun opensUseUpTheAllowance() {
        assertEquals(30, gaming.commit.allowanceMinutes)
        var time = TS.now
        var runtime = TS.runtime(gaming)
        for (left in listOf(20, 10, 0)) {
            val (opened, ready) = runtime.openAfterWait(gaming, time)
            assertEquals(ready + 10.minutes, opened.sessionUntil)
            assertEquals(left, opened.allowanceRemainingMinutes(gaming))
            assertEquals(0, opened.usage.commitExtensions)
            runtime = opened
            time = ready + 11.minutes
        }
        val (fourth, ready) = runtime.openAfterWait(gaming, time)
        assertEquals(ready + 5.minutes, fourth.sessionUntil)
        assertEquals(1, fourth.usage.commitExtensions)
        assertEquals(30, fourth.usage.allowanceUsedMinutes)
    }

    /** A short last open takes only what is left; a later, lower report never lowers the figure. */
    @Test
    fun cappedOpenUsesOnlyWhatIsLeft() {
        val (opened, _) = TS.runtime(gaming).recordAllowanceUsed(27).openAfterWait(gaming, TS.now)
        assertEquals(30, opened.usage.allowanceUsedMinutes)
        assertEquals(0, opened.recordAllowanceUsed(12).allowanceRemainingMinutes(gaming))
    }

    @Test
    fun zeroAllowanceMakesEveryOpenAnExtension() {
        val module = commit(allowance = 0)
        assertEquals(1, TS.runtime(module).openAfterWait(module, TS.now).first.usage.commitExtensions)
    }

    @Test
    fun cooldownStepResetsAtMidnightButNotBefore() {
        var time = TS.date(2026, 12, 3, 22)
        var runtime = TS.runtime(gaming, time)
        repeat(3) {
            val (opened, ready) = runtime.openAfterWait(gaming, time)
            runtime = opened
            time = ready + 11.minutes
        }
        assertEquals(3, runtime.usage.commitOpens)
        runtime = runtime.startCommitCooldown(gaming, time)
        assertEquals(240, runtime.cooldown?.duration)
        runtime = runtime.rollOver(gaming, TS.date(2026, 12, 4, 0, 0, 1), TS.cal).runtime
        assertNull(runtime.cooldown)
        assertEquals(cooldown(30, 0, 30), decide(gaming, runtime, TS.date(2026, 12, 4, 0, 1)))
    }

    @Test
    fun commitOpenWithoutCooldownIsRefused() {
        assertRefused(RuleError.CooldownNotStarted, TS.runtime(gaming).completeCommitOpen(gaming, REASON, TS.now))
    }

    @Test
    fun leavingCooldownAndReturningLate() {
        val back = TS.now + 320.seconds
        val resumed = TS.runtime(gaming)
            .startCommitCooldown(gaming, TS.now)
            .leaveCommitCooldown(TS.now + 20.seconds)
            .startCommitCooldown(gaming, back)
        assertEquals(10, resumed.cooldown?.remainingSeconds(back))
        val late = TS.now + 1_025.seconds
        val restarted = resumed.leaveCommitCooldown(TS.now + 325.seconds).startCommitCooldown(gaming, late)
        assertEquals(30, restarted.cooldown?.remainingSeconds(late))
    }

    // Lockdown

    @Test
    fun lockdownWithAndWithoutPartner() {
        val lock = TS.lock(days = 30)
        val locked = TS.module(ModuleSlot.GAMBLING, lock = lock)
        val runtime = TS.runtime(locked)
        assertEquals(UnlockDecision.LockedRequestPartner(lock.end), decide(locked, runtime))
        assertEquals(UnlockDecision.LockedNoPartner(lock.end), decide(locked, runtime, partner = false))
        // After the period the module stays at Lockdown, without a date.
        assertEquals(UnlockDecision.LockedRequestPartner(null), decide(locked, runtime, lock.end))
    }

    @Test
    fun partnerGrantOpensLockdownEvenInsideLockPeriodAndExpires() {
        val module = TS.module(ModuleSlot.PORN, lock = TS.lock(days = 90))
        val grant = UnlockGrant.make(ModuleSlot.PORN, TS.now, 15).value
        val received = TS.runtime(module).receiveGrant(grant, module).value
        assertTrue(decide(module, received).isShielded)
        val applied = received.applyGrant(module, TS.now + 2.minutes).value
        val until = TS.now + 17.minutes
        assertEquals(
            UnlockDecision.Open(until, OpenReason.PARTNER_GRANT),
            decide(module, applied, TS.now + 5.minutes),
        )
        assertTrue(decide(module, applied, until).isShielded)
        assertEquals(1, applied.usage.approvedUnlocks)
    }

    @Test
    fun grantNotAppliedWithinTenMinutesExpires() {
        val module = TS.module(ModuleSlot.PORN)
        val grant = UnlockGrant.make(ModuleSlot.PORN, TS.now, 15).value
        val received = TS.runtime(module).receiveGrant(grant, module).value
        val late = TS.now + 10.minutes + 1.seconds
        assertRefused(RuleError.ApprovalExpiredUnused, received.applyGrant(module, late))
        assertRefused(RuleError.ApprovalExpiredUnused, TS.runtime(module).applyGrant(module, TS.now))
    }

    @Test
    fun strengtheningToLockdownEndsANudgeSessionImmediately() {
        val open = TS.runtime(social).recordNudgeOpen(social, TS.now).done
        val locked = social.copy(level = Level.LOCKDOWN)
        val runtime = open.noteModuleState(locked)
        assertTrue(decide(locked, runtime, TS.now + 60.seconds).isShielded)
        assertEquals(Level.LOCKDOWN, runtime.usage.strictestLevel)
    }

    // Schedules and overlap

    @Test
    fun outsideScheduleOrDisabledIsOpen() {
        val module = TS.module(ModuleSlot.GAMBLING, schedule = night)
        val runtime = TS.runtime(module)
        assertEquals(UnlockDecision.Open(null, OpenReason.NOT_SHIELDED), decide(module, runtime))
        assertTrue(decide(module, runtime, TS.date(2026, 12, 3, 23)).isShielded)
        assertFalse(decide(social.copy(isEnabled = false), runtime).isShielded)
    }

    private fun overlap(vararg modules: Module) =
        UnlockEngine.decide(modules.map { ModuleState(it, TS.runtime(it)) }, TS.context())

    @Test
    fun overlappingTargetsTakeStrictestLevel() {
        val gambling = TS.module(ModuleSlot.GAMBLING, lock = TS.lock(days = 7))
        assertEquals(ModuleSlot.GAMBLING, overlap(social, gaming, gambling)?.slot)
        assertNull(overlap())
    }

    @Test
    fun overlapIgnoresModulesOutsideTheirSchedule() {
        val lockdown = TS.module(ModuleSlot.GAMBLING, lock = TS.lock(days = 7), schedule = night)
        assertEquals(SlotDecision(ModuleSlot.SOCIAL, UnlockDecision.Pause(8, 10)), overlap(lockdown, social))
    }

    @Test
    fun overlapTieGoesToMoreRestrictiveDecision() {
        val capped = nudge(cap = 1)
        val custom = TS.module(ModuleSlot.CUSTOM_1)
        val used = TS.runtime(capped).recordNudgeOpen(capped, TS.now - 20.minutes).done
        val states = listOf(ModuleState(custom, TS.runtime(custom)), ModuleState(capped, used))
        assertEquals(
            SlotDecision(ModuleSlot.SOCIAL, UnlockDecision.DailyLimitReached(true)),
            UnlockEngine.decide(states, TS.context()),
        )
    }

    // X1-Shield top cards

    private fun card(
        module: Module?,
        runtime: ModuleRuntime? = null,
        now: Instant = TS.now,
        partner: Boolean = false,
    ) = UnlockEngine.topCard(module, runtime, TS.context(now, partner))

    @Test
    fun shieldNudgeShowsOpensLeft() {
        val module = nudge(cap = 3)
        val runtime = TS.runtime(module)
        assertEquals(ShieldTopCard.Nudge(8, 3), card(module, runtime))
        val used = card(module, runtime.recordNudgeOpen(module, TS.now - 1.hours).done)
        assertEquals(ShieldTopCard.Nudge(8, 2), used)
        assertEquals("X1-Shield-Nudge", used.stateId)
        assertTrue(used.canOpen)
    }

    @Test
    fun shieldCapReachedHasNoOpen() {
        val module = nudge(cap = 1)
        val runtime = TS.runtime(module).recordNudgeOpen(module, TS.now - 1.hours).done
        for (partner in listOf(false, true)) {
            val result = card(module, runtime, partner = partner)
            assertEquals(ShieldTopCard.CapReached, result)
            assertEquals("X1-Shield-CapReached", result.stateId)
            assertFalse(result.canOpen)
        }
    }

    @Test
    fun shieldCommitCarriesTheWait() {
        val module = commit(allowance = 15)
        assertEquals(ShieldTopCard.Commit(30, 15), card(module, TS.runtime(module)))
        val started = TS.runtime(module).startCommitCooldown(module, TS.now)
        assertEquals(ShieldTopCard.Commit(20, 15), card(module, started, TS.now + 10.seconds))
        // Wait done: S6-Entry (wait 0).
        val ready = TS.now + 30.seconds
        assertEquals(ShieldTopCard.Commit(0, 15), card(module, started, ready))
        val opened = started.completeCommitOpen(module, "Playing with my brother", ready).value
        // Second open of the day: 1 min.
        val later = ready + 10.minutes
        assertEquals(ShieldTopCard.Commit(60, 5), card(module, opened, later))
        assertEquals("X1-Shield-Commit", card(module, opened, later).stateId)
        // Allowance used: the next open is an extension (allowance 0).
        assertEquals(ShieldTopCard.Commit(60, 0), card(module, opened.recordAllowanceUsed(15), later))
    }

    @Test
    fun shieldLockdownPairedIsItsOwnCard() {
        val lock = TS.lock(days = 30)
        val locked = TS.module(ModuleSlot.GAMBLING, lock = lock)
        assertEquals(ShieldTopCard.LockdownPaired(lock.end), card(locked, partner = true))
        val noLock = card(TS.module(ModuleSlot.GAMBLING), partner = true)
        assertEquals(ShieldTopCard.LockdownPaired(null), noLock)
        assertEquals("X1-Shield-Lockdown-Paired", noLock.stateId)
        assertFalse(noLock.canOpen)
    }

    @Test
    fun shieldLockdownSoloAndLockActive() {
        val solo = card(TS.module(ModuleSlot.PORN))
        assertEquals(ShieldTopCard.LockdownSolo, solo)
        assertEquals("X1-Shield-Lockdown-Solo", solo.stateId)
        val lock = TS.lock(days = 7)
        val locked = card(TS.module(ModuleSlot.PORN, lock = lock))
        assertEquals(ShieldTopCard.LockActive(lock.end), locked)
        assertEquals("X1-Shield-LockActive", locked.stateId)
        assertFalse(locked.canOpen)
    }

    @Test
    fun shieldOpenShowsUntil() {
        val runtime = TS.runtime(social).recordNudgeOpen(social, TS.now).done
        val open = card(social, runtime, TS.now + 60.seconds)
        assertEquals(ShieldTopCard.Open(TS.now + 10.minutes), open)
        assertEquals("X1-Shield-Open", open.stateId)
        assertEquals(ShieldTopCard.Open(null), card(social.copy(isEnabled = false)))
    }

    @Test
    fun shieldGenericForANullSlot() {
        assertEquals(ShieldTopCard.Generic, card(null))
        assertEquals(ShieldTopCard.Generic, ShieldTopCard.of(null))
        assertEquals("X1-Shield-Generic", card(null).stateId)
    }

    @Test
    fun everyShieldStateHasItsOwnCard() {
        val once = nudge(cap = 1)
        val cards = listOf(
            card(social),
            card(once, TS.runtime(once).recordNudgeOpen(once, TS.now - 2.hours).done),
            card(gaming),
            card(TS.module(ModuleSlot.GAMBLING), partner = true),
            card(TS.module(ModuleSlot.GAMBLING)),
            card(TS.module(ModuleSlot.GAMBLING, lock = TS.lock(days = 3))),
            card(social, TS.runtime(social).recordNudgeOpen(social, TS.now).done, TS.now + 1.seconds),
            card(null),
        )
        val names = listOf(
            "Nudge", "CapReached", "Commit", "Lockdown-Paired", "Lockdown-Solo", "LockActive", "Open", "Generic",
        )
        assertEquals(names.map { "X1-Shield-$it" }, cards.map { it.stateId })
    }
}
