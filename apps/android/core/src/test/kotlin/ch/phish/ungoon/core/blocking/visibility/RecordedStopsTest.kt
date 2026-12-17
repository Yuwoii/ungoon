package ch.phish.ungoon.core.blocking.visibility

import ch.phish.ungoon.core.blocking.SystemFacts
import ch.phish.ungoon.core.blocking.visibility.PhoneSim.Companion.HOME
import ch.phish.ungoon.core.blocking.visibility.PhoneSim.Companion.OTHER
import ch.phish.ungoon.core.blocking.visibility.PhoneSim.Companion.OWN
import ch.phish.ungoon.core.blocking.visibility.PhoneSim.Companion.VICTIM
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Two launches recorded on the Android 15 emulator in which the app stopped 2.5 to 2.7 s after our first frame. Nothing
 * was in a small window, so nothing may be reopened, whatever the moment of the poll. Times are the recorded ones.
 */
class RecordedStopsTest {
    private class Recorded(val type: SignalType, val at: Long, val readable: Long, val pkg: String, val name: String)

    private class Recording(
        val events: List<Recorded>,
        val overlayAt: Long,
        val resumedAt: Long,
        val drawnAt: Long,
        val until: Long,
    )

    /** The notification shade was pulled down at launch. */
    private val shade = Recording(
        listOf(
            Recorded(SignalType.PAUSED, 812_670, 812_909, HOME, "Launcher"),
            Recorded(SignalType.RESUMED, 814_019, 814_104, VICTIM, "Main"),
            Recorded(SignalType.PAUSED, 815_303, 815_538, VICTIM, "Main"),
            Recorded(SignalType.RESUMED, 815_313, 815_538, OWN, "Block"),
            Recorded(SignalType.STOPPED, 815_850, 816_159, HOME, "Launcher"),
            Recorded(SignalType.STOPPED, 818_198, 818_400, VICTIM, "Main"),
        ),
        overlayAt = 814_467, resumedAt = 815_319, drawnAt = 815_660, until = 820_000,
    )

    /** Opened from the Files app, inside its task. */
    private val files = Recording(
        listOf(
            Recorded(SignalType.PAUSED, 908_933, 909_072, OTHER, "Files"),
            Recorded(SignalType.RESUMED, 908_941, 909_072, "android", "Resolver"),
            Recorded(SignalType.PAUSED, 926_195, 926_482, "android", "Resolver"),
            Recorded(SignalType.RESUMED, 926_908, 927_103, VICTIM, "Second"),
            Recorded(SignalType.PAUSED, 927_512, 927_838, VICTIM, "Second"),
            Recorded(SignalType.RESUMED, 927_753, 927_838, OWN, "Block"),
            Recorded(SignalType.STOPPED, 929_469, 929_589, "android", "Resolver"),
            Recorded(SignalType.STOPPED, 929_520, 929_589, OTHER, "Files"),
            Recorded(SignalType.STOPPED, 930_176, 930_601, VICTIM, "Second"),
        ),
        overlayAt = 927_345, resumedAt = 927_666, drawnAt = 928_017, until = 932_000,
    )

    private fun actions(recording: Recording, phase: Long): List<BlockAction> {
        val loop = BlockLoop()
        val toWall = 1_800_000_000_000
        var isOverlayShown = false
        var isAskedFor = false
        val first = recording.events.first().at
        return (first + phase..recording.until step 500).flatMap { now ->
            val clock = LoopClock(now + toWall, now)
            loop.nextRead(clock)
            if (now >= recording.overlayAt && isAskedFor) isOverlayShown = true
            val cover = CoverState(
                isOverlayShown = isOverlayShown,
                isActivityResumed = now >= recording.resumedAt,
                activityDrawnAt = recording.drawnAt.takeIf { now >= it },
            )
            val signals = recording.events.filter { it.readable <= now }
                .map { UsageSignal(it.type, it.at + toWall, it.pkg, it.name) }
            loop.step(LoopInput(clock, signals, setOf(VICTIM), SystemFacts(OWN, setOf(HOME)), cover)).onEach {
                if (it is BlockAction.ShowCover) isAskedFor = true
                if (it is BlockAction.TakeDownCover) {
                    isOverlayShown = false
                    isAskedFor = false
                }
            }
        }
    }

    @Test
    fun aSlowStopIsNeverTakenForASmallWindow() {
        for ((name, recording) in mapOf("shade" to shade, "files" to files)) {
            val reopened = (0L until 500 step 10).filter { phase ->
                val actions = actions(recording, phase)
                assertTrue("$name $phase", actions.any { it is BlockAction.ShowCover })
                assertTrue("$name $phase", actions.any { it is BlockAction.TakeDownCover })
                actions.any { it is BlockAction.ReopenApp }
            }
            assertEquals(name, emptyList<Long>(), reopened)
        }
    }
}
