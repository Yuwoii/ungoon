package ch.phish.ungoon.state

import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.blocking.api.selfCheck
import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.blocking.BlockingHealth
import ch.phish.ungoon.core.blocking.BlockingNotice
import ch.phish.ungoon.core.blocking.ProtectionResolver
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.blocking.SelfCheckResult
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.privacy.WireAuthStatus
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.data.state.RepairNotice
import ch.phish.ungoon.data.state.ShieldCounts
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** T6. */
enum class TakeoverPhase { REVOKED, RESTORING, RESTORED }

data class AccessState(
    /** Null = not read yet, or not clear: show neither "protected" nor "access off". */
    val authorization: BlockingAuthorization? = null,
    val permissions: BlockingPermissions = BlockingPermissions(usageAccess = null, overlay = null),
    /** What to show about the blocking itself, worst first. */
    val notice: BlockingNotice = BlockingNotice.KEEP_LAST,
    /** Notifications are off; blocking still works. */
    val warnNotifications: Boolean = false,
    val takeover: TakeoverPhase? = null,
    val lastCheck: SelfCheckResult? = null,
    val isChecking: Boolean = false,
    /** Installed apps that may be blocked, as of the last check. Stays on the phone. */
    val blockableInstalled: Set<String> = emptySet(),
    /** The second check for a switched-off permission is still to come; nobody was told. */
    val isRevocationPending: Boolean = false,
    /**
     * My partner was told about the last switch-off (`auth_revoked` went out). Kept after access is back, for T6
     * "restored"; false again when a new switch-off starts. T6 never says "told" without it.
     */
    val isPartnerTold: Boolean = false,
) {
    override fun toString(): String = "AccessState(authorization=$authorization, notice=$notice)"
}

/**
 * The permissions and whether the blocking really works (ON-3, TA-1, TA-5, T6).
 *
 * A wrong "no" is the worst mistake here: it would restart streaks and alarm a partner. So:
 * - where access is expected, a "no" must last 3 s before T6 shows ([BlockingPermissions] settled);
 * - only a "no" that is still one 60 s later breaks the streaks and is reported, once;
 * - until then, and whenever the answer is unclear, a check-in repeats the last clear answer ([wireStatus]): the server
 *   alarms the partner on "denied".
 *
 * All of this also happens while nobody opens the app, in a process the system started for the service or a job.
 * Otherwise restarting the phone and not opening the app would be a switch-off that nobody ever hears of.
 */
class Access(
    private val services: Services,
    private val device: DeviceState,
    private val sharing: Sharing,
    private val presenter: Presenter,
) {
    private val mutable = MutableStateFlow(AccessState())
    val state: StateFlow<AccessState> = mutable.asStateFlow()

    private var running: Deferred<Unit>? = null
    private var secondCheck: Job? = null
    private var hasRead = false

    /** The stored watch is read and written by one evaluation at a time, so a switch-off is told once. */
    private val evaluating = Mutex()

    /** Follows the phone while the process lives: the service sees a switch-off before the app is opened again. */
    internal fun start() {
        services.scope.launch {
            combine(services.blocking.health, services.blocking.notCovered) { facts, _ -> facts }.collect { facts ->
                if (!device.isReadable) return@collect
                val shown = state.value.permissions
                val isNews = facts.usageAccess != null && facts.usageAccess != shown.usageAccess ||
                    facts.overlay != null && facts.overlay != shown.overlay
                if (isNews) check() else evaluateHealth()
                sharing.checkInIfStatusIsNews()
            }
        }
    }

    /** Calls that overlap share one answer, so a switch-off is concluded once. */
    internal suspend fun check() {
        val shared = running ?: services.scope.async(start = CoroutineStart.LAZY) { conclude() }.also { job ->
            running = job
            job.invokeOnCompletion { if (running === job) running = null }
        }
        shared.await()
    }

    /** Access was given and no switch-off is known. */
    private fun isExpected(): Boolean = device.snapshot?.let { it.everApproved && it.revokedAt == null } == true

    private suspend fun conclude() {
        val wasExpected = isExpected()
        val isFirst = !hasRead
        hasRead = true
        val everApproved = device.snapshot?.everApproved == true
        // After a known switch-off one look is enough, except at the start, when the first one can be wrong.
        val permissions = if (wasExpected || isFirst && everApproved) {
            services.blocking.settledPermissions()
        } else {
            services.blocking.permissions.value
        }
        take(permissions)
        when (permissions.authorization(everApproved)) {
            BlockingAuthorization.APPROVED -> {
                device.update { it.copy(everApproved = true, revokedAt = null, isTakeoverOwed = false) }
                // Back without "Turn back on" (given in the settings while T6 is open): T6-Restored counts the
                // protected modules, so the shields go back and are checked first, as in [confirmPermissions] and
                // iOS `restoreProtection`. Otherwise the count comes from the check that ran while access was off.
                val isBack = state.value.takeover == TakeoverPhase.REVOKED
                if (isBack) mutable.update { it.moved(TakeoverPhase.REVOKED, TakeoverPhase.RESTORING) }
                evaluateHealth()
                if (isBack) {
                    applyPlan()
                    selfCheck(reportRepairs = false)
                    mutable.update { it.moved(TakeoverPhase.RESTORING, TakeoverPhase.RESTORED) }
                }
                return
            }
            null -> return
            else -> if (wasExpected) noteRevoked() else showOwedTakeover()
        }
        evaluateHealth()
    }

    /** Only from [from]: "Not now" or another path may have moved T6 on meanwhile. */
    private fun AccessState.moved(from: TakeoverPhase, to: TakeoverPhase) = if (takeover == from) copy(takeover = to) else this

    /** The state cannot be read, so nothing can be concluded: only what the phone says now, for the check-in. */
    internal suspend fun readForCheckIn() = take(services.blocking.settledPermissions())

    private suspend fun noteRevoked() {
        val now = device.now()
        device.update { it.copy(revokedAt = it.revokedAt ?: now, isTakeoverOwed = it.onboardingComplete) }
        mutable.update { it.copy(takeover = TakeoverPhase.REVOKED) }
        if (device.snapshot?.onboardingComplete == true) presenter.go(AppRoute.Takeover)
    }

    /** The service noticed the switch-off and the process ended before anybody saw T6. */
    private fun showOwedTakeover() {
        if (device.snapshot?.isTakeoverOwed == true && state.value.takeover == null) openTakeover()
    }

    private fun take(permissions: BlockingPermissions) = mutable.update {
        val clear = permissions.authorization(device.snapshot?.everApproved == true)
        it.copy(permissions = permissions, authorization = clear ?: it.authorization)
    }

    /** What the person is shown, and the second look before my partner hears anything. */
    private suspend fun evaluateHealth() {
        val status = evaluating.withLock {
            val snapshot = device.snapshot ?: return
            val reading = device.reading()
            val uptime = reading.uptime ?: return
            val shown = state.value.permissions
            val health = services.blocking.health.value
            val facts = health.copy(
                usageAccess = shown.usageAccess,
                overlay = shown.overlay,
                // With nothing to block there is no service, and nothing is paused.
                isServiceRunning = health.isServiceRunning || snapshot.plan(device.now()).modules.isEmpty(),
                wasEverApproved = snapshot.everApproved,
            )
            BlockingHealth.evaluate(facts, snapshot.revocationWatch, uptime, reading.bootId).also { status ->
                device.update { it.copy(revocationWatch = status.watch) }
            }
        }
        val isOff = status.notice == BlockingNotice.USAGE_ACCESS_OFF || status.notice == BlockingNotice.OVERLAY_OFF
        mutable.update {
            it.copy(
                notice = if (status.notice == BlockingNotice.KEEP_LAST) it.notice else status.notice,
                warnNotifications = status.warnNotifications,
                isRevocationPending = status.checkAgainIn != null,
                isPartnerTold = when {
                    status.tellPartner -> true
                    isOff -> status.watch.isReported
                    else -> it.isPartnerTold
                },
            )
        }
        secondCheck?.cancel()
        secondCheck = null
        if (status.tellPartner) {
            device.updateCounts { it, _ ->
                it.copy(runtimes = it.runtimes.mapValues { (_, runtime) -> runtime.noteAuthorizationRevoked() })
            }
            sharing.report(TamperEventPayload.authRevoked(device.snapshot?.revokedAt ?: device.now()))
        }
        status.checkAgainIn?.let { wait ->
            // For the case that this process ends before: the watch is stored, the job finishes it.
            services.phone.planSecondLook(wait)
            secondCheck = services.scope.launch {
                delay(wait.toMillis())
                // This job must not cancel itself below.
                secondCheck = null
                take(services.blocking.settledPermissions())
                if (state.value.permissions.isApproved) check() else evaluateHealth()
                sharing.checkInIfStatusIsNews()
            }
        }
    }

    /** For the heartbeat. Null = repeat the last clear one. */
    internal fun wireStatus(): WireAuthStatus? = when (state.value.authorization) {
        BlockingAuthorization.APPROVED -> WireAuthStatus.APPROVED
        // Unreadable state: whether access was ever given is not known.
        BlockingAuthorization.NOT_DETERMINED -> WireAuthStatus.NOT_DETERMINED.takeIf { device.isReadable }
        BlockingAuthorization.DENIED ->
            if (device.snapshot?.revocationWatch?.isReported == true) WireAuthStatus.DENIED else null
        null -> null
    }

    // T6 and O2 / O3

    /**
     * Opens T6: "Turn back on" in the notice on Home, after "Not now" or a restart. T6 itself then calls
     * [confirmPermissions].
     */
    fun openTakeover() {
        mutable.update {
            if (it.takeover == TakeoverPhase.RESTORING) it else it.copy(takeover = TakeoverPhase.REVOKED)
        }
        presenter.go(AppRoute.Takeover)
    }

    /** Back from the Android settings, or "Turn back on" in T6. True when both permissions are there. */
    suspend fun confirmPermissions(): Boolean {
        val isTakeover = state.value.takeover != null
        if (isTakeover) mutable.update { it.copy(takeover = TakeoverPhase.RESTORING) }
        val permissions = services.blocking.settledPermissions()
        take(permissions)
        if (!permissions.isApproved) {
            if (isTakeover) mutable.update { it.copy(takeover = TakeoverPhase.REVOKED) }
            return false
        }
        check()
        applyPlan()
        selfCheck(reportRepairs = false)
        sharing.checkIn(isInFront = true, isForced = true)
        if (isTakeover) mutable.update { it.copy(takeover = TakeoverPhase.RESTORED) }
        return true
    }

    /** "Not now", or done. Until then T6 comes back at the next start while access is off. */
    fun dismissTakeover() {
        mutable.update { it.copy(takeover = null) }
        services.scope.launch { device.update { it.copy(isTakeoverOwed = false) } }
    }

    /** "Blocking was stopped for a while" was read. */
    fun dismissStoppedNotice() = services.blocking.forceStopShown()

    suspend fun dismissRepairNotice() {
        device.update { it.copy(repairNotice = null) }
    }

    /** T5: repairs in this calendar month. */
    fun repairsThisMonth(): Int {
        val calendar = device.calendar()
        val today = calendar.day(device.now())
        return device.snapshot?.repairsThisMonth.orEmpty().count {
            calendar.day(it).run { year == today.year && month == today.month }
        }
    }

    // Self-check (TA-5)

    /** The engine gets the stored plan. Not while earlier settings are lost and the person does not know yet. */
    internal suspend fun applyPlan() = device.exclusively {
        val snapshot = device.snapshot?.takeUnless { it.lostEarlierState } ?: return@exclusively
        services.blocking.apply(snapshot.plan(device.now()))
        Unit
    }

    /** [reportRepairs]: say "… was missing and is back on" (not right after the person changed something). */
    internal suspend fun selfCheck(reportRepairs: Boolean) {
        mutable.update { it.copy(isChecking = true) }
        val result = device.exclusively {
            val snapshot = device.snapshot?.takeUnless { it.lostEarlierState } ?: return@exclusively null
            val now = device.now()
            services.blocking.selfCheck(
                snapshot.plan(now), snapshot.modules, snapshot.runtimes,
                state.value.authorization ?: BlockingAuthorization.NOT_DETERMINED, now, device.calendar(),
            )
        }
        val installed = services.blocking.state().blockableInstalled
        mutable.update { it.copy(isChecking = false, lastCheck = result ?: it.lastCheck, blockableInstalled = installed) }
        if (result == null) return
        val repaired = result.repairedSlots.toSet()
        device.update {
            val counted = it.copy(
                lastShieldCounts = ShieldCounts(result.after.expectedShieldCount, result.after.appliedShieldCount),
            )
            if (!reportRepairs || repaired.isEmpty()) return@update counted
            counted.copy(
                repairNotice = RepairNotice(repaired, result.at),
                repairsThisMonth = (it.repairsThisMonth + result.at).takeLast(REPAIRS_KEPT),
            )
        }
    }

    /** The dot of a module (M1, M2, T5). Null = not known yet. Never "protected" while the notice says otherwise. */
    fun protection(module: Module): ProtectionStatus? {
        val now = state.value
        val status = ProtectionResolver.status(
            module = module,
            authorization = now.authorization ?: return null,
            report = now.lastCheck?.after,
            hasPendingChange = device.snapshot?.pending?.bySlot?.containsKey(module.id) == true,
            blockableInstalled = now.blockableInstalled,
        )
        val isWorking = now.notice != BlockingNotice.PAUSED && now.notice != BlockingNotice.CANNOT_SEE_APPS
        val claimsToBlock = status == ProtectionStatus.PROTECTED || status == ProtectionStatus.CHANGE_PENDING
        return if (claimsToBlock && !isWorking) ProtectionStatus.NOT_PROTECTED else status
    }

    /** M1: failing first, then by strictness. */
    fun homeOrder(): List<ModuleSlot> = ProtectionResolver.homeOrder(
        device.snapshot?.modules.orEmpty().map { it to (protection(it) ?: ProtectionStatus.OFF) },
    ).map { it.id }

    private companion object {
        const val REPAIRS_KEPT = 100
    }
}
