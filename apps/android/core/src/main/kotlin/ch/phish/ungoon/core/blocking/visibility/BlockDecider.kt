package ch.phish.ungoon.core.blocking.visibility

/** Why an app is not covered although it should be. Counts and reasons only may leave the phone, never the app. */
enum class NotCoveredReason {
    /** It runs on a second display; our cover only fills the main one. */
    OTHER_DISPLAY,

    /** It can be seen in a small or floating window that has not ended (yet), or we cannot tell whether one is left. */
    SMALL_WINDOW,

    /** The clock is set to before the app was installed, so the system withholds its events. */
    CLOCK,

    /** Something is in front that we get no events for: a work profile, a private space, a copied app. */
    UNKNOWN_APP,

    /** From `:blocking`: the system does not answer, or our rounds fail. Nobody is watching right now. */
    NOT_WATCHING,

    /**
     * From `:blocking`: the system keeps refusing the block activity (some makers have a switch of their own for it).
     * The overlay still covers the app, but the app runs on below, and settings can hide the overlay.
     */
    BLOCK_SCREEN_REFUSED,
}

/** What `:blocking` has to do next. All of them may be repeated and must then do no harm. */
sealed interface BlockAction {
    /**
     * Add the overlay **and** start the block activity. [isAfresh] = the app came up above our activity while that
     * stayed in front (a chat bubble): only a **new** one makes the system put the bubble away.
     */
    data class ShowCover(val pkg: String, val isAfresh: Boolean = false) : BlockAction {
        override fun toString() = "ShowCover"
    }

    /** Start the block activity again: the system refuses it silently. [isAfresh] as in [ShowCover]. */
    data class RetryActivity(val pkg: String, val isAfresh: Boolean = false) : BlockAction {
        override fun toString() = "RetryActivity"
    }

    /**
     * End the app's small window. First put it away (then call [BlockLoop.smallWindowsEnded]). [isOtherWay] = that did
     * not help, so start the app's launcher activity: it turns the window into a full one, which can be covered.
     */
    data class ReopenApp(val pkg: String, val isOtherWay: Boolean = false) : BlockAction {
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
 * latest when the home screen is in front.
 *
 * An app that stays paused without stopping is one of two things:
 * - over the home screen, or still there under our drawn activity: a **small window**. It is ended first, because the
 *   cover would only get in the way; until it is gone, it is reported.
 * - else probably lying under a dialog or a **see-through screen** of another app. Then it is covered like an app in
 *   front, and nothing else is touched: ending small windows would also end the video call of some other app.
 *
 * An app that goes on undisturbed under our drawn activity is in a **floating window** above it. The overlay stays, the
 * app is opened once (that should give it the whole screen), and it is reported until it says something.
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

        /** Until then a missing answer means nothing. */
        var answerBy = NEVER
        var reopenings = 0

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

        /** For a floating window. */
        var wasFetched = false
        var floatingCovers = 0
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

    /** The system is putting the window away: its stop is on the way, and may take longer than usual. */
    fun smallWindowsEnded(now: Long) = rounds.values.filter { it.isReopening }
        .forEach { it.answerBy = maxOf(it.answerBy, now + ENDED_ANSWER_MS) }

    fun step(input: DeciderInput): Decision {
        givenUp = mutableSetOf()
        elsewhere = mutableSetOf()
        input.cover.activityDrawnAt?.let { drawnAt = maxOf(drawnAt, it) }
        rounds.keys.retainAll(input.apps.mapTo(mutableSetOf()) { it.pkg })
        input.apps.forEach(::settle)
        val actions = buildList {
            input.apps.filter { it.state == AppState.OTHER_DISPLAY }
                .forEach { report(it.pkg, NotCoveredReason.OTHER_DISPLAY) }
            val floating = input.apps.filter { it.state == AppState.FLOATING }
            floating.forEach { report(it.pkg, NotCoveredReason.SMALL_WINDOW) }
            // The one being covered first, so two apps in split screen do not take turns.
            val front = input.apps.filter { it.state == AppState.FRONT }.ifEmpty { floating.filter { escapes(it, input) } }
            val app = front.firstOrNull { it.pkg == covering } ?: front.firstOrNull()
            if (app != null) {
                cover(app, input)
            } else {
                input.apps.filter { it.state == AppState.PAUSED_VISIBLE }.forEach { paused(it, input) }
                floating.forEach { fetch(it, input) }
                takeDownIfNeeded(input, isShowing = any { it is BlockAction.ShowCover })
            }
        }
        return Decision(actions, givenUp, elsewhere)
    }

    /** Drops what is no longer true. */
    private fun settle(app: VisibleApp) {
        val round = rounds[app.pkg] ?: return
        if (app.state != AppState.OTHER_DISPLAY) round.reported -= NotCoveredReason.OTHER_DISPLAY
        if (app.state == AppState.FLOATING) return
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
        // It came to the front after our first frame, and we were not even paused: it lies above us.
        val isAbove = app.state == AppState.FRONT && state.isActivityResumed &&
            state.activityDrawnAt?.let { app.since > it } == true
        // Our activity is on top; the app's own events just have not arrived yet.
        if (state.isActivityResumed && (state.fillsDisplay || state.isOverlayShown) && !isAbove) {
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
            if (app.state == AppState.FLOATING) round.floatingCovers++
        }
        covering = app.pkg
        activityFor = app.pkg
        val pause = if (round.starts < PATIENCE) RETRY_MS else SLOW_RETRY_MS
        when {
            !state.isOverlayShown && (isNew || now - round.shownAt >= RETRY_MS) -> {
                add(BlockAction.ShowCover(app.pkg, isAbove))
                round.shownAt = now
            }
            now - round.startedAt >= pause -> add(BlockAction.RetryActivity(app.pkg, isAbove))
            else -> return
        }
        round.startedAt = now
        round.starts++
        if (round.starts == PATIENCE) add(BlockAction.OfferWayOut(app.pkg))
    }

    /**
     * Neither our activity nor a place that stays free is in front: another app is, below the floating window. After a
     * few covers without a word from it we may well be wrong, and then the phone must stay usable.
     */
    private fun escapes(app: VisibleApp, input: DeciderInput) =
        !input.cover.isActivityResumed && !input.isHomeInFront && !input.isPhoneInFront &&
            (covering == app.pkg || (rounds[app.pkg]?.floatingCovers ?: 0) < MAX_FLOATING_COVERS)

    private fun MutableList<BlockAction>.fetch(app: VisibleApp, input: DeciderInput) {
        val round = rounds.getOrPut(app.pkg, ::Round)
        // Only behind the overlay, so nothing of the app is seen. Not over a screen that our own button opened.
        val isHidden = input.cover.isActivityResumed && input.cover.isOverlayShown
        if (round.wasFetched || !isHidden || !input.canReopen || input.isPhoneInFront) return
        round.wasFetched = true
        add(BlockAction.ReopenApp(app.pkg, isOtherWay = true))
    }

    private fun MutableList<BlockAction>.paused(app: VisibleApp, input: DeciderInput) {
        val now = input.nowMs
        val round = rounds.getOrPut(app.pkg, ::Round)
        // Right after a start the app may need seconds to report its stop, so count from our first frame.
        val isStarting = !input.isHomeInFront && drawnAt < round.startedAt && now - round.startedAt < START_MS
        val isGlass = !app.isSmallWindow && !input.isHomeInFront && !input.cover.isActivityResumed &&
            !round.isReopening && !round.isGivenUp
        val linger = when {
            input.cover.isActivityResumed -> VisibilityTimes.COVERED_LINGER_MS
            isGlass -> VisibilityTimes.GLASS_MS
            else -> VisibilityTimes.LINGER_MS
        }
        if (isStarting || app.isLeaving || now - maxOf(app.since, drawnAt) < linger) return
        when {
            !isGlass || input.isPhoneInFront -> smallWindow(app, round, input)
            // Right after a long sleep, its stop may only not have been read yet.
            input.canReopen -> cover(app, input)
        }
    }

    private fun MutableList<BlockAction>.smallWindow(app: VisibleApp, round: Round, input: DeciderInput) {
        val now = input.nowMs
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
            if (now < round.answerBy) return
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
            // Perhaps we are wrong and a dialog lies over it. Then covering is right and reopening does nothing.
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
                // Ending it takes seconds in which it can be seen, unless the overlay is up. And with a twin, the
                // events cannot tell whether both windows are gone afterwards.
                if (!input.cover.isOverlayShown || app.mayHaveTwin) reportWindow(app, round)
            }
        }
    }

    private fun MutableList<BlockAction>.reopen(app: VisibleApp, round: Round, now: Long) {
        round.reopenedAt = now
        round.answerBy = now + REOPEN_ANSWER_MS
        round.isReopening = true
        round.tried = app.pausedWindows
        add(BlockAction.ReopenApp(app.pkg, isOtherWay = round.reopenings++ % 2 == 1))
    }

    private fun MutableList<BlockAction>.reportWindow(app: VisibleApp, round: Round) {
        round.open = app.pausedWindows
        report(app.pkg, NotCoveredReason.SMALL_WINDOW)
    }

    private fun MutableList<BlockAction>.takeDownIfNeeded(input: DeciderInput, isShowing: Boolean) {
        val pkg = covering
        if (isShowing) return
        val isLeaving = input.apps.any {
            it.pkg == pkg && when (it.state) {
                AppState.PAUSED_VISIBLE -> !isGivenUp(it)
                AppState.FLOATING -> input.cover.isActivityResumed
                else -> false
            }
        }
        if (isLeaving && !input.isHomeInFront && !input.isPhoneInFront) return
        val behind = activityFor
        val isElsewhere = input.apps.any { it.pkg == behind && it.state == AppState.OTHER_DISPLAY }
        val isPointless = behind != null && input.cover.isActivityResumed &&
            (behind in givenUp && isSilent(behind) || isElsewhere)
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

        /** Seen: 3.1 s between our small window and the stop of the other one (API 37 emulator under load). */
        const val ENDED_ANSWER_MS = 8_000L
        const val MAX_REOPEN_PAUSE_MS = 60_000L
        const val MAX_LATE_PAUSE_MS = 15 * 60_000L
        const val MAX_UNANSWERED = 2
        const val MAX_FLOATING_COVERS = 3
    }
}
