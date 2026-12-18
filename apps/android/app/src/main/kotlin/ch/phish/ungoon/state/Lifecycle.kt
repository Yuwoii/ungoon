package ch.phish.ungoon.state

import ch.phish.ungoon.data.state.FirstRunIntent
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.async

/**
 * What happens when, for the whole app. **The order is the point** (map-ios 1.4): local first, so a slow or dead
 * server never delays a block, Get help or T6; then who my partner is; only then what depends on that.
 */
class Lifecycle internal constructor(
    private val services: Services,
    private val device: DeviceState,
    private val people: PeopleState,
    private val access: Access,
    private val sharing: Sharing,
    private val modules: Modules,
    private val opens: Opens,
    private val unlocks: UnlockRequests,
    private val consent: Consent,
    private val partners: Partners,
    private val requests: Requests,
    private val notifications: Notifications,
    private val journal: Journal,
    private val isHelpOpen: () -> Boolean,
    private val blockScreens: BlockScreens,
) {
    private var running: Deferred<Unit>? = null
    private var isPrepared = false
    private var wasAway = false

    /**
     * At every start of the process, also when the system started it for the service, a job or a restart of the phone:
     * the engine gets the stored plan. No network, nothing for the person.
     */
    suspend fun prepare() {
        device.load()
        blockScreens.prepare()
        if (isPrepared || !device.isReadable) return
        isPrepared = true
        device.observeClock()
        access.start()
        // Nothing while earlier settings are lost and not yet confirmed: the engine keeps its old plan.
        access.applyPlan()
        access.selfCheck(reportRepairs = false)
        journal.sweepWhyMedia()
    }

    /** The app comes to the front: at the start and at every return. Calls that overlap share one run. */
    suspend fun refresh() {
        val shared = running ?: services.scope.async(start = CoroutineStart.LAZY) { run() }.also { job ->
            running = job
            job.invokeOnCompletion { if (running === job) running = null }
        }
        shared.await()
    }

    private suspend fun run() {
        prepare()
        // Not readable: nothing is known about this phone, so nothing is checked, told or saved.
        if (!device.isReadable) return

        // 1. This phone alone.
        device.observeClock()
        if (!isHelpOpen()) journal.settleOldUrge(wasAway)
        wasAway = false
        notifications.read()
        access.check()
        val isSetUp = device.snapshot?.onboardingComplete == true
        if (isSetUp) {
            modules.applyMatured()
            access.selfCheck(reportRepairs = true)
        }

        // 2. Who is there. Offline this fails, the old picture stays and everything below still runs.
        partners.refresh()
        if (device.takeDayClose()) sharing.publishOnDayClose()

        // 3. What needed to know that.
        if (isSetUp) {
            modules.applyMatured()
            modules.requests.refresh()
            unlocks.refresh()
        }
        notifications.syncPrivacy()
        sharing.checkIn(isInFront = true)
        if (people.now.hasPartner) sharing.publish()
        requests.refresh()

        // 4. Questions come last.
        if (!notifications.offerWaiting()) consent.offer()
    }

    /** No screen of ours is in front any more. A Commit wait counts only while one is (LV-4). */
    suspend fun wentAway() {
        wasAway = true
        opens.leaveAllWaits()
    }

    /**
     * TA-3b: the job every few hours. What a check-in needs, and a switched-off permission is concluded and told as in
     * front: the app may not be opened for a long time. Also when the state cannot be read: then the check-in comes
     * from the small file beside it.
     */
    suspend fun checkInFromBackground() {
        prepare()
        if (device.isReadable) {
            device.observeClock()
            access.check()
        } else {
            access.readForCheckIn()
        }
        notifications.read()
        partners.refresh()
        sharing.checkIn(isInFront = false)
    }

    /** O1: the first run is over, with or without a module. */
    suspend fun finishOnboarding(intent: FirstRunIntent): Boolean =
        device.update { it.copy(onboardingComplete = true, firstRunIntent = intent) }

    /** The card "earlier settings are gone" was read. From now on what is stored now counts, so nothing is blocked. */
    suspend fun confirmLossShown(): Boolean {
        if (!device.confirmLossShown()) return false
        access.applyPlan()
        return true
    }
}
