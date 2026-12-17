package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.seconds
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

/** Commit open gate (issue 11 §3): the wait **and** 15 characters. Twin of Swift `CommitOpenGateTests`. */
class CommitOpenGateTest {
    private val start = Instant.ofEpochSecond(1_800_000_000)
    private val reason = "ranked match with Tim"
    private val module = Module(ModuleSlot.GAMING, level = Level.COMMIT)
    private val wait = RuleConstants.COMMIT_COOLDOWN_BASE_SECONDS.seconds
    private val window = RuleConstants.commitCooldownResumeWindow
    private val fresh = TS.runtime(module, start, TS.calendar("UTC"))
    private val started = fresh.startCommitCooldown(module, start)

    private fun ModuleRuntime.blockers(reason: String, now: Instant) = commitOpenBlockers(reason, now)

    /** No wait started: blocked, whatever the reason. */
    @Test
    fun notStarted() {
        assertEquals(listOf(CommitOpenBlocker.WaitNotStarted), fresh.blockers(reason, start))
        assertFalse(fresh.canCompleteCommitOpen(reason, start))
    }

    /** Open is blocked until both conditions hold. */
    @Test
    fun bothConditions() {
        val tooShort = CommitOpenBlocker.ReasonTooShort(RuleConstants.COMMIT_REASON_MINIMUM_CHARACTERS)
        assertEquals(listOf(CommitOpenBlocker.WaitRunning(30), tooShort), started.blockers("", start))
        // Reason done during the wait: only the wait is missing.
        assertEquals(
            listOf(CommitOpenBlocker.WaitRunning(20)),
            started.blockers(reason, start + 10.seconds),
        )
        assertFalse(started.canCompleteCommitOpen(reason, start + wait - 1.seconds))
        // Wait over, 14 characters after trimming: only the reason is missing.
        assertEquals(listOf(tooShort), started.blockers("  12345678901234  ", start + wait))
        assertTrue(started.canCompleteCommitOpen(reason, start + wait))
    }

    /** The gate agrees with `completeCommitOpen`. */
    @Test
    fun agreesWithTheOpen() {
        assertNotNull(started.completeCommitOpen(module, reason, start + 5.seconds).errorOrNull)
        val ready = start + wait
        assertTrue(started.canCompleteCommitOpen(reason, ready))
        val opened = started.completeCommitOpen(module, reason, ready).value
        // The step is used: the next open needs its own wait.
        assertEquals(listOf(CommitOpenBlocker.WaitNotStarted), opened.blockers(reason, ready))
    }

    /** The wait does not count while away, so the gate stays closed. */
    @Test
    fun awayDoesNotCount() {
        val away = started.leaveCommitCooldown(start + 10.seconds)
        assertFalse(away.canCompleteCommitOpen(reason, start + 300.seconds))
    }

    /** The typed reason is kept exactly as long as the wait. */
    @Test
    fun draftLifetime() {
        assertTrue(started.keepsCommitReasonDraft(0, start + 5.seconds))
        assertFalse(started.keepsCommitReasonDraft(1, start + 5.seconds))
        val left = start + 10.seconds
        val away = started.leaveCommitCooldown(left)
        assertTrue(away.keepsCommitReasonDraft(0, left + window))
        assertFalse(away.keepsCommitReasonDraft(0, left + window + 1.seconds))
        // Back in time: the wait goes on, the draft stays.
        val back = away.startCommitCooldown(module, start + 60.seconds)
        assertTrue(back.keepsCommitReasonDraft(0, start + 60.seconds))
        // The open uses the step: the draft goes.
        val ready = start + 60.seconds + wait
        assertFalse(back.completeCommitOpen(module, reason, ready).value.keepsCommitReasonDraft(0, ready))
        assertFalse(fresh.keepsCommitReasonDraft(0, start))
    }
}
