package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.seconds
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** LV-4 Commit wait. Twin of Swift `CooldownTests`. */
class CooldownTest {
    @Test
    fun defaultFormula() {
        val expected = listOf(30, 60, 120, 240, 480, 900, 900, 900, 900)
        assertEquals(expected, (0..8).map { CommitCooldown.cooldown(it) })
    }

    @Test
    fun negativeIndexIsFirstStep() {
        for (index in listOf(-1, -100)) assertEquals(30, CommitCooldown.cooldown(index))
    }

    @Test
    fun hugeIndexStaysAtCapWithoutOverflow() {
        for (index in listOf(40, 64, 1_000, Int.MAX_VALUE)) assertEquals(900, CommitCooldown.cooldown(index))
    }

    @Test
    fun customBaseAndCap() {
        val settings = CommitSettings(allowanceMinutes = 30, cooldownBaseSeconds = 45, cooldownCapSeconds = 200)
        assertEquals(listOf(45, 90, 180, 200, 200), (0..4).map { CommitCooldown.cooldown(it, settings) })
    }

    @Test
    fun runCountsDown() {
        val run = CooldownRun(step = 0, duration = 30, startedAt = TS.now)
        assertEquals(30, run.remainingSeconds(TS.now))
        assertEquals(20, run.remainingSeconds(TS.now + Duration.ofMillis(10_200)))
        assertFalse(run.isFinished(TS.now + Duration.ofMillis(29_900)))
        assertTrue(run.isFinished(TS.now + 30.seconds))
        assertEquals(0, run.remainingSeconds(TS.now + 1_000.seconds))
    }

    @Test
    fun leavingPausesAndReturnWithinTenMinutesContinues() {
        val left = CooldownRun(step = 2, duration = 120, startedAt = TS.now).leave(TS.now + 50.seconds)
        assertEquals(70, left.remainingSeconds(TS.now + 500.seconds))
        val back = left.resume(TS.now + 650.seconds)
        assertEquals(70, back.remainingSeconds(TS.now + 650.seconds))
        assertEquals(2, back.step)
    }

    @Test
    fun returnAfterTenMinutesRestartsAtSameStep() {
        val back = CooldownRun(step = 3, duration = 240, startedAt = TS.now)
            .leave(TS.now + 200.seconds)
            .resume(TS.now + 801.seconds)
        assertEquals(240, back.remainingSeconds(TS.now + 801.seconds))
        assertEquals(3, back.step)
    }

    @Test
    fun leaveAndResumeAreIdempotent() {
        val resumed = CooldownRun(step = 0, duration = 30, startedAt = TS.now).resume(TS.now + 5.seconds)
        assertEquals(20, resumed.remainingSeconds(TS.now + 10.seconds))
        val left = resumed.leave(TS.now + 10.seconds).leave(TS.now + 20.seconds)
        assertEquals(20, left.remainingSeconds(TS.now + 100.seconds))
    }
}
