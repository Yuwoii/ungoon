package ch.phish.ungoon.core.blocking.visibility

import kotlin.math.abs

/** What to ask the system for: `queryEvents(fromMs, toMs)`. */
data class ReadWindow(val fromMs: Long, val toMs: Long)

/**
 * Decides which events to read and drops the ones already seen.
 *
 * - The first read replays [REPLAY_MS], so an app that is already in front is found.
 * - Every later read starts where the last one ended, **however long ago that was**: events that fell into a time with
 *   the screen off are not lost (the spike only looked back 10 s).
 * - When the clock was moved, the system rewrites the times of its stored events. Old and new times do not mix, so
 *   everything is read again from the start ([isRebuild]).
 */
internal class ReadPlanner {
    private var last: LoopClock? = null
    private var window: ReadWindow? = null
    private val seen = LinkedHashSet<UsageSignal>()

    /** The coming read starts from nothing: the tracker has to be emptied first. */
    var isRebuild = true
        private set

    fun next(clock: LoopClock): ReadWindow {
        val previous = last
        if (previous == null || abs(drift(previous, clock)) > CLOCK_JUMP_MS) isRebuild = true
        val from = if (isRebuild || previous == null) clock.wallMs - REPLAY_MS else previous.wallMs - OVERLAP_MS
        return ReadWindow(from, clock.wallMs + AHEAD_MS).also { window = it }
    }

    /** The read worked: returns what is new, oldest first. */
    fun accept(signals: List<UsageSignal>, clock: LoopClock): List<UsageSignal> {
        if (isRebuild) seen.clear()
        isRebuild = false
        last = clock
        val from = window?.fromMs ?: Long.MIN_VALUE
        seen.removeAll { it.at < from }
        return signals.filter(seen::add).sortedBy { it.at }
    }

    /** The read failed, or the events cannot be trusted any more. */
    fun startOver() {
        isRebuild = true
    }

    private fun drift(a: LoopClock, b: LoopClock) = (b.wallMs - b.elapsedMs) - (a.wallMs - a.elapsedMs)

    companion object {
        const val REPLAY_MS = VisibilityTimes.MAX_AGE_MS
        const val OVERLAP_MS = 10_000L
        const val AHEAD_MS = 1_000L

        /** Time sync corrects by less than this between two reads. */
        const val CLOCK_JUMP_MS = 1_500L
    }
}
