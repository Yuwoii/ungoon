package ch.phish.ungoon.state

import ch.phish.ungoon.core.privacy.ModuleStatePayload
import ch.phish.ungoon.core.privacy.StreakCountSnapshot
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.privacy.WireAuthStatus
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.state.HeartbeatContext
import ch.phish.ungoon.data.work.ChangePublisher
import ch.phish.ungoon.data.work.HeartbeatRules
import ch.phish.ungoon.data.work.PartnerKindGate
import ch.phish.ungoon.data.work.TamperQueue
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.time.Duration
import java.time.Instant
import java.util.UUID

/**
 * Everything this phone tells my partner: module states, streak counts, reports and check-ins. Only payloads of
 * `:core` leave from here, and a kind of module only after [gate] said yes (PA-8).
 */
class Sharing(private val services: Services, private val device: DeviceState, private val people: PeopleState) {
    internal val gate = PartnerKindGate(services.store, services.accounts, ::statesAreOutdated)
    internal val reports = TamperQueue(
        services.store, gate::mayName, services.partners::reportTamper, services.partners::hasTamperReport,
    )
    private val moduleStates = ChangePublisher<List<ModuleStatePayload>>()
    private val streakCounts = ChangePublisher<StreakCountSnapshot>()

    /** The squad's streak goes out at the same moments; [Squads] hooks in here. */
    internal var alsoOnDayClose: suspend () -> Unit = {}

    /** What the permissions say, for the check-in. Null = not clear, or a switch-off not confirmed yet. */
    internal var authStatus: () -> WireAuthStatus? = { null }

    private var isRepublishing = false
    private var hasCheckedIn = false
    private val checkingIn = Mutex()

    // Reports (TA-1, TA-4, LV-11)

    /**
     * On the disk first, then sent; offline it goes with the next check-in. At a cold start the partner is not loaded
     * yet, so the last known answer counts: otherwise a switch-off seen right then would never be reported.
     */
    internal suspend fun report(event: TamperEventPayload) {
        if (isKeepingReportsSignedOut()) {
            reports.report(event, hasPartner = true, device.now(), canSend = false)
        } else {
            reports.report(event, hasPartner(), device.now())
        }
    }

    /** Signed out while paired: kept for the next sign-in (see `DeviceSnapshot.keepsReportsSignedOut`). */
    private fun isKeepingReportsSignedOut() =
        !people.now.isSignedIn && device.snapshot?.keepsReportsSignedOut == true

    /** For signing out: whether reports must be kept. "Not known" counts the last certain answer. */
    internal suspend fun isPaired(): Boolean = hasPartner()

    internal suspend fun flushReports() = reports.flush(people.now.hasPartner, device.now())

    // States and streaks (PA-4, ST-3)

    /** Uploads what changed. Nothing happens without a partner or when nothing is new. */
    internal suspend fun publish() {
        moduleStates.publishIfNeeded(
            isAllowed = { value -> mayShare(value.map { it.module.kind }) },
            current = {
                device.snapshot?.let { ModuleStatePayload.list(it.modules, device.now()) }.orEmpty()
            },
            send = services.partners::publishModuleStates,
        )
        publishOnDayClose()
    }

    internal suspend fun publishOnDayClose() {
        streakCounts.publishIfNeeded(
            isAllowed = { value -> mayShare(value.entries.map { it.slot.kind }) },
            current = {
                device.snapshot?.streakCounts(device.now(), device.calendar()) ?: StreakCountSnapshot.of(emptyList())
            },
            send = services.partners::publishStreakCounts,
        )
        alsoOnDayClose()
    }

    /** Unpaired, signed out or another partner: the next one needs everything. */
    internal fun forgetPublished() {
        moduleStates.forget()
        streakCounts.forget()
    }

    private suspend fun mayShare(kinds: List<ModuleKind>): Boolean =
        device.isReadable && people.now.hasPartner && gate.mayName(kinds.toSet())

    /** See `PartnerKindGate`: replace the server's copy, then try the view again. Once at a time. */
    private fun statesAreOutdated() {
        if (isRepublishing) return
        isRepublishing = true
        forgetPublished()
        services.scope.launch {
            try {
                publish()
                gate.storeView()
            } finally {
                isRepublishing = false
            }
        }
    }

    // Check-ins (TA-2, TA-3)

    /**
     * Sends a heartbeat when one is due. Also when it is not known whether there is a partner, if there was one the
     * last time: a server hiccup must not become a false alarm.
     */
    internal suspend fun checkIn(isInFront: Boolean, isForced: Boolean = false) = checkingIn.withLock {
        val context = context()
        if (context != null) services.contexts.save(context)
        if (context?.hasPartner != true) {
            noCheckIns()
            return@withLock
        }
        services.phone.planCheckIns(isWanted = true)
        val now = device.now()
        val isDue = HeartbeatRules.isDue(
            true, context.lastAccepted, now, isInFront, isStart = !hasCheckedIn, isStatusNews = isNews(context),
        )
        if (isForced || isDue) send(context, now)
        planReminders()
    }

    /** Access went off or came back while no refresh runs: my partner's screen must not show the old one for hours. */
    internal suspend fun checkInIfStatusIsNews() {
        val context = services.contexts.load() ?: return
        if (context.hasPartner && isNews(context)) checkIn(isInFront = false)
    }

    private fun isNews(context: HeartbeatContext): Boolean = authStatus().let { it != null && it != context.lastAuthStatus }

    private suspend fun send(context: HeartbeatContext, now: Instant) {
        val status = authStatus()
        val payload = HeartbeatRules.payload(context, status, context.lastAuthStatus, now, services.appVersion)
            .valueOrNull ?: return
        if (services.partners.sendHeartbeat(payload) is Outcome.Refused) return
        hasCheckedIn = true
        services.phone.clearCheckInReminder()
        // Only these two: the partner may have gone while the server was asked.
        services.contexts.update { it.copy(lastAccepted = now, lastAuthStatus = status ?: it.lastAuthStatus) }
    }

    /**
     * TA-3a: 24 h and 30 h after the last accepted check-in, only with a module on and notifications allowed. On the
     * iPhone only the 30 h one exists; Android stops background work more often, so there is an earlier one.
     */
    internal suspend fun planReminders() {
        val context = services.contexts.load() ?: return
        val last = HeartbeatRules.reminderAt(context.lastAccepted, context)
        val isAllowed = services.phone.notificationPermission() == NotificationPermission.ALLOWED
        val now = device.now()
        services.phone.planCheckInReminders(
            if (last == null || !isAllowed) {
                emptyList()
            } else {
                listOf(last - earlierBy, last).map { Duration.between(now, it) }.filter { it > Duration.ZERO }
            },
        )
    }

    /** No partner, and that is certain. */
    internal suspend fun stopCheckIns() {
        noCheckIns()
        context()?.let { services.contexts.save(it) }
    }

    private fun noCheckIns() {
        services.phone.planCheckIns(isWanted = false)
        services.phone.planCheckInReminders(emptyList())
        services.phone.clearCheckInReminder()
    }

    /** Null without a device id (it is made for the first partner). Unreadable state: the last stored one. */
    private suspend fun context(): HeartbeatContext? {
        val stored = services.contexts.load()
        if (!device.isReadable) return stored
        val hasPartner = hasPartner(stored)
        if (hasPartner && device.snapshot?.deviceId == null) {
            device.update { if (it.deviceId == null) it.copy(deviceId = UUID.randomUUID()) else it }
        }
        return device.snapshot?.let { HeartbeatContext.of(it, hasPartner) }
            ?.copy(lastAccepted = stored?.lastAccepted, lastAuthStatus = stored?.lastAuthStatus)
    }

    /** "Not known" is not "no partner": then the last certain answer counts. */
    private suspend fun hasPartner(stored: HeartbeatContext? = null): Boolean {
        val known = people.now
        if (known.isKnown || known.hasPartner) return known.hasPartner
        return (stored ?: services.contexts.load())?.hasPartner == true
    }

    private companion object {
        val earlierBy: Duration = Duration.ofHours(6)
    }
}
