package ch.phish.ungoon.core.blocking.visibility

import ch.phish.ungoon.core.blocking.visibility.VisibilityTimes.CLOSE_VALID_MS
import ch.phish.ungoon.core.blocking.visibility.VisibilityTimes.COVERED_LINGER_MS
import ch.phish.ungoon.core.blocking.visibility.VisibilityTimes.GRACE_MS
import ch.phish.ungoon.core.blocking.visibility.VisibilityTimes.HOME_LEFT_MS
import ch.phish.ungoon.core.blocking.visibility.VisibilityTimes.LINGER_MS
import ch.phish.ungoon.core.blocking.visibility.VisibilityTimes.LONG_SLEEP_MS

enum class AppState {
    /** In use, alone or in split screen. */
    FRONT,

    /** Paused but not stopped: on screen in a small window or beside another app, or just on its way out. */
    PAUSED_VISIBLE,

    /** Still in use although our block screen fills the main display: it is on another one. */
    OTHER_DISPLAY,
}

data class VisibleApp(
    val pkg: String,
    val state: AppState,
    /** Since when, wall clock. */
    val since: Long,
    /** Changes whenever the app comes to the front again. */
    val appearance: Long,
    /** There may be a second window of this app that the events cannot tell apart. */
    val mayHaveTwin: Boolean = false,
    /** A mark for each of its paused windows. A window gets a new one with each event of its own. */
    val pausedWindows: Set<Long> = emptySet(),
    /** The home screen came up after it. Alone no proof: holding the recents gesture looks the same. */
    val isBeforeHome: Boolean = false,
) {
    override fun toString(): String = "VisibleApp($state since $since)"
}

/** Where things stand outside the events. Times are wall clock. */
data class Surroundings(
    /** The real home screens (`SystemFacts.launchers`), **not** everything that handles HOME. */
    val homePackages: Set<String>,
    val ownPackage: String,
    /** Since when our block activity is drawn **and fills the main display**; null = it does not. */
    val coverSince: Long? = null,
    /** A second display is connected. */
    val hasExtraDisplay: Boolean = false,
) {
    override fun toString(): String =
        "Surroundings(${homePackages.size} home apps, cover=$coverSince, extraDisplay=$hasExtraDisplay)"
}

data class VisibilitySnapshot(
    val apps: List<VisibleApp>,
    /** Apps that may still have a small window, but the events cannot tell. */
    val suspects: Set<String>,
    /** The home screen is what the user sees: nothing may cover it. */
    val isHomeInFront: Boolean,
    /** Apps that turned out to be gone without a word (crashed, killed, their display unplugged). */
    val ended: Set<String>,
    /** Since when nothing we can see is in front; null = all is well. */
    val frontUnknownSince: Long?,
) {
    override fun toString(): String = "VisibilitySnapshot(${apps.size} apps, home=$isHomeInFront)"
}

/**
 * Turns usage events into "which apps can be seen". Pure, not thread-safe; the caller names the time.
 *
 * Events lie by omission: a crash, a kill or an unplugged display sends no pause and no stop. So an entry is only a
 * claim, and it ends when something contradicts it:
 * - the home screen came to the front without the app pausing: it hides the app at once, and the next app to open ends
 *   it. (Only hides, because holding the recents gesture looks the same and the app may come back without an event.)
 * - our block screen fills the display for [GRACE_MS] and the app never paused;
 * - the display was off for a while and the app never paused;
 * - "Close" was pressed and then something else came to the front;
 * - it is simply too old.
 */
class VisibilityTracker {
    private val entries = mutableListOf<WindowEntry>()
    private val ended = mutableSetOf<String>()
    private val reopening = mutableSetOf<String>()
    private var lastOrder = 0L
    private var home: HomeVisit? = null
    private var homeLeftAt: Long? = null
    private var closedAt: Long? = null
    private var offAt: Long? = null
    private var isScreenOff = false

    /** After a long sleep: what was resumed before [offAt] must have spoken by then. */
    private var wakeCheckAt: Long? = null
    private var hadExtraDisplay = false

    /** Since when nothing is resumed; null = something is, or nothing ever was. */
    private var emptySince: Long? = null

    private fun nextOrder() = ++lastOrder

    /** Forget everything, before a replay. */
    fun reset() {
        entries.clear()
        ended.clear()
        reopening.clear()
        home = null
        homeLeftAt = null
        closedAt = null
        offAt = null
        wakeCheckAt = null
        emptySince = null
        isScreenOff = false
    }

    /** The app was uninstalled or replaced. */
    fun forget(pkg: String) {
        entries.removeAll { it.pkg == pkg }
        reopening -= pkg
    }

    /**
     * We start the app's main screen to end its small window. If the same activity answers, it **is** that window. If
     * another one does (a player is often a screen of its own), the window is still there until it stops.
     */
    fun expectFullScreen(pkg: String) {
        reopening += pkg
    }

    /** Its paused windows could not be ended. They stay known, so nobody calls the phone protected. */
    fun giveUp(pkg: String) {
        entries.filter { it.pkg == pkg && !it.isResumed }.forEach { it.isGivenUp = true }
    }

    /** It is in front, but not where our covers are. */
    fun isElsewhere(pkg: String) {
        entries.filter { it.pkg == pkg && it.isResumed }.forEach { it.isOnOtherDisplay = true }
    }

    /** "Close" or back was pressed on the block screen. */
    fun closeRequested(now: Long) {
        closedAt = now
    }

    /** [signals] oldest first and each only once. Returns what can be seen at [now]. */
    fun update(signals: List<UsageSignal>, now: Long, around: Surroundings): VisibilitySnapshot {
        ended.clear()
        for (signal in signals) {
            // Rules that depend on time passing must run at the time of the event, or a replay would miss them.
            advance(signal.at, around.hasExtraDisplay)
            apply(signal, around)
        }
        advance(now, around.hasExtraDisplay)
        checkAgainstCover(now, around)
        if (hadExtraDisplay && !around.hasExtraDisplay) displayRemoved()
        hadExtraDisplay = around.hasExtraDisplay
        return snapshot(now, around)
    }

    private fun apply(signal: UsageSignal, around: Surroundings) {
        when (signal.type) {
            SignalType.RESUMED, SignalType.PAUSED, SignalType.STOPPED ->
                if (signal.pkg in around.homePackages) applyHome(signal) else applyApp(signal, around)
            SignalType.SCREEN_OFF -> {
                offAt = signal.at
                isScreenOff = true
            }
            SignalType.SCREEN_ON -> {
                offAt?.takeIf { signal.at - it >= LONG_SLEEP_MS }?.let { off ->
                    wakeCheckAt = signal.at + GRACE_MS
                    // A small window that is still there stopped with the display and says "paused" again.
                    entries.removeAll { !it.isResumed && it.at <= off && (it.isGivenUp || it.isSuspect) }
                }
                isScreenOff = false
                emptySince = emptySince?.let { signal.at }
            }
            SignalType.SHUTDOWN, SignalType.STARTUP -> reset()
            SignalType.USER_UNLOCKED -> emptySince = emptySince?.let { signal.at }
        }
        val isEmpty = home == null && entries.none { it.isResumed }
        if (!isEmpty) emptySince = null
        // Only a pause or stop can leave the front empty; before any event we simply know nothing.
        if (isEmpty && emptySince == null && signal.type in leaving) emptySince = signal.at
    }

    private fun applyHome(signal: UsageSignal) {
        when (signal.type) {
            SignalType.RESUMED -> {
                home = HomeVisit(signal.activity, signal.at, nextOrder())
                homeLeftAt = null
                entries.filter { it.isResumed }.forEach { it.isHidden = true }
            }
            // A late stop of an earlier visit must not end this one, so only a pause counts.
            SignalType.PAUSED -> if (home?.activity == signal.activity) {
                home = null
                homeLeftAt = signal.at
            }
            else -> Unit
        }
    }

    private fun applyApp(signal: UsageSignal, around: Surroundings) {
        // Two known but different ids are never the same window.
        val mine = entries.filter {
            it.pkg == signal.pkg && it.activity == signal.activity &&
                (signal.instance == null || it.instance == null || it.instance == signal.instance)
        }
        val exact = signal.instance?.let { id -> mine.firstOrNull { it.instance == id } }
        when (signal.type) {
            SignalType.RESUMED -> {
                doubtOthers(signal, around)
                resume(signal, mine, exact)
            }
            SignalType.PAUSED -> {
                val entry = exact ?: mine.filter { it.isResumed }.maxByOrNull { it.order }
                when {
                    entry != null -> entry.paused(signal.at, nextOrder())
                    // After a long sleep a small window only says "paused". If it was on its way out, its stop follows.
                    mine.isEmpty() ->
                        entries += WindowEntry(signal).apply { paused(signal.at, nextOrder()) }
                }
            }
            SignalType.STOPPED -> {
                // Without an id, a stop belongs to a paused window, and not to the small one while there is another.
                // A window in front never stops, so then the stop is a late one of an older window.
                val entry = exact ?: mine.filter { !it.isResumed }
                    .maxWithOrNull(compareBy<WindowEntry> { !it.isSuspect && !it.isSmallWindow }.thenBy { it.order })
                entries.remove(entry)
                (mine - setOfNotNull(entry)).singleOrNull()?.takeIf { it.isResumed }?.isTwin = false
            }
            else -> Unit
        }
    }

    private fun resume(signal: UsageSignal, mine: List<WindowEntry>, exact: WindowEntry?) {
        val isReopened = reopening.remove(signal.pkg)
        if (isReopened) {
            val answered = mine.filter { !it.isResumed && it !== exact }
            // With a twin, the answer may have come from either window or from a new one.
            answered.filter { it.isTwin }.forEach { it.isSuspect = true }
            entries.removeAll(answered.filterNot { it.isTwin })
        }
        val known = exact
            ?: if (isReopened) null else mine.filter { !it.isResumed && !it.isSmallWindow && !it.isSuspect }
                .maxByOrNull { it.order }
        val entry = known ?: WindowEntry(signal).also(entries::add)
        entry.resumed(signal.at, nextOrder())
        // A small window was open, or another one never paused: two windows, or one that changed. Keep both claims.
        val others = entries.filter { it !== entry && it.pkg == signal.pkg && it.activity == signal.activity }
        if (signal.instance == null) others.forEach { it.isTwin = true }
        others.sortedByDescending { it.order }.drop(MAX_TWINS).forEach(entries::remove)
    }

    /** Something came to the front. Apps that never paused, although the home screen did come up, are over. */
    private fun doubtOthers(signal: UsageSignal, around: Surroundings) {
        val isAfterClose = signal.pkg != around.ownPackage &&
            closedAt?.let { signal.at > it && signal.at - it <= CLOSE_VALID_MS } == true
        // One half of a split screen starting something new says nothing about the other half.
        val isSplitPartner = entries.any { it.pkg == signal.pkg && it.isHidden }
        for (entry in entries) {
            if (!entry.isResumed || entry.pkg == signal.pkg || entry.doubtedUntil != null) continue
            val contradicted = isAfterClose && entry.at < (closedAt ?: 0) ||
                entry.isHidden && !isSplitPartner && !around.hasExtraDisplay
            if (contradicted) entry.doubtedUntil = signal.at + GRACE_MS
        }
    }

    private fun advance(now: Long, hasExtraDisplay: Boolean) {
        home?.let { visit ->
            if (now - visit.at >= LINGER_MS) {
                entries.filter { !it.isResumed && it.at <= visit.at }.forEach { it.isSmallWindow = true }
            }
        }
        val off = offAt
        if (off != null && wakeCheckAt?.let { now >= it } == true) {
            wakeCheckAt = null
            end { it.isResumed && it.at <= off }
            entries.removeAll { !it.isResumed && it.isTwin && it.at <= off }
        }
        end { entry -> entry.doubtedUntil?.let { now >= it } == true }
        end { it.isResumed && now - it.at >= VisibilityTimes.MAX_AGE_MS }
        entries.removeAll { !it.isResumed && now - it.at >= VisibilityTimes.MAX_PAUSED_AGE_MS }
        // With a second display the home screen on one says nothing about the app on the other.
        if (hasExtraDisplay) {
            entries.forEach { it.isHidden = false }
            leftByClose().filter { now - checkNotNull(home).at >= GRACE_MS }.forEach { it.isOnOtherDisplay = true }
        }
    }

    /** "Close" led to the home screen and the app never paused: it was not on the display that Close left. */
    private fun leftByClose(): List<WindowEntry> {
        val closed = closedAt ?: return emptyList()
        val visit = home?.takeIf { it.at >= closed && it.at - closed <= CLOSE_VALID_MS } ?: return emptyList()
        return entries.filter { it.isResumed && it.at <= closed && it.order < visit.order }
    }

    private fun checkAgainstCover(now: Long, around: Surroundings) {
        val cover = around.coverSince ?: return
        if (now - cover < GRACE_MS) return
        val untouched = entries.filter { it.at < cover }
        if (now - cover >= COVERED_LINGER_MS) {
            untouched.filter { !it.isResumed }.forEach { it.isSmallWindow = true }
        }
        if (around.hasExtraDisplay) {
            untouched.filter { it.isResumed }.forEach { it.isOnOtherDisplay = true }
        } else {
            end { it.isResumed && it in untouched }
        }
    }

    /** Its apps moved to the main display (and said so) or are gone (and did not). */
    private fun displayRemoved() {
        end { it.isOnOtherDisplay }
        home?.let { visit -> entries.filter { it.isResumed && it.order < visit.order }.forEach { it.isHidden = true } }
    }

    private fun end(isOver: (WindowEntry) -> Boolean) {
        entries.filter(isOver).forEach {
            ended += it.pkg
            entries.remove(it)
        }
    }

    private fun snapshot(now: Long, around: Surroundings): VisibilitySnapshot {
        val leftByClose = if (around.hasExtraDisplay) leftByClose() else emptyList()
        val homeOrder = home?.order ?: 0
        val apps = entries.filter { !it.isSuspect && (it.isOnOtherDisplay || it !in leftByClose) }
            .mapNotNull { entry -> stateOf(entry, now)?.let { entry.toApp(it, entry.order < homeOrder) } }
            .groupBy { it.pkg }.values
            .map { windows ->
                windows.minWith(compareBy<VisibleApp> { it.state }.thenByDescending { it.appearance })
                    .copy(pausedWindows = windows.flatMapTo(mutableSetOf()) { it.pausedWindows })
            }
        val lastFront = entries.filter { it.isResumed && !it.isHidden }.maxOfOrNull { it.order } ?: 0
        val isHome = home?.let { it.order > lastFront } == true && around.coverSince == null && !around.hasExtraDisplay
        val unknown = emptySince?.takeIf {
            !isScreenOff && around.coverSince == null && now - it >= VisibilityTimes.FRONT_UNKNOWN_MS
        }
        return VisibilitySnapshot(
            apps = apps.sortedByDescending { it.appearance },
            suspects = entries.filter { it.isSuspect }.mapTo(mutableSetOf()) { it.pkg },
            isHomeInFront = isHome,
            ended = ended - apps.mapTo(mutableSetOf()) { it.pkg },
            frontUnknownSince = unknown,
        )
    }

    private fun stateOf(entry: WindowEntry, now: Long): AppState? {
        val left = homeLeftAt
        return when {
            !entry.isResumed -> AppState.PAUSED_VISIBLE
            entry.isOnOtherDisplay -> AppState.OTHER_DISPLAY
            entry.doubtedUntil != null -> null
            entry.isHidden && (home != null || left != null && now - left < HOME_LEFT_MS) -> null
            else -> AppState.FRONT
        }
    }

    private class HomeVisit(val activity: String, val at: Long, val order: Long)

    private companion object {
        const val MAX_TWINS = 2
        val leaving = setOf(SignalType.PAUSED, SignalType.STOPPED)
    }
}
