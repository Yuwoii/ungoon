package ch.phish.ungoon.blocking.api

import android.content.Intent
import android.graphics.Bitmap
import ch.phish.ungoon.core.blocking.AuthorizationSettle
import ch.phish.ungoon.core.blocking.BlockPolicy
import ch.phish.ungoon.core.blocking.BlockingFacts
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.blocking.SystemFacts
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.DeviceClock
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.TimeReference
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import java.time.Instant
import java.time.ZoneId

/**
 * Blocks nothing, but answers like the real one: for tests and debug builds. It keeps a stored and a held plan, so a
 * test can let the process die ([restart]) or the disk be full. Not for calls from several threads.
 */
class FakeBlockingAdapter(
    private val clock: DeviceClock = DeviceClock { ClockReading(Instant.now()) },
    private val calendar: () -> LocalCalendar = { LocalCalendar(ZoneId.systemDefault()) },
    permissions: BlockingPermissions = BlockingPermissions(usageAccess = true, overlay = true),
    /** Everything on the pretend phone, never blocked apps included. */
    var apps: List<InstalledApp> = sampleApps,
    var systemFacts: SystemFacts = SystemFacts(ownPackage = "ch.phish.ungoon", home = setOf("com.example.launcher")),
) : BlockingAdapter {
    // Script

    /** Answers of the next reads in [settledPermissions], before the real state shows. */
    val unsettledReads = mutableListOf<BlockingPermissions>()

    /** Writing the plan fails while this is true. */
    var isDiskFull = false
    var isRestrictedSetting = false
    var settings: Map<SettingsScreen, Intent> = emptyMap()

    // What happened

    /** Every plan that was stored, oldest first. */
    val appliedPlans = mutableListOf<BlockingPlan>()

    /** The plan in force. */
    var plan = BlockingPlan()
        private set
    private var storedPlan = BlockingPlan()

    private val mutablePermissions = MutableStateFlow(permissions)
    override val permissions: StateFlow<BlockingPermissions> = mutablePermissions.asStateFlow()

    private val mutableHealth = MutableStateFlow(
        BlockingFacts(
            isUnlockedSinceBoot = true,
            usageAccess = permissions.usageAccess,
            overlay = permissions.overlay,
            isServiceRunning = false,
        ),
    )
    override val health: StateFlow<BlockingFacts> = mutableHealth.asStateFlow()

    private val mutableNotCovered = MutableStateFlow(emptySet<NotCoveredReason>())
    override val notCovered: StateFlow<Set<NotCoveredReason>> = mutableNotCovered.asStateFlow()

    private val mutableBattery = MutableStateFlow(BatteryStatus(isExempt = false, isBackgroundRestricted = false))
    override val battery: StateFlow<BatteryStatus> = mutableBattery.asStateFlow()

    /** What would be covered if it were in front now. */
    fun blocking(pkg: String): BlockedApp? =
        plan.takeIf { isWorking }?.blocking(pkg, trustedNow(), calendar(), systemFacts)

    // Events on the pretend phone

    fun setPermissions(value: BlockingPermissions) {
        mutablePermissions.value = value
        mutableHealth.update { it.copy(usageAccess = value.usageAccess, overlay = value.overlay) }
    }

    fun setNotCovered(reasons: Set<NotCoveredReason>) {
        mutableNotCovered.value = reasons
        mutableHealth.update { it.copy(cannotSeeApps = reasons.isNotEmpty()) }
    }

    fun setBattery(value: BatteryStatus) {
        mutableBattery.value = value
        mutableHealth.update { it.copy(isBatteryRestricted = value.isBackgroundRestricted) }
    }

    /** Anything else about the phone: notifications off, not unlocked yet. */
    fun changeHealth(change: (BlockingFacts) -> BlockingFacts) = mutableHealth.update(change)

    /** The service dies and does not come back until the next [apply] or [restart]. */
    fun stopService() = mutableHealth.update { it.copy(isServiceRunning = false) }

    /** The process died: only what was stored is left, and the service starts from it. */
    fun restart(afterForceStop: Boolean = false) {
        plan = storedPlan
        mutableHealth.update {
            it.copy(isServiceRunning = plan.modules.isNotEmpty(), wasForceStopped = afterForceStop)
        }
    }

    /** The plan file is damaged; the engine knows nothing until the next [apply]. */
    fun losePlan() {
        storedPlan = BlockingPlan()
        restart()
    }

    // BlockingAdapter

    override suspend fun settledPermissions(): BlockingPermissions = AuthorizationSettle.standard.settledPermissions(
        read = { unsettledReads.removeFirstOrNull() ?: permissions.value },
        pause = {},
    )

    override suspend fun mayBeRestrictedSetting(): Boolean = isRestrictedSetting && !permissions.value.isApproved

    override fun settingsIntent(screen: SettingsScreen): Intent? = settings[screen]

    override suspend fun installedApps(): List<InstalledApp> =
        apps.filterNot { BlockPolicy.isNeverBlocked(it.pkg, systemFacts) }.sortedBy { it.label.lowercase() }

    override suspend fun label(pkg: String): String? = apps.firstOrNull { it.pkg == pkg }?.label

    /** No icon, like an app whose icon cannot be loaded: screens then show their letter fallback, not a blank. */
    override suspend fun icon(pkg: String, sizePx: Int): Bitmap? = null

    override fun launchIntent(pkg: String): Intent? =
        if (apps.any { it.pkg == pkg }) Intent(Intent.ACTION_MAIN).setPackage(pkg) else null

    override suspend fun apply(plan: BlockingPlan): Boolean {
        val isStored = store(plan)
        mutableHealth.update { it.copy(isServiceRunning = this.plan.modules.isNotEmpty()) }
        return isStored
    }

    override suspend fun startSession(request: SessionRequest, time: TimeReference): Boolean {
        val opened = plan.copy(time = time).let { it.opening(request, it.time.trustedNow(clock.read())) }
        return opened != null && store(opened)
    }

    override suspend fun endSession(slot: ModuleSlot, target: String?): Boolean = store(plan.closing(slot, target))

    override suspend fun state(): EngineState {
        val installed = installedApps().mapTo(mutableSetOf()) { it.pkg }
        val held = if (isWorking) plan.held(trustedNow(), calendar(), installed) else emptyMap()
        return EngineState(plan, held, installed)
    }

    override fun forceStopShown() = mutableHealth.update { it.copy(wasForceStopped = false) }

    private val isWorking get() = health.value.isServiceRunning && permissions.value.isApproved

    private fun trustedNow(): Instant = plan.time.trustedNow(clock.read())

    private fun store(next: BlockingPlan): Boolean {
        if (isDiskFull) {
            plan = plan.strictestWith(next)
            return false
        }
        plan = next
        storedPlan = next
        appliedPlans += next
        return true
    }

    companion object {
        val sampleApps = listOf(
            InstalledApp("com.example.photos", "Example Photos", AppGroup.SOCIAL),
            InstalledApp("com.example.chat", "Example Chat", AppGroup.SOCIAL, isDefaultSms = true),
            InstalledApp("com.example.blocks", "Example Blocks", AppGroup.GAME),
            InstalledApp("com.example.browser", "Example Browser", isBrowser = true),
            InstalledApp("com.example.launcher", "Example Launcher"),
        )
    }
}
