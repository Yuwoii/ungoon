package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.assertUnreadable
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.seconds
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

/** Decoding, the Commit wait for a weakening, streak gaps. Twin of Swift `ReviewRegressionTests`. */
class ReviewRegressionTest {
    private val farFuture = Instant.parse("9999-12-31T00:00:00Z")
    private val reason = "I want the gentler level"

    // Decoded state cannot bypass validation

    @Test
    fun decodedLockPeriodIsBoundsChecked() {
        val good = TS.lock(days = 30)
        val text = SnapshotJson.encodeToString(LockPeriod.serializer(), good)
        assertEquals(good, SnapshotJson.decodeFromString(LockPeriod.serializer(), text))
        for (end in listOf(farFuture, TS.now - 60.seconds, TS.now + 2.hours)) {
            val forged = text.replace("${good.end}", "$end")
            assertTrue(forged != text)
            assertUnreadable(forged) { SnapshotJson.decodeFromString(LockPeriod.serializer(), it) }
        }
    }

    @Test
    fun decodedModuleWithForgedLockFailsToDecode() {
        val lock = TS.lock(days = 7)
        val text = SnapshotJson.encodeToString(Module.serializer(), TS.module(ModuleSlot.PORN, lock = lock))
        val forged = text.replace("${lock.end}", "$farFuture")
        assertTrue(forged != text)
        assertUnreadable(forged) { SnapshotJson.decodeFromString(Module.serializer(), it) }
    }

    // LV-10: the wait for a weakening counts as an open

    @Test
    fun weakeningCooldownCountsAsAnOpenWithoutOpening() {
        val module = TS.module(ModuleSlot.GAMING)
        fun gate(runtime: ModuleRuntime, now: Instant) =
            ChangePolicy.gate(module, module.copy(level = Level.NUDGE), false, runtime, now, TS.cal)
        val fresh = TS.runtime(module)
        assertEquals(ChangeGate.CommitWait(30, 15), gate(fresh, TS.now))
        assertRefused(RuleError.CooldownNotStarted, fresh.completeWeakeningCooldown(module, reason, TS.now))

        val started = fresh.startCommitCooldown(module, TS.now)
        assertRefused(
            RuleError.CooldownNotFinished(10),
            started.completeWeakeningCooldown(module, reason, TS.now + 20.seconds),
        )
        val ready = TS.now + 30.seconds
        assertRefused(RuleError.ReasonTooShort(15), started.completeWeakeningCooldown(module, "short", ready))
        val done = started.completeWeakeningCooldown(module, reason, ready).value
        assertEquals(1, done.usage.commitOpens)
        assertNull(done.sessionUntil)
        assertEquals(0, done.usage.allowanceUsedMinutes)
        val after = ready + 1.seconds
        assertTrue(UnlockEngine.decide(module, done, TS.context(after, partner = false)).isShielded)
        // The next gate (and the next open) waits one step longer.
        assertEquals(ChangeGate.CommitWait(60, 15), gate(done, after))
    }

    @Test
    fun weakeningCooldownOnlyAtCommit() {
        val module = TS.module(ModuleSlot.SOCIAL)
        assertRefused(
            RuleError.NotAllowedNow,
            TS.runtime(module).completeWeakeningCooldown(module, reason, TS.now),
        )
    }

    // ST-1: days the app did not run

    @Test
    fun threeDayGapFillsCleanDays() {
        val module = TS.module(ModuleSlot.PORN)
        val (runtime, closed) = TS.runtime(module, TS.date(2026, 12, 3, 9))
            .rollOver(module, TS.date(2026, 12, 7, 9), TS.cal)
        assertEquals((3..6).map { day(2026, 12, it) }, closed.map { it.day })
        val days = closed.map(::StreakDay)
        assertTrue(days.all { it.outcome == DayOutcome.CLEAN })
        assertEquals(StreakSummary(4, 4), StreakCalculator.summary(days))
        assertEquals(day(2026, 12, 7), runtime.usage.day)
    }

    @Test
    fun gapWhileDisabledIsFrozen() {
        val module = TS.module(ModuleSlot.PORN)
        val closed = TS.runtime(module, TS.date(2026, 12, 3, 9))
            .rollOver(module.copy(isEnabled = false), TS.date(2026, 12, 6, 9), TS.cal).closed
        assertEquals(3, closed.size)
        assertTrue(closed.drop(1).all { StreakRules.outcome(it) == DayOutcome.FROZEN })
    }
}
