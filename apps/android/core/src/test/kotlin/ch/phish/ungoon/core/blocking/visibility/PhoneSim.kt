package ch.phish.ungoon.core.blocking.visibility

import ch.phish.ungoon.core.blocking.SystemFacts

/**
 * A small stand-in for the phone and the service: it keeps two clocks, reports events with a delay, polls every
 * 500 ms and carries out the actions. It does **not** decide what the blocked app does when it is covered; each test
 * says that with [onCoverDrawn], in the order the emulator showed (a1-spike.md, section 10).
 */
class PhoneSim(startElapsed: Long = 1_000_000) {
    private var loop = BlockLoop()
    var elapsed = startElapsed
        private set
    private var wallOffset = 1_800_000_000_000
    val wall get() = elapsed + wallOffset

    var blocked = setOf<String>()
    var hasExtraDisplay = false
    var isUnlocked = true
    var canRead = true
    var installedAt = emptyMap<String, Long>()

    /** Everything that handles HOME, the way the system lists it. */
    var homeHandlers = setOf(HOME)
    var phoneApps = emptySet<String>()

    /** False = the system refuses our activity (the app is pinned). */
    var isActivityAllowed = true
    var isOverlayShown = false
        private set
    var isActivityUp = false
        private set
    private var drawnAt: Long? = null

    /** What the app does once our activity is on top. */
    var onCoverDrawn: () -> Unit = {}

    /** What happens when the app's launcher activity is started. */
    var onReopen: () -> Unit = {}

    val actions = mutableListOf<Pair<Long, BlockAction>>()
    private val stored = mutableListOf<UsageSignal>()
    private val later = mutableListOf<Pair<Long, () -> Unit>>()
    private var nextPoll = startElapsed
    private var isScreenOn = true

    fun after(ms: Long, block: () -> Unit) {
        later += (elapsed + ms) to block
    }

    fun event(type: SignalType, pkg: String = "", activity: String = "$pkg.Main", instance: Int? = null) {
        stored += UsageSignal(type, wall, pkg, if (pkg.isEmpty()) "" else activity, instance)
    }

    fun resumed(pkg: String) = event(SignalType.RESUMED, pkg)
    fun paused(pkg: String) = event(SignalType.PAUSED, pkg)
    fun stopped(pkg: String) = event(SignalType.STOPPED, pkg)

    /** An ordinary change from one app to the next: pause, resume, and the stop half a second later. */
    fun switch(from: String, to: String) {
        paused(from)
        run(90)
        resumed(to)
        after(600) { stopped(from) }
    }

    fun screen(on: Boolean) {
        isScreenOn = on
        event(if (on) SignalType.SCREEN_ON else SignalType.SCREEN_OFF)
        if (on) nextPoll = elapsed
    }

    /** The system moves the times of its stored events with the clock. */
    fun moveClock(ms: Long) {
        wallOffset += ms
        val moved = stored.map { it.copy(at = it.at + ms) }
        stored.clear()
        stored += moved
    }

    /** The service was killed and started again: its covers are gone, the events are not. */
    fun restartService() {
        loop = BlockLoop()
        isOverlayShown = false
    }

    val notCovered get() = loop.notCovered

    fun close() {
        loop.closeRequested(LoopClock(wall, elapsed))
        isOverlayShown = false
        if (isActivityUp) leaveActivity(HOME)
    }

    /** Our own picture-in-picture window pushed the other one out. */
    fun smallWindowsEnded() = loop.smallWindowsEnded(LoopClock(wall, elapsed))

    /** Home button. */
    fun home() {
        if (isActivityUp) leaveActivity(HOME)
    }

    fun leaveActivity(to: String) {
        isActivityUp = false
        paused(OWN)
        resumed(to)
        after(600) {
            if (!isActivityUp) {
                drawnAt = null
                stopped(OWN)
            }
        }
    }

    fun run(ms: Long) {
        val end = elapsed + ms
        while (elapsed < end) {
            elapsed += 10
            later.filter { it.first <= elapsed }.also(later::removeAll).forEach { it.second() }
            if (isScreenOn && elapsed >= nextPoll) {
                nextPoll = elapsed + 500
                poll()
            }
        }
    }

    private fun poll() {
        val clock = LoopClock(wall, elapsed)
        val window = loop.nextRead(clock)
        // Events are about 150 ms late.
        val signals = stored.filter { it.at in window.fromMs..minOf(window.toMs, wall - 150) }
        val input = LoopInput(
            clock, signals.takeIf { canRead }, blocked,
            SystemFacts(OWN, homeHandlers, phoneApps),
            CoverState(isOverlayShown, isActivityUp, drawnAt), hasExtraDisplay, isUnlocked, installedAt,
        )
        for (action in loop.step(input)) {
            actions += elapsed to action
            perform(action)
        }
    }

    private fun perform(action: BlockAction) {
        when (action) {
            is BlockAction.ShowCover -> {
                isOverlayShown = true
                startActivity(action.isAfresh)
            }
            is BlockAction.RetryActivity -> startActivity(action.isAfresh)
            is BlockAction.ReopenApp -> after(200) {
                if (isActivityUp) {
                    isActivityUp = false
                    paused(OWN)
                }
                onReopen()
            }
            is BlockAction.TakeDownCover -> {
                isOverlayShown = false
                if (action.closeActivity && isActivityUp) leaveActivity(HOME)
            }
            is BlockAction.OfferWayOut, is BlockAction.ReportNotCovered -> Unit
        }
    }

    private fun startActivity(isAfresh: Boolean) {
        if (!isActivityAllowed || isActivityUp && !isAfresh) return
        after(300) {
            if (isActivityUp && !isAfresh) return@after
            isActivityUp = true
            drawnAt = null
            onCoverDrawn()
            resumed(OWN)
            after(250) { if (isActivityUp) drawnAt = elapsed }
        }
    }

    /** The usual reaction of an app in front: paused at once, stopped when our activity is drawn. */
    fun victimStopsWhenCovered() {
        onCoverDrawn = {
            paused(VICTIM)
            after(700) { stopped(VICTIM) }
        }
    }

    val isCovered get() = isOverlayShown || isActivityUp

    /** [run], with a look at [check] after every poll. */
    fun runChecking(ms: Long, check: () -> Unit) = repeat((ms / 500).toInt()) {
        run(500)
        check()
    }

    inline fun <reified T : BlockAction> count(): Int = actions.count { it.second is T }

    inline fun <reified T : BlockAction> firstAt(): Long? = actions.firstOrNull { it.second is T }?.first

    fun reports(): List<NotCoveredReason> =
        actions.mapNotNull { (it.second as? BlockAction.ReportNotCovered)?.reason }

    companion object {
        const val VICTIM = "com.example.victim"
        const val OTHER = "com.example.other"
        const val HOME = "com.example.launcher"
        const val DIALER = "com.example.dialer"
        const val SETTINGS = "com.android.settings"
        const val OWN = "ch.phish.ungoon"
    }
}
