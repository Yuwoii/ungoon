package ch.phish.ungoon.core.blocking.visibility

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Single event sequences with exact times; the long stories are in [BlockLoopTest]. */
class VisibilityTrackerTest {
    private val tracker = VisibilityTracker()
    private val around = Surroundings(homePackages = setOf(HOME), ownPackage = OWN)

    private fun event(type: SignalType, at: Long, pkg: String = APP, activity: String = "Main", id: Int? = null) =
        UsageSignal(type, at, pkg, activity, id)

    private fun resumed(at: Long, pkg: String = APP, activity: String = "Main", id: Int? = null) =
        event(SignalType.RESUMED, at, pkg, activity, id)

    private fun paused(at: Long, pkg: String = APP, activity: String = "Main", id: Int? = null) =
        event(SignalType.PAUSED, at, pkg, activity, id)

    private fun stopped(at: Long, pkg: String = APP, activity: String = "Main", id: Int? = null) =
        event(SignalType.STOPPED, at, pkg, activity, id)

    private fun see(now: Long, vararg signals: UsageSignal, around: Surroundings = this.around) =
        tracker.update(signals.toList(), now, around)

    private fun VisibilitySnapshot.state(pkg: String = APP) = apps.firstOrNull { it.pkg == pkg }?.state

    @Test
    fun frontPausedGone() {
        assertEquals(AppState.FRONT, see(1_000, resumed(1_000)).state())
        assertEquals(AppState.PAUSED_VISIBLE, see(2_000, paused(2_000)).state())
        assertNull(see(2_700, stopped(2_600)).state())
    }

    @Test
    fun changingScreensInsideTheAppKeepsItInFront() {
        see(1_000, resumed(1_000))
        val next = see(2_700, paused(2_000), resumed(2_050, activity = "Second"), stopped(2_600))
        assertEquals(AppState.FRONT, next.state())
        assertNull(see(4_000, paused(3_500, activity = "Second"), stopped(3_900, activity = "Second")).state())
    }

    /** Rotation and the quick way back: the stop of the old window comes after the resume of the new one. */
    @Test
    fun lateStopOfTheOldWindowDoesNotEndTheNewOne() {
        see(1_000, resumed(1_000))
        val rotated = see(2_500, paused(2_000), resumed(2_100), stopped(2_400))
        assertEquals(AppState.FRONT, rotated.state())
        assertNull(see(4_000, paused(3_000), stopped(3_600)).state())
    }

    @Test
    fun windowsWithKnownIdsAreKeptApart() {
        see(1_000, resumed(1_000, id = 1))
        see(1_500, paused(1_400, id = 1))
        val both = see(8_000, resumed(8_000, id = 2))
        assertFalse(both.apps.single().mayHaveTwin)
        assertEquals(AppState.FRONT, both.state())
        val one = see(9_000, paused(8_500, id = 2), stopped(8_900, id = 2))
        assertEquals(AppState.PAUSED_VISIBLE, one.state())
        assertNull(see(10_000, stopped(9_900, id = 1)).state())
    }

    @Test
    fun aDoubtIsClearedByAnyWordOfTheApp() {
        see(3_000, resumed(1_000), resumed(3_000, HOME))
        see(4_000, paused(3_900, HOME), resumed(4_000, OTHER))
        // Within the grace period the app pauses normally: it was only late.
        assertEquals(AppState.PAUSED_VISIBLE, see(5_000, paused(4_500)).state())
        assertEquals(AppState.PAUSED_VISIBLE, see(8_000).state())
        assertNull(see(8_500, stopped(8_400)).state())
    }

    /** The home screen of a second display opens, and goes with it. Ours never moved. */
    @Test
    fun anotherHomeScreenSaysNothingAboutOurs() {
        val extra = around.copy(hasExtraDisplay = true)
        see(1_000, resumed(1_000, HOME))
        see(2_000, resumed(1_900, HOME, "Extra"), around = extra)
        see(3_000, paused(2_900, HOME, "Extra"), resumed(3_000), stopped(3_000, HOME, "Extra"), around = extra)
        see(9_000, paused(8_900), stopped(9_000), around = extra)
        val unplugged = see(60_000)
        assertNull(unplugged.frontUnknownSince)
        assertTrue(unplugged.isHomeInFront)
    }

    /** The main home screen was not in front when the display went: give it time to say so. */
    @Test
    fun anUnpluggedDisplayIsNotAnUnknownApp() {
        val extra = around.copy(hasExtraDisplay = true)
        see(1_000, resumed(1_000, HOME))
        see(2_000, paused(1_900, HOME), resumed(2_000), around = extra)
        see(3_000, paused(3_000), stopped(3_000), around = extra)
        assertNull(see(30_000).frontUnknownSince)
        assertNotNull(see(30_000 + VisibilityTimes.FRONT_UNKNOWN_MS).frontUnknownSince)
    }

    @Test
    fun homeIsInFrontOnlyWhileNothingCameAfterIt() {
        assertTrue(see(1_000, resumed(1_000, HOME)).isHomeInFront)
        assertFalse(see(2_000, paused(1_900, HOME), resumed(2_000)).isHomeInFront)
        // Crash: no pause, no stop.
        val crashed = see(3_000, resumed(3_000, HOME))
        assertTrue(crashed.isHomeInFront)
        assertNull(crashed.state())
    }

    @Test
    fun shutdownAndStartupClearEverything() {
        for (type in listOf(SignalType.SHUTDOWN, SignalType.STARTUP)) {
            assertNotNull(see(1_000, resumed(1_000)).state())
            assertNull(see(2_000, event(type, 2_000, "", "")).state())
        }
    }

    @Test
    fun noEntryLivesForever() {
        see(0, resumed(0), resumed(1, OTHER))
        assertNotNull(see(VisibilityTimes.MAX_AGE_MS - 1).state())
        assertNull(see(VisibilityTimes.MAX_AGE_MS).state())
        assertNotNull("in front, nothing came after it", see(2 * VisibilityTimes.MAX_AGE_MS).state(OTHER))
        val later = 2 * VisibilityTimes.MAX_AGE_MS
        see(later, paused(later))
        assertNull(see(later + VisibilityTimes.MAX_PAUSED_AGE_MS).state())
    }

    @Test
    fun manyUnexplainedResumesDoNotPileUp() {
        repeat(50) { see(it * 100L, resumed(it * 100L)) }
        see(6_000, paused(5_100), stopped(5_200), paused(5_300), stopped(5_400), paused(5_500), stopped(5_600))
        assertNull(see(7_000).state())
    }

    @Test
    fun nothingIsKnownBeforeTheFirstEvent() {
        val empty = see(100_000)
        assertNull(empty.frontUnknownSince)
        assertFalse(empty.isHomeInFront)
    }

    private companion object {
        const val APP = "com.example.app"
        const val OTHER = "com.example.other"
        const val HOME = "com.example.launcher"
        const val OWN = "ch.phish.ungoon"
    }
}
