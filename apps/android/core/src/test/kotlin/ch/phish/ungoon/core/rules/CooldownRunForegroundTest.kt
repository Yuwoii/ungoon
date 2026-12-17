package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.minutes
import ch.phish.ungoon.core.seconds
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** LV-4, S6-Cooling: the wait counts only while the app is in front. Twin of Swift `CooldownRunForegroundTests`. */
class CooldownRunForegroundTest {
    @Test
    fun firstOpenOfTheDayThenDoubling() {
        assertEquals(listOf(30, 60, 120, 240, 480, 900, 900), (0..6).map { CommitCooldown.cooldown(it) })
        assertEquals(30, RuleConstants.COMMIT_COOLDOWN_BASE_SECONDS)
        assertEquals(15 * 60, RuleConstants.COMMIT_COOLDOWN_CAP_SECONDS)
    }

    @Test
    fun backgroundPausesTheCount() {
        val run = CooldownRun(step = 1, duration = 60, startedAt = TS.now)
        assertTrue(run.isRunning)
        val left = run.leave(TS.now + 20.seconds)
        assertFalse(left.isRunning)
        // Five minutes away: nothing counted.
        assertEquals(40, left.remainingSeconds(TS.now + 20.seconds + 5.minutes))
        assertFalse(left.isFinished(TS.now + 1.hours))
    }

    @Test
    fun backWithinTenMinutesContinues() {
        val left = CooldownRun(step = 2, duration = 120, startedAt = TS.now).leave(TS.now + 50.seconds)
        val back = TS.now + 50.seconds + 10.minutes // exactly 10 min: still goes on
        assertFalse(left.restartsOnReturn(back))
        val run = left.resume(back)
        assertEquals(70, run.remainingSeconds(back))
        assertEquals(0, run.remainingSeconds(back + 70.seconds))
    }

    @Test
    fun backAfterMoreThanTenMinutesRestartsTheSameStep() {
        val left = CooldownRun(step = 3, duration = 240, startedAt = TS.now).leave(TS.now + 200.seconds)
        val back = TS.now + 201.seconds + 10.minutes
        assertTrue(left.restartsOnReturn(back))
        val run = left.resume(back)
        assertEquals(3, run.step)
        assertEquals(240, run.duration)
        assertEquals(240, run.remainingSeconds(back))
    }

    @Test
    fun readyAtAssumesTheAppStaysInFront() {
        val run = CooldownRun(step = 0, duration = 30, startedAt = TS.now)
        assertEquals(TS.now + 30.seconds, run.readyAt(TS.now + 10.seconds))
        val left = run.leave(TS.now + 10.seconds)
        // Still away: the 20 s left start only once the app is back.
        assertEquals(TS.now + 90.seconds, left.readyAt(TS.now + 70.seconds))
        // Away for too long: the full wait again.
        val late = TS.now + 10.seconds + 11.minutes
        assertEquals(late + 30.seconds, left.readyAt(late))
    }

    @Test
    fun runtimeResumesTheSameStepWhenTheWaitIsStartedAgain() {
        val module = TS.module(ModuleSlot.GAMING)
        val back = TS.now + 5.minutes
        val runtime = TS.runtime(module)
            .startCommitCooldown(module, TS.now)
            .leaveCommitCooldown(TS.now + 10.seconds)
            .startCommitCooldown(module, back)
        assertEquals(20, runtime.cooldown?.remainingSeconds(back))
    }

    /** Without the two shield numbers of Swift: they belong to iPhone-only mechanisms. */
    @Test
    fun stepOneValuesComeFromRuleConstants() {
        assertEquals(10, RuleConstants.NUDGE_SESSION_MINUTES)
        assertEquals(10, RuleConstants.COMMIT_SESSION_MAX_MINUTES)
        assertEquals(5, RuleConstants.COMMIT_EXTENSION_MINUTES)
        assertEquals(15, RuleConstants.COMMIT_REASON_MINIMUM_CHARACTERS)
        assertEquals(8, RuleConstants.NUDGE_PAUSE_DEFAULT_SECONDS)
        assertEquals(10.minutes, RuleConstants.commitCooldownResumeWindow)
    }
}
