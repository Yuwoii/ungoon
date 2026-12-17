package ch.phish.ungoon.core.blocking.visibility

/** Why an app is not covered although it should be. Counts and reasons only may leave the phone, never the app. */
enum class NotCoveredReason {
    /** It runs on a second display; our cover only fills the main one. */
    OTHER_DISPLAY,

    /** We could not end its small window, or could not tell whether one is left. */
    SMALL_WINDOW,

    /** The clock is set to before the app was installed, so the system withholds its events. */
    CLOCK,

    /** Something is in front that we get no events for: a work profile, a private space, a copied app. */
    UNKNOWN_APP,
}

/** What `:blocking` has to do next. All of them may be repeated and must then do no harm. */
sealed interface BlockAction {
    /** Add the overlay **and** start the block activity. */
    data class ShowCover(val pkg: String) : BlockAction {
        override fun toString() = "ShowCover"
    }

    /** Start the block activity again: the system refuses it silently. */
    data class RetryActivity(val pkg: String) : BlockAction {
        override fun toString() = "RetryActivity"
    }

    /** Start the app's launcher activity: that turns its small window into a full one, which can be covered. */
    data class ReopenApp(val pkg: String) : BlockAction {
        override fun toString() = "ReopenApp"
    }

    /** Remove the overlay. [closeActivity] = also finish the block activity: it stands in front of nothing. */
    data class TakeDownCover(val closeActivity: Boolean) : BlockAction

    /**
     * The block activity is refused again and again, so "Close" cannot work either (a pinned app). Show on the overlay
     * how to get out: unpin the app.
     */
    data class OfferWayOut(val pkg: String) : BlockAction {
        override fun toString() = "OfferWayOut"
    }

    /** Say that this is not covered. Once per occasion. [pkg] is null when we cannot know it. */
    data class ReportNotCovered(val pkg: String?, val reason: NotCoveredReason) : BlockAction {
        override fun toString() = "ReportNotCovered($reason)"
    }
}

/** The state of our own two covers. Times are `elapsedRealtime`. */
data class CoverState(
    val isOverlayShown: Boolean = false,
    /** Between onResume and onPause. */
    val isActivityResumed: Boolean = false,
    /** First frame after the last `onResume`; null again from `onStop` on. */
    val activityDrawnAt: Long? = null,
    /** Not in a window of its own (`!isInMultiWindowMode`). */
    val fillsDisplay: Boolean = true,
)

internal data class DeciderInput(
    val nowMs: Long,
    /** Blocked apps only, with `since` moved to `elapsedRealtime`. */
    val apps: List<VisibleApp>,
    val ended: Set<String>,
    val isHomeInFront: Boolean,
    val cover: CoverState,
    /** Not while the lock screen is up. */
    val canReopen: Boolean = true,
    /** A call or the emergency screen is in front: nothing may be started on top of it. */
    val isPhoneInFront: Boolean = false,
) {
    override fun toString() = "DeciderInput(${apps.size} apps)"
}

/** For the tracker: [givenUp] = `giveUp`, [elsewhere] = `isElsewhere`, [reopening] = `expectFullScreen`. */
internal data class Decision(
    val actions: List<BlockAction>,
    val givenUp: Set<String> = emptySet(),
    val elsewhere: Set<String> = emptySet(),
) {
    val reopening: List<String> get() = actions.filterIsInstance<BlockAction.ReopenApp>().map { it.pkg }

    override fun toString() = "Decision($actions)"
}

/**
 * Decides the next step for the blocked apps that can be seen.
 *
 * An app in front is covered by overlay and activity at once. The overlay leaves when the app has stopped, and at the
 * latest when the home screen is in front. An app that stays paused without stopping is a small window: its main
 * screen is started once, which brings it to full size, and then it is covered like any other. This does not depend on
 * our activity still being there, so going home in between does not save the window.
 *
 * A window that cannot be ended is **given up**: it causes no cover any more and is tried again only now and then, but
 * it stays in [openReports] until it says something, or the tracker drops it.
 */
internal class BlockDecider {
    private class Round {
        var appearance = -1L
        var shownAt = NEVER
        var startedAt = NEVER
        var starts = 0
        var reopenedAt = NEVER
        var isReopening = false

        /** Reopened and came to the front: proof that the window is real. */
        var answered = 0
        var unanswered = 0
        var wasCoveredInstead = false

        /** The paused windows at the last reopening. One that outlives an answer is not reached that way. */
        var tried = emptySet<Long>()

        /** The paused windows that were reported. */
        var open = setOf<Long>()
        var isGivenUp = false
        var lateTries = 0
        val reported = mutableSetOf<NotCoveredReason>()
    }

    private val rounds = mutableMapOf<String, Round>()
    private var covering: String? = null

    /** For whom our activity was last started: it stays up after [covering] ends and may turn out pointless later. */
    private var activityFor: String? = null
    private var drawnAt = NEVER
    private var givenUp = mutableSetOf<String>()
    private var elsewhere = mutableSetOf<String>()

    /** What was reported for apps that can still be seen. */
    val openReports: Set<NotCoveredReason> get() = rounds.values.flatMapTo(mutableSetOf()) { it.reported }

    fun reset() {
        rounds.clear()
        covering = null
        activityFor = null
    }

    fun step(input: DeciderInput): Decision {
        givenUp = mutableSetOf()
        elsewhere = mutableSetOf()
        input.cover.activityDrawnAt?.let { drawnAt = maxOf(drawnAt, it) }
        rounds.keys.retainAll(input.apps.mapTo(mutableSetOf()) { it.pkg })
        input.apps.forEach(::settle)
        val actions = buildList {
            input.apps.filter { it.state == AppState.OTHER_DISPLAY }
                .forEach { report(it.pkg, NotCoveredReason.OTHER_DISPLAY) }
            // The one being covered first, so two apps in split screen do not take turns.
            val front = input.apps.filter { it.state == AppState.FRONT }
            val app = front.firstOrNull { it.pkg == covering } ?: front.firstOrNull()
            if (app != null) {
                cover(app, input)
            } else {
                input.apps.filter { it.state == AppState.PAUSED_VISIBLE }.forEach { smallWindow(it, input) }
                takeDownIfNeeded(input, isShowing = any { it is BlockAction.ShowCover })
            }
        }
        return Decision(actions, givenUp, elsewhere)
    }

    /** Drops what is no longer true. */
    private fun settle(app: VisibleApp) {
        val round = rounds[app.pkg] ?: return
        if (app.state != AppState.OTHER_DISPLAY) round.reported -= NotCoveredReason.OTHER_DISPLAY
        round.open = round.open intersect app.pausedWindows
        if (round.open.isNotEmpty()) return
        round.reported -= NotCoveredReason.SMALL_WINDOW
        if (round.isGivenUp) {
            round.isGivenUp = false
            round.lateTries = 0
            round.unanswered = 0
            round.wasCoveredInstead = false
        }
    }

    private fun MutableList<BlockAction>.cover(app: VisibleApp, input: DeciderInput) {
        val now = input.nowMs
        val round = rounds.getOrPut(app.pkg, ::Round)
        if (round.isReopening) {
            round.isReopening = false
            round.answered++
            round.unanswered = 0
        }
        val state = input.cover
        // Our activity is on top; the app's own events just have not arrived yet.
        if (state.isActivityResumed && (state.fillsDisplay || state.isOverlayShown)) {
            covering = app.pkg
            return
        }
        // Refused again and again over the home screen. The tracker only lets that through with a second display: there
        // the app runs, and the overlay would lock the main one.
        if (app.isBeforeHome && round.starts >= PATIENCE) {
            elsewhere += app.pkg
            return
        }
        val isNew = round.appearance != app.appearance || covering != app.pkg
        if (isNew) {
            round.appearance = app.appearance
            round.starts = 0
        }
        covering = app.pkg
        activityFor = app.pkg
        val pause = if (round.starts < PATIENCE) RETRY_MS else SLOW_RETRY_MS
        when {
            !state.isOverlayShown && (isNew || now - round.shownAt >= RETRY_MS) -> {
                add(BlockAction.ShowCover(app.pkg))
                round.shownAt = now
            }
            now - round.startedAt >= pause -> add(BlockAction.RetryActivity(app.pkg))
            else -> return
        }
        round.startedAt = now
        round.starts++
        if (round.starts == PATIENCE) add(BlockAction.OfferWayOut(app.pkg))
    }

    private fun MutableList<BlockAction>.smallWindow(app: VisibleApp, input: DeciderInput) {
        val now = input.nowMs
        val round = rounds.getOrPut(app.pkg, ::Round)
        // Right after a start the app may need seconds to report its stop, so count from our first frame.
        val isStarting = !input.isHomeInFront && drawnAt < round.startedAt && now - round.startedAt < START_MS
        val since = maxOf(app.since, drawnAt)
        val linger =
            if (input.cover.isActivityResumed) VisibilityTimes.COVERED_LINGER_MS else VisibilityTimes.LINGER_MS
        if (isStarting || now - since < linger) return
        if (input.isPhoneInFront) {
            // Wait until the call is over. A reopening that the call interrupted proves nothing.
            if (round.isReopening) {
                round.isReopening = false
                round.tried = emptySet()
            }
            reportWindow(app, round)
            return
        }
        if (round.isReopening) {
            if (now - round.reopenedAt < REOPEN_ANSWER_MS) return
            round.isReopening = false
            round.unanswered++
        }
        // No sign of life, or another screen of the app answered and this one is still there.
        val isOutOfReach = round.isGivenUp || round.unanswered >= MAX_UNANSWERED ||
            round.unanswered == 0 && app.pausedWindows.any { it in round.tried }
        if (isOutOfReach && !(round.isGivenUp && round.open == app.pausedWindows)) {
            round.isGivenUp = true
            givenUp += app.pkg
            reportWindow(app, round)
        }
        when {
            round.isGivenUp -> if (input.canReopen && now - round.reopenedAt >= latePause(round)) {
                round.lateTries++
                reopen(app, round, now)
            }
            // Perhaps a dialog of another app lies over it. Then covering is right and reopening does nothing.
            round.unanswered == 1 && !round.wasCoveredInstead && !input.isHomeInFront -> {
                round.wasCoveredInstead = true
                round.shownAt = now
                round.startedAt = now
                covering = app.pkg
                activityFor = app.pkg
                add(BlockAction.ShowCover(app.pkg))
            }
            input.canReopen && now - round.reopenedAt >= reopenPause(round) -> {
                reopen(app, round, now)
                // The events cannot tell whether both windows are gone afterwards, so do not claim it.
                if (app.mayHaveTwin) reportWindow(app, round)
            }
        }
    }

    private fun MutableList<BlockAction>.reopen(app: VisibleApp, round: Round, now: Long) {
        round.reopenedAt = now
        round.isReopening = true
        round.tried = app.pausedWindows
        add(BlockAction.ReopenApp(app.pkg))
    }

    private fun MutableList<BlockAction>.reportWindow(app: VisibleApp, round: Round) {
        round.open = app.pausedWindows
        report(app.pkg, NotCoveredReason.SMALL_WINDOW)
    }

    private fun MutableList<BlockAction>.takeDownIfNeeded(input: DeciderInput, isShowing: Boolean) {
        val pkg = covering
        if (isShowing) return
        val isLeaving = input.apps.any { it.pkg == pkg && it.state == AppState.PAUSED_VISIBLE && !isGivenUp(it) }
        if (isLeaving && !input.isHomeInFront && !input.isPhoneInFront) return
        val behind = activityFor
        val isElsewhere = input.apps.any { it.pkg == behind && it.state == AppState.OTHER_DISPLAY }
        val isPointless = behind != null && input.cover.isActivityResumed &&
            (behind in input.ended || behind in givenUp && isSilent(behind) || isElsewhere)
        if (isPointless) activityFor = null
        if (input.cover.isOverlayShown || isPointless) add(BlockAction.TakeDownCover(isPointless))
        covering = null
    }

    /** It did not come to the front when it was started, so our activity stands in front of nothing. */
    private fun isSilent(pkg: String) = rounds[pkg]?.let { it.unanswered > 0 } == true

    /** None of its windows is just on its way out: covering for them leads nowhere. */
    private fun isGivenUp(app: VisibleApp) =
        rounds[app.pkg]?.let { it.isGivenUp && it.open.containsAll(app.pausedWindows) } == true

    private fun MutableList<BlockAction>.report(pkg: String, reason: NotCoveredReason) {
        if (rounds.getOrPut(pkg, ::Round).reported.add(reason)) add(BlockAction.ReportNotCovered(pkg, reason))
    }

    /** An app that always escapes into a small window is fetched back each time, but not in a tight loop. */
    private fun reopenPause(round: Round): Long =
        minOf(REOPEN_ANSWER_MS shl minOf(round.answered, 4), MAX_REOPEN_PAUSE_MS)

    /** It may be a window that plays on or an entry without one: ask again, but less and less often. */
    private fun latePause(round: Round): Long =
        minOf(MAX_REOPEN_PAUSE_MS shl minOf(round.lateTries, 4), MAX_LATE_PAUSE_MS)

    internal companion object {
        /** Far enough in the past that every pause is over, and safe to subtract. */
        private const val NEVER = Long.MIN_VALUE / 2
        const val RETRY_MS = 1_000L
        const val SLOW_RETRY_MS = 3_000L

        /** Refused starts before the way out is offered. */
        const val PATIENCE = 5

        /** A slow phone needs this long to draw the block activity. */
        const val START_MS = 4_000L
        const val REOPEN_ANSWER_MS = 4_000L
        const val MAX_REOPEN_PAUSE_MS = 60_000L
        const val MAX_LATE_PAUSE_MS = 15 * 60_000L
        const val MAX_UNANSWERED = 2
    }
}
