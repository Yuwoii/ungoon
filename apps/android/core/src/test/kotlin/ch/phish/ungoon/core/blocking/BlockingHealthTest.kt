package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.rules.SnapshotJson
import ch.phish.ungoon.core.seconds
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** The state table of map-ios 7.5: what is shown, and whether the partner hears of it. */
class BlockingHealthTest {
    private val fine = BlockingFacts(
        isUnlockedSinceBoot = true,
        usageAccess = true,
        overlay = true,
        isServiceRunning = true,
    )
    private val start = Duration.ofHours(3)

    private fun evaluate(facts: BlockingFacts, watch: RevocationWatch = RevocationWatch(), at: Duration = start) =
        BlockingHealth.evaluate(facts, watch, at, "7")

    /** Seen for two minutes, as the service would. */
    private fun partnerHears(facts: BlockingFacts): Int {
        var watch = RevocationWatch()
        return (0..120 step 10).count {
            val status = evaluate(facts, watch, start + it.seconds)
            watch = status.watch
            status.tellPartner
        }
    }

    @Test
    fun table() {
        val rows = listOf(
            Triple(fine, BlockingNotice.NONE, 0),
            Triple(fine.copy(usageAccess = false), BlockingNotice.USAGE_ACCESS_OFF, 1),
            Triple(fine.copy(overlay = false), BlockingNotice.OVERLAY_OFF, 1),
            Triple(fine.copy(usageAccess = false, isServiceRunning = false), BlockingNotice.USAGE_ACCESS_OFF, 1),
            Triple(fine.copy(isServiceRunning = false), BlockingNotice.PAUSED, 0),
            Triple(fine.copy(isBatteryRestricted = true), BlockingNotice.PAUSED, 0),
            Triple(fine.copy(isAutostartOff = true), BlockingNotice.PAUSED, 0),
            Triple(fine.copy(isUnlockedSinceBoot = false, usageAccess = false), BlockingNotice.KEEP_LAST, 0),
            Triple(fine.copy(usageAccess = null), BlockingNotice.KEEP_LAST, 0),
            Triple(fine.copy(overlay = null), BlockingNotice.KEEP_LAST, 0),
            Triple(fine.copy(wasForceStopped = true), BlockingNotice.REPAIRED_AFTER_FORCE_STOP, 0),
            Triple(fine.copy(cannotSeeApps = true), BlockingNotice.CANNOT_SEE_APPS, 0),
            Triple(fine.copy(areNotificationsOn = false), BlockingNotice.NONE, 0),
        )
        for ((facts, notice, reports) in rows) {
            assertEquals("$facts", notice, evaluate(facts).notice)
            assertEquals("$facts", reports, partnerHears(facts))
        }
    }

    @Test
    fun notificationsOffIsAWarningNextToEverythingElse() {
        assertTrue(evaluate(fine.copy(areNotificationsOn = false)).warnNotifications)
        assertTrue(evaluate(fine.copy(areNotificationsOn = false, isServiceRunning = false)).warnNotifications)
        assertFalse(evaluate(fine.copy(areNotificationsOn = false, isUnlockedSinceBoot = false)).warnNotifications)
    }

    @Test
    fun partnerIsToldOnlyAfterTheSecondCheckAndOnlyOnce() {
        val off = fine.copy(usageAccess = false)
        val first = evaluate(off)
        assertFalse(first.tellPartner)
        assertEquals(60.seconds, first.checkAgainIn)
        val early = evaluate(off, first.watch, start + 59.seconds)
        assertFalse(early.tellPartner)
        assertEquals(1.seconds, early.checkAgainIn)
        val second = evaluate(off, early.watch, start + 60.seconds)
        assertTrue(second.tellPartner)
        assertNull(second.checkAgainIn)
        assertFalse(evaluate(off, second.watch, start + 600.seconds).tellPartner)
        // On again and off again is a new one.
        val on = evaluate(fine, second.watch, start + 700.seconds)
        assertEquals(RevocationWatch(), on.watch)
        assertEquals(60.seconds, evaluate(off, on.watch, start + 800.seconds).checkAgainIn)
    }

    @Test
    fun aShortGapIsNeverReported() {
        val first = evaluate(fine.copy(overlay = false))
        val back = evaluate(fine, first.watch, start + 30.seconds)
        assertFalse(back.tellPartner)
        assertFalse(evaluate(fine.copy(overlay = false), back.watch, start + 70.seconds).tellPartner)
    }

    /** Off for 55 s, on for a moment, off again: the short switch-offs add up, so the gap cannot be repeated for ever. */
    @Test
    fun repeatedShortSwitchOffsAddUp() {
        val off = fine.copy(usageAccess = false)
        val first = evaluate(off)
        val back = evaluate(fine, first.watch, start + 55.seconds)
        assertFalse(back.tellPartner)
        val again = evaluate(off, back.watch, start + 56.seconds)
        assertFalse(again.tellPartner)
        assertEquals(5.seconds, again.checkAgainIn)
        assertTrue(evaluate(off, again.watch, start + 61.seconds).tellPartner)
    }

    /** The second one ends before its check: the partner is told as it ends, once. */
    @Test
    fun shortSwitchOffsThatReachTheMinuteAreToldWhenTheyEnd() {
        val off = fine.copy(overlay = false)
        val first = evaluate(off)
        val back = evaluate(fine, first.watch, start + 40.seconds)
        val again = evaluate(off, back.watch, start + 50.seconds)
        val backAgain = evaluate(fine, again.watch, start + 75.seconds)
        assertTrue(backAgain.tellPartner)
        assertEquals(RevocationWatch(), backAgain.watch)
        assertFalse(evaluate(fine, backAgain.watch, start + 80.seconds).tellPartner)
    }

    /** A day later a short switch-off is forgotten. */
    @Test
    fun shortSwitchOffsAreForgottenAfterADay() {
        val off = fine.copy(usageAccess = false)
        val back = evaluate(fine, evaluate(off).watch, start + 50.seconds)
        val later = start + Duration.ofHours(25)
        val again = evaluate(off, back.watch, later)
        assertEquals(60.seconds, again.checkAgainIn)
        assertFalse(evaluate(off, again.watch, later + 59.seconds).tellPartner)
    }

    @Test
    fun theSumSurvivesBeingStored() {
        val off = fine.copy(usageAccess = false)
        val back = evaluate(fine, evaluate(off).watch, start + 50.seconds)
        val stored = SnapshotJson.decodeFromString<RevocationWatch>(SnapshotJson.encodeToString(back.watch))
        assertEquals(10.seconds, evaluate(off, stored, start + 60.seconds).checkAgainIn)
    }

    @Test
    fun unclearReadingsNeitherReportNorClear() {
        val off = fine.copy(usageAccess = false)
        val first = evaluate(off)
        val unclear = evaluate(fine.copy(usageAccess = null), first.watch, start + 90.seconds)
        assertFalse(unclear.tellPartner)
        assertEquals(first.watch, unclear.watch)
        assertTrue(evaluate(off, unclear.watch, start + 100.seconds).tellPartner)
    }

    @Test
    fun afterARebootTheWaitStartsAgain() {
        val off = fine.copy(usageAccess = false)
        val stored = SnapshotJson.encodeToString(evaluate(off).watch)
        val watch = SnapshotJson.decodeFromString<RevocationWatch>(stored)
        val rebooted = evaluate(off, watch, 30.seconds)
        assertFalse(rebooted.tellPartner)
        assertTrue(evaluate(off, rebooted.watch, 90.seconds).tellPartner)
    }

    /** The first look after the restart comes later than the first one before it, so uptime alone does not show it. */
    @Test
    fun aRebootIsNoticedByItsBootIdToo() {
        val off = fine.copy(usageAccess = false)
        val first = BlockingHealth.evaluate(off, RevocationWatch(), 40.seconds, "7")
        val rebooted = BlockingHealth.evaluate(off, first.watch, 110.seconds, "8")
        assertFalse(rebooted.tellPartner)
        assertEquals(60.seconds, rebooted.checkAgainIn)
        assertTrue(BlockingHealth.evaluate(off, rebooted.watch, 170.seconds, "8").tellPartner)
        // A report already made is not repeated only because of the restart.
        val told = BlockingHealth.evaluate(off, rebooted.watch, 170.seconds, "8").watch
        assertFalse(BlockingHealth.evaluate(off, told, 400.seconds, "9").tellPartner)
        // Stored by a build that did not write the id: uptime decides, as before.
        assertTrue(BlockingHealth.evaluate(off, first.watch.copy(bootId = null), 110.seconds, "8").tellPartner)
    }

    @Test
    fun permissionThatWasNeverGivenIsNoRevocation() {
        val setup = fine.copy(usageAccess = false, wasEverApproved = false)
        assertEquals(BlockingNotice.USAGE_ACCESS_OFF, evaluate(setup).notice)
        assertEquals(0, partnerHears(setup))
    }
}
