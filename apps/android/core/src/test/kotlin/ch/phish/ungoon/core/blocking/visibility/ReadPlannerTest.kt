package ch.phish.ungoon.core.blocking.visibility

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ReadPlannerTest {
    private val planner = ReadPlanner()
    private val wall = 1_800_000_000_000

    private fun clock(passed: Long, moved: Long = 0) = LoopClock(wall + passed + moved, 1_000 + passed)

    private fun signal(at: Long) = UsageSignal(SignalType.RESUMED, at, "app", "a")

    private fun read(clock: LoopClock, vararg signals: UsageSignal): List<UsageSignal> {
        planner.next(clock)
        return planner.accept(signals.toList(), clock)
    }

    @Test
    fun theFirstReadReplays() {
        assertEquals(ReadWindow(wall - ReadPlanner.REPLAY_MS, wall + 1_000), planner.next(clock(0)))
        assertTrue(planner.isRebuild)
    }

    /** The spike's own hole: 40 s with the screen off, but only 10 s were read. */
    @Test
    fun laterReadsCoverTheWholePause() {
        read(clock(0))
        assertEquals(ReadWindow(wall - 10_000, wall + 41_000), planner.next(clock(40_000)))
        assertFalse(planner.isRebuild)
        // A failed read does not move the start.
        assertEquals(wall - 10_000, planner.next(clock(80_000)).fromMs)
    }

    @Test
    fun everyEventCountsOnceAndInOrder() {
        val first = signal(wall - 300)
        val late = signal(wall - 200)
        assertEquals(listOf(first), read(clock(0), first))
        assertEquals(listOf(late), read(clock(500), late, first))
        assertEquals(emptyList<UsageSignal>(), read(clock(1_000), first, late))
        assertEquals(listOf(signal(1), signal(2)), ReadPlanner().accept(listOf(signal(2), signal(1)), clock(0)))
    }

    @Test
    fun aMovedClockStartsOver() {
        for (moved in listOf(-30_000L, 30_000L)) {
            val fresh = ReadPlanner()
            fresh.next(clock(0))
            fresh.accept(emptyList(), clock(0))
            fresh.next(clock(500, moved = 400))
            assertFalse("a time sync is no jump", fresh.isRebuild)
            assertEquals(wall + 500 + moved - ReadPlanner.REPLAY_MS, fresh.next(clock(500, moved)).fromMs)
            assertTrue(fresh.isRebuild)
        }
    }

    @Test
    fun startingOverReadsKnownEventsAgain() {
        val known = signal(wall - 300)
        read(clock(0), known)
        planner.startOver()
        assertEquals(listOf(known), read(clock(500), known))
    }
}
