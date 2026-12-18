package ch.phish.ungoon.core.blocking.visibility

import ch.phish.ungoon.core.blocking.SystemFacts
import ch.phish.ungoon.core.blocking.visibility.PhoneSim.Companion.DIALER
import ch.phish.ungoon.core.blocking.visibility.PhoneSim.Companion.HOME
import ch.phish.ungoon.core.blocking.visibility.PhoneSim.Companion.OTHER
import ch.phish.ungoon.core.blocking.visibility.PhoneSim.Companion.OWN
import ch.phish.ungoon.core.blocking.visibility.PhoneSim.Companion.SETTINGS
import ch.phish.ungoon.core.blocking.visibility.PhoneSim.Companion.VICTIM
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Every hole and the lock-out of a1-spike.md section 10, played through with the event order seen there. */
class BlockLoopTest {
    private val phone = PhoneSim().apply {
        resumed(HOME)
        run(5_000)
    }

    private fun PhoneSim.openVictim() = switch(HOME, VICTIM)

    /** The app goes into a small window: paused, home screen in front, never stopped. */
    private fun PhoneSim.victimInSmallWindow() {
        openVictim()
        run(5_000)
        paused(VICTIM)
        resumed(HOME)
        run(5_000)
    }

    private fun PhoneSim.reopenGivesFullScreen() {
        onReopen = {
            paused(HOME)
            resumed(VICTIM)
            after(600) { stopped(HOME) }
            victimStopsWhenCovered()
        }
    }

    // Ordinary use

    @Test
    fun launchIsCoveredByOverlayAndActivityAndTheOverlayLeavesWhenTheAppStopped() {
        phone.blocked = setOf(VICTIM)
        phone.victimStopsWhenCovered()
        val start = phone.elapsed
        phone.openVictim()
        phone.run(5_000)
        assertTrue(checkNotNull(phone.firstAt<BlockAction.ShowCover>()) - start < 1_000)
        assertEquals(1, phone.count<BlockAction.ShowCover>())
        assertFalse(phone.isOverlayShown)
        assertTrue(phone.isActivityUp)
        assertEquals(listOf(BlockAction.TakeDownCover(closeActivity = false)), phone.actions.map { it.second }.drop(1))
        phone.close()
        phone.run(60_000)
        assertFalse(phone.isCovered)
        assertEquals(2, phone.actions.size)
    }

    @Test
    fun appThatIsNotBlockedIsLeftAloneUntilItsSessionEnds() {
        phone.openVictim()
        phone.run(600_000)
        assertTrue(phone.actions.isEmpty())
        phone.victimStopsWhenCovered()
        phone.blocked = setOf(VICTIM)
        phone.run(1_000)
        assertEquals(1, phone.count<BlockAction.ShowCover>())
        assertTrue(phone.isCovered)
    }

    @Test
    fun coverGoesWhenTheAppIsOpenedByItsGate() {
        phone.blocked = setOf(VICTIM)
        phone.isActivityAllowed = false
        phone.openVictim()
        phone.run(2_000)
        assertTrue(phone.isOverlayShown)
        phone.blocked = emptySet()
        phone.run(600)
        assertFalse(phone.isOverlayShown)
    }

    @Test
    fun quickReopeningIsCoveredEveryTime() {
        phone.blocked = setOf(VICTIM)
        phone.victimStopsWhenCovered()
        repeat(10) {
            phone.openVictim()
            phone.run(1_500)
            assertTrue("round $it", phone.isCovered)
            phone.close()
            phone.run(300)
        }
        phone.run(5_000)
        assertFalse(phone.isCovered)
    }

    @Test
    fun splitScreenIsCoveredWhileTheOtherHalfHasTheFocus() {
        phone.openVictim()
        phone.run(3_000)
        phone.resumed(OTHER)
        phone.run(3_000)
        phone.onCoverDrawn = {
            phone.paused(OTHER)
            phone.paused(VICTIM)
            phone.after(800) { phone.stopped(VICTIM); phone.stopped(OTHER) }
        }
        phone.blocked = setOf(VICTIM)
        phone.run(5_000)
        assertEquals(1, phone.count<BlockAction.ShowCover>())
        assertTrue(phone.isActivityUp)
        assertEquals(0, phone.count<BlockAction.ReopenApp>())
    }

    @Test
    fun slowStopIsNotTakenForASmallWindow() {
        phone.blocked = setOf(VICTIM)
        // Paused at once, but our first frame needs 250 ms and the stop 2.6 s.
        phone.onCoverDrawn = {
            phone.paused(VICTIM)
            phone.after(2_600) { phone.stopped(VICTIM) }
        }
        phone.openVictim()
        phone.run(8_000)
        assertEquals(0, phone.count<BlockAction.ReopenApp>())
        assertFalse(phone.isOverlayShown)
    }

    // Holes

    /** Event order recorded on API 36: the home screen reports first, then the app that shrinks over it. */
    private fun PhoneSim.secondWindowBesideSmallOne() {
        openVictim()
        run(5_000)
        resumed(HOME)
        run(50)
        paused(VICTIM)
        run(4_000)
        switch(HOME, VICTIM)
        run(3_000)
        blocked = setOf(VICTIM)
        victimStopsWhenCovered()
    }

    @Test
    fun aSmallWindowBesideASecondOneOfTheSameScreenIsNotForgotten() {
        phone.secondWindowBesideSmallOne()
        phone.onReopen = {
            phone.resumed(HOME)
            phone.smallWindowsEnded()
        }
        phone.run(20_000)
        assertEquals(1, phone.count<BlockAction.ReopenApp>())
        assertEquals(emptySet<NotCoveredReason>(), phone.notCovered)
        phone.run(60_000)
        assertEquals(1, phone.count<BlockAction.ReopenApp>())
        assertFalse(phone.isOverlayShown)
    }

    @Test
    fun aSecondSmallWindowThatCouldNotBeEndedIsReported() {
        phone.secondWindowBesideSmallOne()
        phone.onReopen = {
            phone.resumed(HOME)
            // Only the small window is left, and it never says a word again.
            phone.onCoverDrawn = {}
        }
        phone.run(60_000)
        assertEquals(setOf(NotCoveredReason.SMALL_WINDOW), phone.notCovered)
    }

    /** Times recorded on API 37: accepted after 2 s, stopped 3.1 s later. The block screen came up over the settings. */
    @Test
    fun aSmallWindowThatEndsSlowlyPutsNoBlockOverTheNextApp() {
        phone.victimInSmallWindow()
        phone.switch(HOME, SETTINGS)
        phone.blocked = setOf(VICTIM)
        phone.onReopen = {
            phone.after(2_000) { phone.smallWindowsEnded() }
            phone.after(5_100) { phone.stopped(VICTIM) }
        }
        phone.run(30_000)
        assertEquals(1, phone.count<BlockAction.ReopenApp>())
        assertEquals(0, phone.count<BlockAction.ShowCover>())
    }

    @Test
    fun endingSmallWindowsForgetsNoWindowThatWillReportItsOwnStop() {
        phone.victimInSmallWindow()
        phone.blocked = setOf(VICTIM)
        // We were told "ended", but this one says nothing: not a small window, or it is still there.
        phone.onReopen = { phone.smallWindowsEnded() }
        phone.run(60_000)
        assertTrue(phone.count<BlockAction.ReopenApp>() > 1)
        assertEquals(setOf(NotCoveredReason.SMALL_WINDOW), phone.notCovered)
    }

    /** Hole 1: the small window kept playing, because the step waited for a block activity that was gone. */
    @Test
    fun smallWindowThenHomeThenSettingsIsBroughtBackAndCovered() {
        phone.victimInSmallWindow()
        phone.reopenGivesFullScreen()
        phone.blocked = setOf(VICTIM)
        phone.run(1_000)
        assertEquals(1, phone.count<BlockAction.ReopenApp>())
        phone.run(5_000)
        assertEquals("the activity too, not only the overlay", 1, phone.count<BlockAction.ShowCover>())
        assertTrue(phone.isActivityUp)
        phone.close()
        phone.run(3_000)
        phone.switch(HOME, OTHER)
        phone.run(20_000)
        assertFalse(phone.isCovered)
        assertEquals(1, phone.count<BlockAction.ReopenApp>())
    }

    /** The exact attack: covered first, Home within 2 s, then Settings, while the window never stops. */
    @Test
    fun goingHomeBeforeTheStepDoesNotSaveTheSmallWindow() {
        phone.blocked = setOf(VICTIM)
        phone.onCoverDrawn = { phone.paused(VICTIM) }
        phone.openVictim()
        phone.run(2_000)
        assertTrue(phone.isActivityUp)
        phone.home()
        phone.run(1_000)
        assertFalse("never over the home screen", phone.isOverlayShown)
        phone.reopenGivesFullScreen()
        phone.switch(HOME, OTHER)
        phone.run(6_000)
        assertEquals(1, phone.count<BlockAction.ReopenApp>())
        assertEquals(2, phone.count<BlockAction.ShowCover>())
        assertTrue(phone.isActivityUp)
    }

    /** Hole 2: the stop of the second window cleared the entry of the first. */
    @Test
    fun secondWindowOfTheSameActivityDoesNotHideTheSmallOne() {
        phone.victimInSmallWindow()
        phone.openVictim()
        phone.run(3_000)
        phone.victimStopsWhenCovered()
        phone.blocked = setOf(VICTIM)
        phone.run(3_000)
        assertEquals(1, phone.count<BlockAction.ShowCover>())
        phone.reopenGivesFullScreen()
        phone.run(10_000)
        assertEquals(1, phone.count<BlockAction.ReopenApp>())
        // The overlay never left, because the small window was still there; only the activity starts again.
        assertEquals(1, phone.count<BlockAction.ShowCover>())
        assertEquals(1, phone.count<BlockAction.RetryActivity>())
        assertTrue(phone.isActivityUp)
        assertFalse(phone.isOverlayShown)
        // The events cannot prove that both are gone, so it says so once.
        assertEquals(listOf(NotCoveredReason.SMALL_WINDOW), phone.reports())
        phone.close()
        phone.run(60_000)
        assertFalse(phone.isCovered)
        assertEquals(1, phone.count<BlockAction.ReopenApp>())
        // And it keeps saying so, until a stop too many shows that the second one is gone.
        assertEquals(setOf(NotCoveredReason.SMALL_WINDOW), phone.notCovered)
        phone.stopped(VICTIM)
        phone.run(1_000)
        assertTrue(phone.notCovered.isEmpty())
    }

    /** Hole 3: the copy in a work profile sends no events; only the empty front gives it away. */
    @Test
    fun copyInAWorkProfileIsReportedAsUnknown() {
        phone.blocked = setOf(VICTIM)
        phone.paused(HOME)
        phone.after(2_600) { phone.stopped(HOME) }
        phone.run(4_000)
        assertTrue(phone.reports().isEmpty())
        phone.run(4_000)
        assertEquals(listOf(NotCoveredReason.UNKNOWN_APP), phone.reports())
        assertEquals(setOf(NotCoveredReason.UNKNOWN_APP), phone.notCovered)
        phone.run(60_000)
        assertEquals("once per occasion", 1, phone.reports().size)
        phone.resumed(HOME)
        phone.run(1_000)
        assertTrue(phone.notCovered.isEmpty())
    }

    @Test
    fun lockScreenIsNotAnUnknownApp() {
        phone.blocked = setOf(VICTIM)
        phone.screen(on = false)
        phone.paused(HOME)
        phone.run(300)
        phone.stopped(HOME)
        phone.run(60_000)
        phone.isUnlocked = false
        phone.screen(on = true)
        phone.run(30_000)
        phone.isUnlocked = true
        phone.run(1_000)
        phone.resumed(HOME)
        phone.run(30_000)
        assertTrue(phone.reports().isEmpty())
    }

    /** Hole 4: our activity fills the main display and the app runs on, on the other one. */
    @Test
    fun appOnASecondDisplayIsReportedAndDoesNotLockTheMainOne() {
        phone.blocked = setOf(VICTIM)
        phone.hasExtraDisplay = true
        phone.onCoverDrawn = { phone.paused(HOME) }
        phone.resumed(VICTIM)
        phone.run(5_000)
        assertEquals(1, phone.count<BlockAction.ShowCover>())
        assertEquals(listOf(NotCoveredReason.OTHER_DISPLAY), phone.reports())
        assertEquals(setOf(NotCoveredReason.OTHER_DISPLAY), phone.notCovered)
        assertFalse("the main display is free again", phone.isCovered)
        phone.run(60_000)
        assertEquals(1, phone.count<BlockAction.ShowCover>())
    }

    /** Hole 5: reinstalled, then the clock set back 2 h: the system returns nothing about the app. */
    @Test
    fun clockSetToBeforeTheInstallIsReported() {
        phone.blocked = setOf(VICTIM)
        phone.installedAt = mapOf(VICTIM to phone.wall)
        phone.run(1_000)
        assertTrue(phone.reports().isEmpty())
        phone.moveClock(-7_200_000)
        phone.run(1_000)
        assertEquals(listOf(NotCoveredReason.CLOCK), phone.reports())
        assertEquals(setOf(NotCoveredReason.CLOCK), phone.notCovered)
        phone.moveClock(7_200_000)
        phone.run(1_000)
        assertTrue(phone.notCovered.isEmpty())
    }

    @Test
    fun movedClockDoesNotStopTheBlocking() {
        phone.blocked = setOf(VICTIM)
        phone.victimStopsWhenCovered()
        for (jump in listOf(-30_000L, -600_000L, 172_800_000L)) {
            phone.moveClock(jump)
            phone.run(300)
            phone.openVictim()
            phone.run(1_500)
            assertTrue("$jump", phone.isCovered)
            phone.close()
            phone.run(5_000)
            assertFalse("$jump", phone.isCovered)
        }
    }

    // Lock-out

    @Test
    fun crashInFrontNeverCoversTheHomeScreen() {
        phone.openVictim()
        phone.run(3_000)
        phone.resumed(HOME)
        phone.run(5_000)
        phone.blocked = setOf(VICTIM)
        phone.run(20_000)
        assertTrue(phone.actions.isEmpty())
        // Nor the next app.
        phone.switch(HOME, OTHER)
        phone.run(20_000)
        assertTrue(phone.actions.isEmpty())
        // And the crashed app is blocked when it is opened again.
        phone.victimStopsWhenCovered()
        phone.switch(OTHER, VICTIM)
        phone.run(2_000)
        assertTrue(phone.isActivityUp)
    }

    /** After the crash the user opens something that sends no events: only the empty front is left. */
    @Test
    fun crashThenUnseenAppIsCoveredForSecondsAtMost() {
        phone.openVictim()
        phone.run(3_000)
        phone.stopped(VICTIM)
        phone.resumed(HOME)
        phone.run(5_000)
        phone.blocked = setOf(VICTIM)
        phone.paused(HOME)
        phone.run(10_000)
        assertFalse(phone.isCovered)
        val covers = phone.count<BlockAction.ShowCover>()
        assertTrue("$covers", covers <= 1)
        phone.run(60_000)
        assertFalse(phone.isCovered)
        assertEquals(covers, phone.count<BlockAction.ShowCover>())
    }

    @Test
    fun crashThenPowerFlickLeavesTheHomeScreenFree() {
        phone.openVictim()
        phone.run(3_000)
        phone.stopped(VICTIM)
        phone.resumed(HOME)
        phone.run(5_000)
        phone.blocked = setOf(VICTIM)
        phone.screen(on = false)
        phone.paused(HOME)
        phone.run(3_000)
        phone.screen(on = true)
        phone.run(300)
        phone.resumed(HOME)
        phone.run(1_000)
        assertFalse(phone.isOverlayShown)
        phone.run(60_000)
        assertFalse(phone.isCovered)
    }

    @Test
    fun crashIsNotBroughtBackByAServiceRestart() {
        phone.openVictim()
        phone.run(3_000)
        phone.resumed(HOME)
        phone.run(2_000)
        phone.switch(HOME, OTHER)
        phone.run(2_000)
        phone.switch(OTHER, HOME)
        phone.run(2_000)
        phone.restartService()
        phone.blocked = setOf(VICTIM)
        phone.run(20_000)
        assertTrue(phone.actions.isEmpty())
    }

    /** Recorded on API 35, 36 and 37: whatever dies in front (crash, kill, force stop) stops without a pause. */
    @Test
    fun anAppThatDiedInFrontIsGoneAtOnce() {
        phone.openVictim()
        phone.run(3_000)
        phone.stopped(VICTIM)
        phone.resumed(OTHER)
        phone.blocked = setOf(VICTIM)
        phone.run(60_000)
        assertTrue(phone.actions.isEmpty())
    }

    @Test
    fun theLateStopOfAnEarlierWindowDoesNotFreeTheApp() {
        phone.openVictim()
        phone.run(3_000)
        // Rotated: the new window is there before the old one stops.
        phone.paused(VICTIM)
        phone.resumed(VICTIM)
        phone.run(2_600)
        phone.stopped(VICTIM)
        phone.victimStopsWhenCovered()
        phone.blocked = setOf(VICTIM)
        phone.run(2_000)
        assertTrue(phone.isActivityUp)
    }

    /** If that stop were ever missing: the cover stays until "Close", and the home screen is free. */
    @Test
    fun aLostStopLeavesTheHomeScreenFree() {
        phone.openVictim()
        phone.run(3_000)
        phone.resumed(OTHER)
        phone.run(3_000)
        phone.blocked = setOf(VICTIM)
        phone.run(20_000)
        assertTrue(phone.isActivityUp)
        phone.close()
        phone.runChecking(60_000) { assertFalse(phone.isCovered) }
        // Nor is the phone taken over for ever: after a few covers of other apps it stays with the report.
        repeat(6) {
            phone.switch(HOME, OTHER)
            phone.run(20_000)
            if (phone.isActivityUp) phone.close() else phone.switch(OTHER, HOME)
            phone.run(5_000)
        }
        val covers = phone.count<BlockAction.ShowCover>()
        phone.switch(HOME, OTHER)
        phone.run(60_000)
        assertEquals(covers, phone.count<BlockAction.ShowCover>())
        assertFalse(phone.isCovered)
        assertEquals(setOf(NotCoveredReason.SMALL_WINDOW), phone.notCovered)
    }

    // Above our block screen

    /** Recorded on API 36 and 37. The bubble opens above our activity, which is not even paused. */
    @Test
    fun aBubbleTappedAgainAboveOurBlockScreenIsCoveredAgain() {
        phone.blocked = setOf(VICTIM)
        phone.victimStopsWhenCovered()
        phone.resumed(VICTIM)
        phone.run(5_000)
        assertTrue(phone.isActivityUp)
        assertFalse(phone.isOverlayShown)
        repeat(3) {
            phone.actions.clear()
            phone.resumed(VICTIM)
            phone.run(1_000)
            assertEquals("round $it", BlockAction.ShowCover(VICTIM, isAfresh = true), phone.actions.first().second)
            phone.run(5_000)
            assertFalse("put away by the new activity", phone.isOverlayShown)
            assertTrue(phone.isActivityUp)
            assertTrue(phone.notCovered.isEmpty())
        }
    }

    /** A maker's floating window (Samsung, Xiaomi): it goes on undisturbed above full screens. Not seen on a phone. */
    @Test
    fun aFloatingWindowThatNeverPausesStaysUnderTheOverlayAndIsReported() {
        phone.blocked = setOf(VICTIM)
        phone.openVictim()
        phone.run(5_000)
        phone.runChecking(60_000) {
            assertTrue(phone.isOverlayShown)
            assertEquals(setOf(NotCoveredReason.SMALL_WINDOW), phone.notCovered)
        }
        assertEquals("opened once, to get the whole screen", 1, phone.count<BlockAction.ReopenApp>())
        assertEquals(1, phone.reports().size)
        // Close always works. The window is still there, and nobody claims otherwise.
        phone.close()
        phone.runChecking(60_000) {
            assertFalse(phone.isCovered)
            assertEquals(setOf(NotCoveredReason.SMALL_WINDOW), phone.notCovered)
        }
        // Over the next app it is covered again.
        phone.switch(HOME, OTHER)
        phone.run(2_000)
        assertTrue(phone.isOverlayShown)
    }

    @Test
    fun aFloatingWindowThatGetsTheWholeScreenIsCoveredLikeAnyApp() {
        phone.blocked = setOf(VICTIM)
        phone.onReopen = {
            phone.resumed(VICTIM)
            phone.victimStopsWhenCovered()
        }
        phone.openVictim()
        phone.run(20_000)
        assertTrue(phone.isActivityUp)
        assertFalse(phone.isOverlayShown)
        assertTrue(phone.notCovered.isEmpty())
    }

    @Test
    fun closeGetsOutEvenWhenTheHomeAppIsUnknown() {
        phone.isActivityAllowed = false
        phone.blocked = setOf(VICTIM)
        phone.openVictim()
        phone.run(3_000)
        assertTrue(phone.isOverlayShown)
        // The app is dead; Close leads to a launcher we do not know.
        phone.close()
        phone.run(200)
        phone.resumed(OTHER)
        phone.run(10_000)
        assertFalse(phone.isOverlayShown)
    }

    @Test
    fun unpluggedDisplayLeavesNothingBehind() {
        phone.blocked = setOf(VICTIM)
        phone.hasExtraDisplay = true
        phone.resumed(VICTIM)
        phone.run(6_000)
        phone.hasExtraDisplay = false
        phone.run(1_000)
        val before = phone.actions.size
        phone.run(60_000)
        assertFalse(phone.isCovered)
        assertEquals(before, phone.actions.size)
        assertTrue(phone.notCovered.isEmpty())
    }

    /**
     * Recorded on API 36: unplugged, the app moves to the main display and comes up again there. The only events are
     * "home paused" and "home stopped"; the app itself says nothing at all.
     */
    @Test
    fun anAppThatMovesSilentlyFromAnUnpluggedDisplayIsCovered() {
        phone.blocked = setOf(VICTIM)
        phone.hasExtraDisplay = true
        phone.onCoverDrawn = { phone.paused(HOME) }
        phone.resumed(VICTIM)
        phone.run(8_000)
        assertEquals(setOf(NotCoveredReason.OTHER_DISPLAY), phone.notCovered)
        assertFalse(phone.isCovered)
        phone.victimStopsWhenCovered()
        phone.hasExtraDisplay = false
        phone.paused(HOME)
        phone.stopped(HOME)
        val before = phone.reports().size
        phone.run(5_000)
        assertEquals(2, phone.count<BlockAction.ShowCover>())
        assertTrue(phone.isCovered)
        phone.run(30_000)
        assertTrue(phone.isCovered)
        assertEquals(before, phone.reports().size)
        assertTrue(phone.notCovered.isEmpty())
    }

    @Test
    fun displayUnpluggedBeforeTheBlockLeavesTheHomeScreenFree() {
        phone.hasExtraDisplay = true
        phone.resumed(VICTIM)
        phone.run(3_000)
        phone.paused(HOME)
        phone.resumed(HOME)
        phone.run(3_000)
        phone.hasExtraDisplay = false
        phone.run(1_000)
        phone.blocked = setOf(VICTIM)
        phone.run(30_000)
        assertTrue(phone.actions.isEmpty())
    }

    /** The app does not answer at all. It must not stay covered, and it must not be called protected either. */
    @Test
    fun smallWindowThatCannotBeEndedStaysReportedButNeverKeepsTheOverlay() {
        phone.victimInSmallWindow()
        phone.blocked = setOf(VICTIM)
        phone.run(30_000)
        assertEquals(0, phone.count<BlockAction.ShowCover>())
        assertEquals(2, phone.count<BlockAction.ReopenApp>())
        assertEquals(listOf(NotCoveredReason.SMALL_WINDOW), phone.reports())
        phone.runChecking(600_000) {
            assertEquals(setOf(NotCoveredReason.SMALL_WINDOW), phone.notCovered)
            assertFalse(phone.isCovered)
        }
        assertTrue("tried again, but seldom", phone.count<BlockAction.ReopenApp>() in 3..7)
        assertEquals("said once", 1, phone.reports().size)
        phone.stopped(VICTIM)
        phone.run(1_000)
        assertTrue(phone.notCovered.isEmpty())
    }

    @Test
    fun rebootAndLongSleepSettleAWindowThatCouldNotBeEnded() {
        val settlings = listOf<PhoneSim.() -> Unit>(
            { event(SignalType.STARTUP) },
            { screen(on = false); run(60_000); screen(on = true); resumed(HOME) },
        )
        for (settle in settlings) {
            val phone = PhoneSim().apply { resumed(HOME); run(5_000) }
            phone.victimInSmallWindow()
            phone.blocked = setOf(VICTIM)
            phone.run(30_000)
            assertEquals(setOf(NotCoveredReason.SMALL_WINDOW), phone.notCovered)
            val reopened = phone.count<BlockAction.ReopenApp>()
            phone.settle()
            phone.run(60_000)
            assertTrue(phone.notCovered.isEmpty())
            assertEquals(reopened, phone.count<BlockAction.ReopenApp>())
        }
    }

    /** The player is a screen of its own: the launcher start answers with the main screen and the window plays on. */
    @Test
    fun playerWindowIsNotForgottenWhenTheMainScreenAnswers() {
        val player = "$VICTIM.Player"
        phone.openVictim()
        phone.run(3_000)
        phone.paused(VICTIM)
        phone.event(SignalType.RESUMED, VICTIM, player)
        phone.after(600) { phone.stopped(VICTIM) }
        phone.run(5_000)
        phone.event(SignalType.PAUSED, VICTIM, player)
        phone.resumed(HOME)
        phone.run(5_000)
        phone.reopenGivesFullScreen()
        phone.blocked = setOf(VICTIM)
        phone.run(15_000)
        assertTrue("the main screen is covered", phone.isActivityUp)
        assertFalse(phone.isOverlayShown)
        assertEquals(listOf(NotCoveredReason.SMALL_WINDOW), phone.reports())
        phone.runChecking(600_000) { assertEquals(setOf(NotCoveredReason.SMALL_WINDOW), phone.notCovered) }
        assertTrue(phone.count<BlockAction.ReopenApp>() in 3..7)
        assertEquals(1, phone.reports().size)
        phone.event(SignalType.STOPPED, VICTIM, player)
        phone.run(1_000)
        assertTrue(phone.notCovered.isEmpty())
    }

    /** The main screen replaces the player: it was a detour, not a hole. */
    @Test
    fun playerWindowThatStopsAfterTheReopenIsReportedOnlyUntilThen() {
        val player = "$VICTIM.Player"
        phone.switch(HOME, VICTIM)
        phone.run(3_000)
        phone.paused(VICTIM)
        phone.event(SignalType.RESUMED, VICTIM, player)
        phone.after(600) { phone.stopped(VICTIM) }
        phone.run(5_000)
        phone.event(SignalType.PAUSED, VICTIM, player)
        phone.resumed(HOME)
        phone.run(5_000)
        phone.onReopen = {
            phone.paused(HOME)
            phone.resumed(VICTIM)
            phone.after(1_000) { phone.event(SignalType.STOPPED, VICTIM, player) }
            phone.victimStopsWhenCovered()
        }
        phone.blocked = setOf(VICTIM)
        phone.run(60_000)
        assertEquals(1, phone.count<BlockAction.ReopenApp>())
        assertEquals("only for the second in which it could be seen", 1, phone.reports().size)
        assertTrue(phone.notCovered.isEmpty())
        assertTrue(phone.isActivityUp)
    }

    /** Settings handles HOME too (its fallback home), but it is not the home screen. */
    @Test
    fun splitScreenWithSettingsIsCoveredAlthoughSettingsHandlesHome() {
        phone.homeHandlers = setOf(HOME, SETTINGS)
        phone.blocked = setOf(VICTIM)
        phone.isActivityAllowed = false
        phone.paused(HOME)
        phone.resumed(VICTIM)
        phone.resumed(SETTINGS)
        phone.run(120_000)
        assertTrue(phone.count<BlockAction.ShowCover>() > 0)
        assertTrue(phone.isCovered)
    }

    /** Nothing may be started over a call, neither the app nor our block screen. */
    @Test
    fun smallWindowWaitsUntilTheCallIsOver() {
        phone.phoneApps = setOf(DIALER)
        phone.victimInSmallWindow()
        phone.reopenGivesFullScreen()
        phone.switch(HOME, DIALER)
        phone.run(3_000)
        phone.blocked = setOf(VICTIM)
        phone.run(60_000)
        assertFalse(phone.isCovered)
        assertEquals(0, phone.count<BlockAction.ReopenApp>())
        assertEquals(setOf(NotCoveredReason.SMALL_WINDOW), phone.notCovered)
        phone.switch(DIALER, HOME)
        phone.run(8_000)
        assertEquals(1, phone.count<BlockAction.ReopenApp>())
        assertTrue(phone.isActivityUp)
        assertTrue(phone.notCovered.isEmpty())
    }

    @Test
    fun aCallDuringTheReopenIsNotCoveredEither() {
        phone.phoneApps = setOf(DIALER)
        phone.victimInSmallWindow()
        phone.onReopen = { phone.switch(HOME, DIALER) }
        phone.blocked = setOf(VICTIM)
        phone.run(60_000)
        assertFalse(phone.isCovered)
        assertEquals(1, phone.count<BlockAction.ReopenApp>())
        assertEquals(setOf(NotCoveredReason.SMALL_WINDOW), phone.notCovered)
    }

    /** With a second display the home screen proves nothing, but there must be a way out of the overlay. */
    @Test
    fun appOnASecondDisplayIsLeftAloneAfterCloseWhenOurActivityIsRefused() {
        phone.hasExtraDisplay = true
        phone.isActivityAllowed = false
        phone.blocked = setOf(VICTIM)
        phone.resumed(VICTIM)
        phone.run(3_000)
        assertTrue(phone.isOverlayShown)
        phone.close()
        phone.resumed(HOME)
        phone.run(10_000)
        assertFalse(phone.isCovered)
        assertEquals(setOf(NotCoveredReason.OTHER_DISPLAY), phone.notCovered)
        phone.runChecking(60_000) { assertFalse(phone.isCovered) }
        assertEquals(listOf(NotCoveredReason.OTHER_DISPLAY), phone.reports())
    }

    @Test
    fun refusedActivityOverTheHomeScreenGivesUpOnASecondDisplay() {
        phone.hasExtraDisplay = true
        phone.isActivityAllowed = false
        phone.blocked = setOf(VICTIM)
        phone.resumed(VICTIM)
        phone.run(1_000)
        phone.paused(HOME)
        phone.resumed(HOME)
        phone.run(15_000)
        assertFalse(phone.isCovered)
        assertEquals(setOf(NotCoveredReason.OTHER_DISPLAY), phone.notCovered)
    }

    /** Pinned on the main display: Close leads nowhere, so the cover stays although a second display is connected. */
    @Test
    fun pinnedAppStaysCoveredWithASecondDisplay() {
        phone.openVictim()
        phone.run(3_000)
        phone.hasExtraDisplay = true
        phone.isActivityAllowed = false
        phone.blocked = setOf(VICTIM)
        phone.run(30_000)
        phone.close()
        phone.run(20_000)
        assertTrue(phone.isOverlayShown)
    }

    /** Power button at launch: pause and stop arrive while nobody reads. */
    @Test
    fun eventsDuringScreenOffAreReadLater() {
        phone.blocked = setOf(VICTIM)
        phone.isActivityAllowed = false
        phone.openVictim()
        phone.run(700)
        assertTrue(phone.isOverlayShown)
        phone.screen(on = false)
        phone.paused(VICTIM)
        phone.run(200)
        phone.stopped(VICTIM)
        phone.run(40_000)
        phone.screen(on = true)
        phone.resumed(HOME)
        phone.run(600)
        assertFalse(phone.isOverlayShown)
        phone.run(30_000)
        assertEquals(1, phone.count<BlockAction.ShowCover>())
    }

    @Test
    fun appKilledDuringALongSleepIsGoneAfterwards() {
        phone.openVictim()
        phone.run(3_000)
        phone.screen(on = false)
        phone.run(3_600_000)
        phone.screen(on = true)
        phone.resumed(OTHER)
        phone.run(5_000)
        phone.blocked = setOf(VICTIM)
        phone.run(20_000)
        assertTrue(phone.actions.isEmpty())
    }

    @Test
    fun quickPowerFlickKeepsTheAppBlocked() {
        phone.openVictim()
        phone.run(3_000)
        phone.screen(on = false)
        phone.run(400)
        phone.screen(on = true)
        phone.run(5_000)
        phone.victimStopsWhenCovered()
        phone.blocked = setOf(VICTIM)
        phone.run(1_000)
        assertTrue(phone.isCovered)
    }

    // Refused activity, permissions

    @Test
    fun pinnedAppIsCoveredAndTheWayOutIsOffered() {
        phone.openVictim()
        phone.run(3_000)
        phone.isActivityAllowed = false
        phone.blocked = setOf(VICTIM)
        phone.run(30_000)
        assertTrue(phone.isOverlayShown)
        assertEquals(1, phone.count<BlockAction.OfferWayOut>())
        // 4 more in the first seconds, then every 3 s.
        assertTrue(phone.count<BlockAction.RetryActivity>() in 10..15)
        // Close does nothing while it is pinned, and must not free the app either.
        phone.close()
        phone.run(20_000)
        assertTrue(phone.isOverlayShown)
        phone.isActivityAllowed = true
        phone.victimStopsWhenCovered()
        phone.run(6_000)
        assertTrue(phone.isActivityUp)
        assertFalse(phone.isOverlayShown)
    }

    /** Without usage access the list is empty for ever: a cover could never learn that it may go. */
    @Test
    fun lostUsageAccessTakesTheCoverDown() {
        phone.isActivityAllowed = false
        phone.blocked = setOf(VICTIM)
        phone.openVictim()
        phone.run(2_000)
        assertTrue(phone.isOverlayShown)
        phone.canRead = false
        phone.run(600)
        assertFalse(phone.isOverlayShown)
        phone.run(10_000)
        phone.canRead = true
        phone.run(600)
        assertTrue("still in front", phone.isOverlayShown)
    }

    // Reviewed behaviour around the home screen

    /** Holding the recents gesture resumes the home screen while the app stays resumed; then the user lets go. */
    @Test
    fun heldRecentsGestureDoesNotFreeTheApp() {
        phone.openVictim()
        phone.run(3_000)
        phone.resumed(HOME)
        phone.run(6_000)
        phone.paused(HOME)
        phone.run(3_000)
        phone.victimStopsWhenCovered()
        phone.blocked = setOf(VICTIM)
        phone.run(1_000)
        assertTrue(phone.isCovered)
    }

    @Test
    fun windowThatEscapesAgainAndAgainIsFetchedBackAtASlowerPace() {
        phone.victimInSmallWindow()
        phone.onReopen = {
            phone.paused(HOME)
            phone.resumed(VICTIM)
            // Covered, it makes itself small again.
            phone.onCoverDrawn = { phone.paused(VICTIM) }
        }
        phone.blocked = setOf(VICTIM)
        phone.run(300_000)
        val times = phone.actions.filter { it.second is BlockAction.ReopenApp }.map { it.first }
        assertTrue("${times.size}", times.size in 5..12)
        assertTrue(times.zipWithNext { a, b -> b - a }.last() >= 60_000)
    }

    @Test
    fun dialogOverTheAppDoesNotKeepItOpen() {
        phone.openVictim()
        phone.run(3_000)
        // A permission dialog: the app stays visible behind it, reopening it changes nothing.
        phone.paused(VICTIM)
        phone.resumed(OTHER)
        phone.run(4_000)
        phone.onCoverDrawn = {
            phone.paused(OTHER)
            phone.after(700) { phone.stopped(VICTIM); phone.stopped(OTHER) }
        }
        phone.blocked = setOf(VICTIM)
        phone.run(1_000)
        assertEquals("at once: it lies there for 4 s already", 1, phone.count<BlockAction.ShowCover>())
        phone.run(10_000)
        assertEquals("other apps keep their small windows", 0, phone.count<BlockAction.ReopenApp>())
        assertEquals(1, phone.count<BlockAction.ShowCover>())
        assertTrue(phone.isActivityUp)
        assertTrue(phone.reports().isEmpty())
    }

    /** Two starts in one call: the app, and at once a see-through screen of another app over it. */
    @Test
    fun aSeeThroughScreenOverTheAppIsCoveredWithinFourSeconds() {
        phone.blocked = setOf(VICTIM)
        repeat(4) {
            phone.actions.clear()
            phone.paused(HOME)
            phone.resumed(VICTIM)
            phone.run(60)
            phone.paused(VICTIM)
            phone.resumed(OTHER)
            phone.onCoverDrawn = {
                phone.paused(OTHER)
                phone.after(700) { phone.stopped(VICTIM); phone.stopped(OTHER) }
            }
            val start = phone.elapsed
            phone.run(15_000)
            assertTrue(checkNotNull(phone.firstAt<BlockAction.ShowCover>()) - start <= 3_700)
            assertEquals(0, phone.count<BlockAction.ReopenApp>())
            assertTrue(phone.isActivityUp)
            assertFalse(phone.isOverlayShown)
            phone.close()
            phone.run(3_000)
        }
    }

    /** An app left for another one, whose stop comes as late as ever recorded: no block screen over the next app. */
    @Test
    fun aSlowStopIsNotTakenForASeeThroughScreen() {
        phone.openVictim()
        phone.run(3_000)
        phone.paused(VICTIM)
        phone.resumed(OTHER)
        phone.after(2_700) { phone.stopped(VICTIM) }
        phone.blocked = setOf(VICTIM)
        phone.run(10_000)
        assertTrue(phone.actions.isEmpty())
    }

    /** API 36: the app had stopped under our activity, an old window of it was still on the list, and we closed. */
    @Test
    fun anOldWindowWithoutAWordDoesNotCloseOurBlockScreen() {
        phone.blocked = setOf(VICTIM)
        phone.event(SignalType.RESUMED, VICTIM, "$VICTIM.Bubble")
        phone.run(300)
        phone.resumed(HOME)
        phone.run(20_000)
        phone.victimStopsWhenCovered()
        phone.openVictim()
        phone.run(20_000)
        assertTrue(phone.isActivityUp)
        assertFalse(BlockAction.TakeDownCover(closeActivity = true) in phone.actions.map { it.second })
    }

    /** A film, or a phone that never goes dark: in front for longer than any entry lives. */
    @Test
    fun anAppInFrontForAWholeDayIsCoveredWhenItsBlockBegins() {
        phone.openVictim()
        phone.run(24 * 3_600_000)
        phone.victimStopsWhenCovered()
        phone.blocked = setOf(VICTIM)
        phone.run(1_500)
        assertTrue(phone.isActivityUp)
    }

    @Test
    fun theHomeAppAndOurselvesAreNeverCovered() {
        phone.blocked = setOf(HOME, OWN)
        phone.run(5_000)
        phone.switch(HOME, OWN)
        phone.run(5_000)
        assertTrue(phone.actions.isEmpty())
    }

    @Test
    fun uninstalledAppIsForgotten() {
        val loop = BlockLoop()
        val clock = LoopClock(1_800_000_000_000, 100_000)
        val around = LoopInput(clock, listOf(UsageSignal(SignalType.RESUMED, clock.wallMs - 500, VICTIM, "a")),
            emptySet(), SystemFacts(OWN, setOf(HOME)), CoverState())
        loop.nextRead(clock)
        assertTrue(loop.step(around).isEmpty())
        loop.appRemoved(VICTIM)
        assertTrue(loop.step(around.copy(blocked = setOf(VICTIM))).isEmpty())
    }

    @Test
    fun nothingPrintsAnAppName() {
        val pkg = VICTIM
        val clock = LoopClock(1, 1)
        val shown = listOf(
            UsageSignal(SignalType.RESUMED, 1, pkg, pkg), VisibleApp(pkg, AppState.FRONT, 1, 1),
            BlockAction.ShowCover(pkg), BlockAction.RetryActivity(pkg), BlockAction.ReopenApp(pkg),
            BlockAction.OfferWayOut(pkg), BlockAction.ReportNotCovered(pkg, NotCoveredReason.CLOCK),
            Surroundings(setOf(pkg), pkg),
            LoopInput(clock, emptyList(), setOf(pkg), SystemFacts(pkg, setOf(pkg)), CoverState()),
        )
        shown.forEach { assertFalse("$it", pkg in it.toString()) }
    }
}
