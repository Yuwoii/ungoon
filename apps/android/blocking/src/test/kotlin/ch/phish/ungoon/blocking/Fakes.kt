package ch.phish.ungoon.blocking

import ch.phish.ungoon.blocking.api.BatteryStatus
import ch.phish.ungoon.blocking.api.BlockScreenRequest
import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.blocking.api.BlockingPlan
import ch.phish.ungoon.blocking.api.PlannedModule
import ch.phish.ungoon.blocking.phone.PermissionReader
import ch.phish.ungoon.blocking.phone.Phone
import ch.phish.ungoon.blocking.phone.SystemFactsSource
import ch.phish.ungoon.blocking.phone.UsageReader
import ch.phish.ungoon.core.blocking.SystemFacts
import ch.phish.ungoon.core.blocking.visibility.CoverState
import ch.phish.ungoon.core.blocking.visibility.ReadWindow
import ch.phish.ungoon.core.blocking.visibility.SignalType
import ch.phish.ungoon.core.blocking.visibility.UsageSignal
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import java.time.Duration
import java.time.Instant

internal const val APP = "com.example.photos"
internal const val LAUNCHER = "com.example.launcher"
internal const val OWN = "ch.phish.ungoon"

internal fun planFor(vararg pkgs: String, level: Level = Level.NUDGE) =
    BlockingPlan(listOf(PlannedModule(ModuleSlot.SOCIAL, level, pkgs.toSet())))

internal class FakePhone : Phone {
    var wallMs = 1_800_000_000_000
    var uptimeMs = 900_000_000L
    var boot = "7"
    override var isUnlocked = true
    override var isScreenOn = true
    override var hasExtraDisplay = false
    override var isPinned = false
    override var isUnlockedSinceBoot = true
    override var areNotificationsOn = true
    override var battery = BatteryStatus(isExempt = false, isBackgroundRestricted = false)

    override fun read() = ClockReading(Instant.ofEpochMilli(wallMs), Duration.ofMillis(uptimeMs), boot)

    fun pass(ms: Long) {
        wallMs += ms
        uptimeMs += ms
    }
}

internal class FakePermissions(var now: BlockingPermissions = BlockingPermissions(true, true)) : PermissionReader {
    private var onChange: () -> Unit = {}
    override fun read() = now
    override fun watch(onChange: () -> Unit) {
        this.onChange = onChange
    }

    fun change(usage: Boolean?, overlay: Boolean?) {
        now = BlockingPermissions(usage, overlay)
        onChange()
    }
}

internal class FakeUsage(private val phone: FakePhone) : UsageReader {
    private val events = mutableListOf<UsageSignal>()
    var reads = 0

    /** The system lets us ask and answers nothing. */
    var isSilent = false
    override fun read(window: ReadWindow): List<UsageSignal>? {
        reads++
        if (isSilent) return null
        return events.filter { it.at in window.fromMs until window.toMs }
    }

    fun event(type: SignalType, pkg: String) {
        events += UsageSignal(type, phone.wallMs, pkg, "$pkg.Main")
    }
}

internal class FakeFacts(known: SystemFacts = SystemFacts(OWN, home = setOf(LAUNCHER))) : SystemFactsSource {
    /** Every look fails with this. */
    var error: RuntimeException? = null
    override var known: SystemFacts = known
        get() = error?.let { throw it } ?: field

    /** What the next look finds. */
    var fresh = known
    override fun refresh() = fresh.also { known = it }
    override fun refreshDefaults() = fresh.also { known = it }
}

internal class FakeCovers : CoverPort {
    override var state = CoverState()
    val calls = mutableListOf<String>()
    var shown: BlockScreenRequest? = null
    override var isBlockActivityUp = false

    override fun show(request: BlockScreenRequest, isAfresh: Boolean) {
        calls += if (isAfresh) "showAfresh" else "show"
        shown = request
        state = state.copy(isOverlayShown = true)
    }

    override fun retryActivity(request: BlockScreenRequest, isAfresh: Boolean) {
        calls += "retry"
    }

    override fun offerWayOut(request: BlockScreenRequest) {
        calls += "wayOut"
        shown = request
    }

    override fun takeDown(closeActivity: Boolean) {
        calls += "takeDown"
        state = state.copy(isOverlayShown = false)
    }

    override fun endSmallWindow() {
        calls += "endSmallWindow"
    }

    override fun reopen(pkg: String) {
        calls += "reopen"
    }
}

internal class FakeForceStop(
    override var isUntold: Boolean = false,
    override var seenStarts: Set<String>? = null,
) : ForceStopMemory
