package ch.phish.ungoon.core.blocking.visibility

import ch.phish.ungoon.core.blocking.BlockPolicy
import ch.phish.ungoon.core.blocking.SystemFacts
import kotlin.math.max

/** Everything one round of the service needs, read at the same moment. */
data class LoopInput(
    val clock: LoopClock,
    /** The answer to [BlockLoop.nextRead]; **null** when the system gave none or usage access is off. */
    val signals: List<UsageSignal>?,
    /** `AppAccessRules.blockedApps`, worked out now: opens end and modules change while an app is in front. */
    val blocked: Set<String>,
    /** Read again on every change of a default app. Nothing in here is ever covered. */
    val systemFacts: SystemFacts,
    val cover: CoverState,
    val hasExtraDisplay: Boolean = false,
    /** The lock screen is gone. */
    val isUnlocked: Boolean = true,
    /** Install time (`firstInstallTime`) of the blocked apps, wall clock. */
    val installedAt: Map<String, Long> = emptyMap(),
) {
    override fun toString(): String = "LoopInput(${signals?.size} signals, ${blocked.size} blocked)"
}

/**
 * The heart of the blocking engine. **Start here** when building `:blocking`.
 *
 * ```
 * every 500 ms while the screen is on, on one worker thread; once at once on SCREEN_ON, USER_PRESENT, display changes:
 *   val clock = LoopClock(System.currentTimeMillis(), SystemClock.elapsedRealtime())
 *   val window = loop.nextRead(clock)                                // also covers the time the screen was off
 *   val signals = if (usageAccessOn()) query(window) else null       // checkOp every time: no access = an empty list
 *   loop.step(LoopInput(clock, signals, blocked, systemFacts, …)).forEach(::run)  // in this order
 * ```
 * - **blocked**: `AppAccessRules.blockedApps(states, sessions, context, systemFacts)`; what to draw:
 *   `AppAccessRules.access` for the app in the action, then `ShieldCopyRules` and `ShieldButtonPolicy`.
 * - **Cover**: keep a [CoverState] from the block activity's lifecycle and the overlay. `activityDrawnAt` is the
 *   first committed frame after each `onResume`, and null again from `onStop` on.
 * - **Close / back**: call [closeRequested], remove the overlay, go to the home screen.
 * - **Opening the app after a gate**: store the `SessionRequest`, then start the app; the next round takes the overlay
 *   down by itself.
 * - **Uninstalled or replaced app**: [appRemoved]. No entry is kept longer than 12 h, except the app in front.
 * - **After the service starts**: a new [BlockLoop]; the first read replays 12 h.
 * - **[notCovered]** feeds `BlockingFacts.cannotSeeApps` (`BlockingHealth.evaluate`). Never claim protection while it
 *   is not empty. It stays filled as long as the hole may be open: for a small window that cannot be ended until the
 *   app stops, a long sleep, a reboot or 6 h.
 * - **Cannot be seen from here at all**: which app runs in a work profile, private space or copied-app space. Only
 *   `UNKNOWN_APP` shows that something does. The overlay lands on the main display only.
 * - **Known gap, not even reported**: an app that is still in memory comes back under a see-through screen that another
 *   app opens in the same moment (one `startActivities` call). The system sends no event for it. It can be looked at
 *   (no touch reached it in the tests), for as long as the other screen stays. So never call the cover complete.
 *
 * Not thread-safe. Actions carry package names: run them, never log them (`toString` leaves the names out).
 */
class BlockLoop {
    private val planner = ReadPlanner()
    private val tracker = VisibilityTracker()
    private val decider = BlockDecider()
    private val clockReported = mutableSetOf<String>()
    private var unknownReported = false
    private var unlockedSince: Long? = null
    private var lastStep: Long? = null
    private var wokeUpAt: Long? = null

    /** What is not covered right now although it should be. */
    var notCovered: Set<NotCoveredReason> = emptySet()
        private set

    /** Which usage events to query now. */
    fun nextRead(clock: LoopClock): ReadWindow = planner.next(clock)

    fun closeRequested(clock: LoopClock) = tracker.closeRequested(clock.wallMs)

    /** The answer to [BlockAction.ReopenApp] when the small window was ended without opening the app. */
    fun smallWindowsEnded(clock: LoopClock) {
        tracker.smallWindowsEnded(clock.wallMs)
        decider.smallWindowsEnded(clock.elapsedMs)
    }

    fun appRemoved(pkg: String) = tracker.forget(pkg)

    fun step(input: LoopInput): List<BlockAction> {
        val signals = input.signals ?: return blind(input)
        if (planner.isRebuild) tracker.reset()
        val clock = input.clock
        val snapshot = tracker.update(planner.accept(signals, clock), clock.wallMs, surroundings(input))
        // The last look before anything is drawn: never the home screen, the phone, the settings or ourselves.
        val facts = input.systemFacts
        val blocked = BlockPolicy.blockable(input.blocked, facts)
        val previous = lastStep
        if (previous != null && clock.elapsedMs - previous >= VisibilityTimes.LONG_SLEEP_MS) wokeUpAt = clock.elapsedMs
        lastStep = clock.elapsedMs
        // Right after a sleep the events about it are not readable yet: the window may be long gone.
        val isCaughtUp = wokeUpAt?.let { clock.elapsedMs - it >= VisibilityTimes.GRACE_MS } ?: true
        val toElapsed = clock.elapsedMs - clock.wallMs
        val decision = decider.step(
            DeciderInput(
                nowMs = clock.elapsedMs,
                apps = snapshot.apps.filter { it.pkg in blocked }.map { it.copy(since = it.since + toElapsed) },
                isHomeInFront = snapshot.isHomeInFront,
                cover = input.cover,
                canReopen = input.isUnlocked && isCaughtUp,
                isPhoneInFront = snapshot.apps.any { it.state == AppState.FRONT && BlockPolicy.isPhone(it.pkg, facts) },
            ),
        )
        decision.givenUp.forEach(tracker::giveUp)
        decision.elsewhere.forEach(tracker::isElsewhere)
        decision.reopening.forEach(tracker::expectFullScreen)
        val hidden = hiddenByClock(input, blocked)
        val unknown = isFrontUnknown(input, snapshot)
        notCovered = buildSet {
            if (hidden.isNotEmpty()) add(NotCoveredReason.CLOCK)
            if (unknown) add(NotCoveredReason.UNKNOWN_APP)
            if (snapshot.suspects.any { it in blocked }) add(NotCoveredReason.SMALL_WINDOW)
            addAll(decider.openReports)
        }
        return decision.actions + gapReports(hidden, unknown)
    }

    /** Without events there is no way to know when a cover may go, so it goes now. */
    private fun blind(input: LoopInput): List<BlockAction> {
        planner.startOver()
        tracker.reset()
        decider.reset()
        unlockedSince = null
        // Nothing is known now, good or bad. `:blocking` says so itself when this lasts.
        notCovered = emptySet()
        return if (input.cover.isOverlayShown) listOf(BlockAction.TakeDownCover(closeActivity = false)) else emptyList()
    }

    private fun surroundings(input: LoopInput): Surroundings {
        val drawnAt = input.cover.activityDrawnAt
            ?.takeIf { input.cover.isActivityResumed && input.cover.fillsDisplay }
        val toWall = input.clock.wallMs - input.clock.elapsedMs
        return Surroundings(
            homePackages = input.systemFacts.launchers,
            ownPackage = input.systemFacts.ownPackage,
            coverSince = drawnAt?.plus(toWall),
            hasExtraDisplay = input.hasExtraDisplay,
        )
    }

    private fun hiddenByClock(input: LoopInput, blocked: Set<String>): Set<String> =
        blocked.filterTo(mutableSetOf()) { pkg -> input.installedAt[pkg]?.let { it > input.clock.wallMs } == true }

    private fun isFrontUnknown(input: LoopInput, snapshot: VisibilitySnapshot): Boolean {
        val now = input.clock.elapsedMs
        unlockedSince = if (input.isUnlocked) unlockedSince ?: now else null
        val unlocked = unlockedSince ?: return false
        val since = snapshot.frontUnknownSince ?: return false
        val waited = now - max(unlocked, since + now - input.clock.wallMs)
        return input.blocked.isNotEmpty() && waited >= VisibilityTimes.FRONT_UNKNOWN_MS
    }

    private fun gapReports(hidden: Set<String>, isUnknown: Boolean): List<BlockAction> = buildList {
        clockReported.retainAll(hidden)
        hidden.filter(clockReported::add)
            .forEach { add(BlockAction.ReportNotCovered(it, NotCoveredReason.CLOCK)) }
        if (isUnknown && !unknownReported) add(BlockAction.ReportNotCovered(null, NotCoveredReason.UNKNOWN_APP))
        unknownReported = isUnknown
    }
}
