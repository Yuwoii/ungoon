package ch.phish.ungoon.blocking

import ch.phish.ungoon.blocking.api.BatteryStatus
import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.blocking.api.settledPermissions
import ch.phish.ungoon.blocking.phone.PermissionReader
import ch.phish.ungoon.blocking.phone.Phone
import ch.phish.ungoon.core.blocking.AuthorizationSettle
import ch.phish.ungoon.core.blocking.BlockingFacts
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** Survives the process. */
internal interface ForceStopMemory {
    /** "We were force-stopped, and nobody has been told yet." */
    var isUntold: Boolean

    /** [StartRecord.id]s that [ForceStops] saw the last time; null = it never looked. */
    var seenStarts: Set<String>?
}

/** What the app may know about the engine. Any thread. Reasons and yes/no only, never an app. */
internal class EngineHealth(
    private val phone: Phone,
    private val reader: PermissionReader,
    private val forceStop: ForceStopMemory,
    private val scope: CoroutineScope,
) {
    private val mutablePermissions = MutableStateFlow(reader.read())
    val permissions: StateFlow<BlockingPermissions> = mutablePermissions.asStateFlow()

    private val mutableNotCovered = MutableStateFlow(emptySet<NotCoveredReason>())
    val notCovered: StateFlow<Set<NotCoveredReason>> = mutableNotCovered.asStateFlow()

    private val mutableBattery = MutableStateFlow(phone.battery)
    val battery: StateFlow<BatteryStatus> = mutableBattery.asStateFlow()

    private val mutableFacts = MutableStateFlow(
        BlockingFacts(
            isUnlockedSinceBoot = phone.isUnlockedSinceBoot,
            usageAccess = permissions.value.usageAccess,
            overlay = permissions.value.overlay,
            isServiceRunning = false,
            isBatteryRestricted = battery.value.isBackgroundRestricted,
            wasForceStopped = forceStop.isUntold,
            areNotificationsOn = phone.areNotificationsOn,
        ),
    )
    val facts: StateFlow<BlockingFacts> = mutableFacts.asStateFlow()
    private var settling: Job? = null

    init {
        reader.watch(::permissionsChanged)
    }

    /** A yes counts at once. A no only after it has lasted: switching off and on again is no loss. */
    @Synchronized
    fun permissionsChanged() {
        val now = reader.read()
        if (now == permissions.value) {
            settling?.cancel()
            settling = null
        } else if (now.isApproved) {
            settling?.cancel()
            settling = null
            publish(now)
        } else if (settling?.isActive != true) {
            settling = scope.launch { settle() }
        }
    }

    suspend fun settle(): BlockingPermissions = AuthorizationSettle.standard
        .settledPermissions(read = reader::read, pause = { delay(it.toMillis()) })
        .also(::publish)

    /** Everything that changes without telling us. */
    fun refresh() {
        permissionsChanged()
        mutableBattery.value = phone.battery
        mutableFacts.update {
            it.copy(
                isUnlockedSinceBoot = phone.isUnlockedSinceBoot,
                isBatteryRestricted = battery.value.isBackgroundRestricted,
                areNotificationsOn = phone.areNotificationsOn,
            )
        }
    }

    fun serviceRuns(isRunning: Boolean) {
        mutableFacts.update { it.copy(isServiceRunning = isRunning) }
        // Nobody looks any more, so there is nothing to say about what is seen.
        if (!isRunning) sees(emptySet())
    }

    fun sees(gaps: Set<NotCoveredReason>) {
        if (mutableNotCovered.value == gaps) return
        EngineLog.write { "ev=not_covered reasons=${gaps.joinToString("+").ifEmpty { "none" }}" }
        mutableNotCovered.value = gaps
        mutableFacts.update { it.copy(cannotSeeApps = gaps.isNotEmpty()) }
    }

    fun forceStopFound() {
        forceStop.isUntold = true
        mutableFacts.update { it.copy(wasForceStopped = true) }
    }

    fun forceStopShown() {
        forceStop.isUntold = false
        mutableFacts.update { it.copy(wasForceStopped = false) }
    }

    private fun publish(now: BlockingPermissions) {
        if (mutablePermissions.value != now) {
            EngineLog.write { "ev=permissions usage=${now.usageAccess} overlay=${now.overlay}" }
        }
        mutablePermissions.value = now
        mutableFacts.update { it.copy(usageAccess = now.usageAccess, overlay = now.overlay) }
    }
}
