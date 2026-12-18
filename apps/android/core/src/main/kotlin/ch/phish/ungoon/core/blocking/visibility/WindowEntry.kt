package ch.phish.ungoon.core.blocking.visibility

/** One window as far as the events tell. Every new event of its own clears all doubts about it. */
internal class WindowEntry(signal: UsageSignal) {
    val pkg = signal.pkg
    val activity = signal.activity
    val instance = signal.instance

    var isResumed = true
        private set

    /** Time of its last event. */
    var at = signal.at
        private set
    var order = 0L
        private set
    private var appearance = 0L

    /** The home screen came up and this one never paused. */
    var isHidden = false

    /** Since when it is paused over the home screen. An app on its way out stops soon, also when that was left again. */
    var overHomeSince: Long? = null

    /** Paused under something that fills the screen, for long: a small window, not one on its way out. */
    var isSmallWindow = false
    var isOnOtherDisplay = false

    /** In use although our block screen fills the display: a maker's floating window. It stays above full screens. */
    var isFloating = false

    /** Cannot be told apart from another window of the same activity. */
    var isTwin = false

    /** A twin that the last reopening may or may not have ended. Reported, but not acted on: nothing can tell. */
    var isSuspect = false

    /** Could not be ended. Stays reported until something settles it. */
    var isGivenUp = false

    /** Contradicted; over at this time unless it speaks up. */
    var doubtedUntil: Long? = null

    /** It came back while a stop was still due: until then a stop may be the late one of the window before it. */
    private var stopDueUntil: Long? = null

    /** A stop now can only mean that this window is dead: one in front is always paused first. */
    fun isEndedByStop(at: Long): Boolean = isResumed && stopDueUntil.let { it == null || at > it }

    fun lateStopCame() {
        stopDueUntil = null
    }

    fun resumed(at: Long, order: Long) {
        stopDueUntil = if (isResumed) null else at + VisibilityTimes.STOP_DUE_MS
        touched(at, order)
        isResumed = true
        appearance = order
    }

    fun paused(at: Long, order: Long) {
        touched(at, order)
        isResumed = false
    }

    private fun touched(at: Long, order: Long) {
        this.at = at
        this.order = order
        isHidden = false
        overHomeSince = null
        isSmallWindow = false
        isOnOtherDisplay = false
        isFloating = false
        isSuspect = false
        isGivenUp = false
        doubtedUntil = null
    }

    fun toApp(state: AppState, isBeforeHome: Boolean) = VisibleApp(
        pkg = pkg,
        state = state,
        since = at,
        appearance = appearance,
        mayHaveTwin = isTwin,
        pausedWindows = if (isResumed) emptySet() else setOf(order),
        isSmallWindow = isSmallWindow,
        isLeaving = !isSmallWindow && overHomeSince != null,
        isBeforeHome = isBeforeHome,
    )
}
