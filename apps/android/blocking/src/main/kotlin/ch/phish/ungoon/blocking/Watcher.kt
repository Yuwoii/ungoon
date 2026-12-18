package ch.phish.ungoon.blocking

import ch.phish.ungoon.blocking.api.BlockScreenRequest
import ch.phish.ungoon.blocking.api.BlockedApp
import ch.phish.ungoon.blocking.phone.PermissionReader
import ch.phish.ungoon.blocking.phone.Phone
import ch.phish.ungoon.blocking.phone.SystemFactsSource
import ch.phish.ungoon.blocking.phone.UsageReader
import ch.phish.ungoon.core.blocking.visibility.BlockAction
import ch.phish.ungoon.core.blocking.visibility.BlockLoop
import ch.phish.ungoon.core.blocking.visibility.CoverState
import ch.phish.ungoon.core.blocking.visibility.LoopClock
import ch.phish.ungoon.core.blocking.visibility.LoopInput
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.core.blocking.visibility.SignalType
import ch.phish.ungoon.core.blocking.visibility.UsageSignal
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.LocalCalendar

/** The covers as the loop needs them. Calls come from the loop's thread; the windows live on the main one. */
internal interface CoverPort {
    val state: CoverState

    /** The block activity itself is in front, not just any screen of ours. */
    val isBlockActivityUp: Boolean

    /** Overlay and block activity, both at once. [isAfresh] = a new activity, also when one is in front already. */
    fun show(request: BlockScreenRequest, isAfresh: Boolean)
    fun retryActivity(request: BlockScreenRequest, isAfresh: Boolean)
    fun offerWayOut(request: BlockScreenRequest)
    fun takeDown(closeActivity: Boolean)

    /** Pushes any picture-in-picture window out, without showing anything of its app. */
    fun endSmallWindow()

    /** Starts the app's own main screen: its small window becomes a full one, or the app shows another screen. */
    fun reopen(pkg: String)
}

/**
 * One round of the service: read, ask `BlockLoop`, act. Every decision is the loop's; here is only what a round needs
 * to know. One thread.
 */
internal class Watcher(
    private val phone: Phone,
    private val permissions: PermissionReader,
    private val usage: UsageReader,
    private val facts: SystemFactsSource,
    private val plans: PlanStore,
    private val covers: CoverPort,
    private val health: EngineHealth,
    private val calendar: () -> LocalCalendar,
    private val installTimes: (Set<String>) -> Map<String, Long>,
) {
    private val loop = BlockLoop()
    private var installedAt = emptyMap<String, Long>()
    private var timedPackages: Set<String>? = null
    private var wasJustUnlocked = false
    private var rounds = 0L

    /** The system refused the block activity although no app was pinned. True until it opens again. */
    private var isRefused = false

    /** Rounds in a row that ended without an answer. One is nothing; many mean that nobody is watching. */
    var failures = 0
        private set

    /** Never throws: one bad answer of the system must not end the protection. The next round asks again. */
    fun tick() {
        val worked = try {
            look()
        } catch (e: RuntimeException) {
            EngineLog.write { "ev=round_failed kind=${e.kind}" }
            false
        }
        failures = if (worked) 0 else failures + 1
        if (failures >= SILENT_ROUNDS) health.sees(setOf(NotCoveredReason.NOT_WATCHING))
    }

    /** False = the system let us ask but gave no answer. */
    private fun look(): Boolean {
        // The slow things: a few questions to the system every 10 s, all of them every 5 min.
        val round = rounds++
        if (round % SLOW_EVERY == 0L) health.refresh()
        if (round % FACTS_EVERY == 0L) facts.refresh()
        val reading = phone.read()
        val clock = reading.toLoopClock()
        val window = loop.nextRead(clock)
        // Asked every time: the callback may come late, and without access the events are just empty.
        val now = permissions.read()
        if (now != health.permissions.value) health.permissionsChanged()
        val signals = if (now.usageAccess == true) usage.read(window) else null
        val blocked = blockedApps(reading)
        val actions = loop.step(
            LoopInput(
                clock = clock,
                signals = signals?.plus(ownSignals(clock)),
                blocked = blocked,
                systemFacts = facts.known,
                cover = covers.state,
                hasExtraDisplay = phone.hasExtraDisplay,
                isUnlocked = phone.isUnlocked,
                installedAt = installTimesOf(plans.current.modules.flatMapTo(mutableSetOf()) { it.packages }),
            ),
        )
        if (covers.isBlockActivityUp) isRefused = false
        if (actions.any { it is BlockAction.ShowCover }) traceFront(signals, blocked, clock)
        actions.forEach { run(it, reading) }
        // Without access there is no answer to wait for: the permission says it all.
        if (signals == null && now.usageAccess != false) return false
        health.sees(if (isRefused) loop.notCovered + NotCoveredReason.BLOCK_SCREEN_REFUSED else loop.notCovered)
        return true
    }

    fun closeRequested() = loop.closeRequested(phone.read().toLoopClock())

    /** Our own small window pushed the other one out. */
    fun smallWindowsEnded() = loop.smallWindowsEnded(phone.read().toLoopClock())

    /** Installed, replaced or removed. */
    fun packageChanged(pkg: String?, isGone: Boolean) {
        if (isGone && pkg != null) loop.appRemoved(pkg)
        timedPackages = null
        facts.refresh()
    }

    /** There is no usage event for this one. */
    fun unlocked() {
        wasJustUnlocked = true
    }

    private fun run(action: BlockAction, reading: ClockReading) {
        EngineLog.write { "ev=action do=$action" }
        when (action) {
            is BlockAction.ShowCover -> request(action.pkg, reading)?.let { covers.show(it, action.isAfresh) }
            is BlockAction.RetryActivity ->
                request(action.pkg, reading)?.let { covers.retryActivity(it, action.isAfresh) }
            is BlockAction.OfferWayOut -> {
                val isPinned = phone.isPinned
                isRefused = !isPinned
                request(action.pkg, reading)?.let { covers.offerWayOut(it.copy(needsWayOut = isPinned)) }
            }
            is BlockAction.ReopenApp -> request(action.pkg, reading)?.let {
                if (action.isOtherWay) covers.reopen(it.app.pkg) else covers.endSmallWindow()
            }
            is BlockAction.TakeDownCover -> covers.takeDown(action.closeActivity)
            is BlockAction.ReportNotCovered -> Unit // `notCovered` has it.
        }
    }

    /** The last look before anything is drawn: the app may have become the phone app or a keyboard just now. */
    private fun request(pkg: String, reading: ClockReading): BlockScreenRequest? =
        blocking(pkg, reading)?.let(::BlockScreenRequest)

    private fun blocking(pkg: String, reading: ClockReading): BlockedApp? {
        val plan = plans.current
        return plan.blocking(pkg, plan.time.trustedNow(reading), calendar(), facts.refreshDefaults())
    }

    private fun blockedApps(reading: ClockReading): Set<String> {
        val plan = plans.current
        return plan.blockedApps(plan.time.trustedNow(reading), calendar(), facts.known)
    }

    private fun installTimesOf(pkgs: Set<String>): Map<String, Long> {
        if (pkgs != timedPackages) {
            installedAt = installTimes(pkgs)
            timedPackages = pkgs
        }
        return installedAt
    }

    private fun ownSignals(clock: LoopClock): List<UsageSignal> {
        if (!wasJustUnlocked) return emptyList()
        wasJustUnlocked = false
        return listOf(UsageSignal(SignalType.USER_UNLOCKED, clock.wallMs))
    }

    /** For measuring the delay: when the system says that the app came to the front. */
    private fun traceFront(signals: List<UsageSignal>?, blocked: Set<String>, clock: LoopClock) = EngineLog.write {
        val at = signals.orEmpty().lastOrNull { it.type == SignalType.RESUMED && it.pkg in blocked }?.at
        "ev=front at=${at?.let { it - clock.wallMs + clock.elapsedMs } ?: -1}"
    }

    private fun ClockReading.toLoopClock() = LoopClock(wall.toEpochMilli(), checkNotNull(uptime).toMillis())

    internal companion object {
        /** About 5 s. */
        const val SILENT_ROUNDS = 10

        /** About 1 min: start again with a new [Watcher]. */
        const val HOPELESS_ROUNDS = 120
        private const val SLOW_EVERY = 20L
        private const val FACTS_EVERY = 600L
    }
}
