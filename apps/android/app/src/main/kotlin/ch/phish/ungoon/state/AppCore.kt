package ch.phish.ungoon.state

import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.data.state.StoredState
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/**
 * The state of the app. One per process, made in `AppGraph`; screens get it as `FeatureContext.core`.
 *
 * **For screens.** Collect flows ([stored], [people], [Access.state], …) with `collectAsStateWithLifecycle` and work
 * out what to show from them plus [DeviceState.now]; keep only what is typed in a view model. All calls are made on
 * the main thread; `suspend` calls do their own IO. An action that must survive its screen runs in `Services.scope`
 * (the view model's scope ends with the screen, and a half-awaited server call is a lost answer).
 *
 * - Nothing known yet: `stored` is `NotLoaded` → show nothing, not "no modules". `Unreadable` → say so, offer to try
 *   again ([Lifecycle.refresh]). `lostEarlierState` → a card that says it, then [Lifecycle.confirmLossShown].
 * - **M1 Home**: `snapshot.modules` in the order of [Access.homeOrder], dots from [Access.protection] (null = no dot
 *   yet), [Access.state] for "no access", "paused", "repaired"; `partners.notices` for the unpaired card;
 *   [DeviceSnapshot.streak].
 * - **M2, M3, M5 edits**: [Modules.gate] → `ApplyNow`: [Modules.save]; `NudgePause`: wait, then save with
 *   `hasPassedGate`; `CommitWait`: [Opens.startWait] / [Opens.passWeakeningGate], then save; `PartnerApprovalOrDelay`:
 *   [WeakeningRequests.ask] or [Modules.startWaiting]; `DelayOnly`: startWaiting; `Rejected`: say why. Delete: the
 *   same with [Modules.deleteGate] and [Modules.delete]. M8: `snapshot.pending`, [Modules.cancelWaiting], [Modules.matured].
 * - **O2, O3, T6**: [Access.confirmPermissions] after the Android settings; T6 shows `access.state.takeover`. "Turn back
 *   on" in the access notice of Home: [Access.openTakeover]. "Not now" and "Done" in T6: [Access.dismissTakeover].
 * - **S10**: pause, then [Opens.openAfterPause] or [Opens.closedInstead]. **S6**: startWait in `onResume`, leaveWait in
 *   `onPause`, [Opens.openWithReason]. **X1 "open too"**: [Opens.openTooUntil], [Opens.openToo]. The card of X1
 *   needs [Presenter.recentlyBlocked]. The package is [Presenter.blockedApp]; null
 *   after a restart of the process → send the person back to the app. Start it only after `Opened`: [Opens.launch].
 * - **S8, S9**: [UnlockRequests.send], then [UnlockRequests.check] every 5 s while S9 is visible, `phase`, `apply`.
 * - **P10**: [Consent.answerBeforePairing] before [Partners.invite] and [Requests.askPartnerBack]. T7: show / hide.
 * - **P1 … P9**: [people], [Partners], [Requests]. `people.isKnown == false` → show the old picture and "Can't connect",
 *   never "no partner". **K1 … K6**: [Squads]. **P2, T2**: [Accounts]. **X2 … X5**: [Journal], [sendHardMoment].
 * - Own sheets and flows of several steps: [Presenter.hold] while open, [Presenter.release] when closed, so that no
 *   question of the app comes over them. Moments of O7: [Notifications.offerPrePrompt].
 *
 * **[EditResult]**: show "Saved" or "Open" only for `DONE`. `NOT_SAVED` = nothing changed, "Try again". `NOT_LIFTED` =
 * saved, the block goes a little later. `REFUSED` = the state moved on: read it again.
 *
 * Package names, labels and icons: only for the screen, never in a route, saved state, log or message. A screen that
 * shows them, a note or a reason calls `PrivateScreen()`.
 *
 * Previews and tests: `FakeApp.standard().core` (debug source set) is ready at once, with fakes to steer.
 */
class AppCore(val services: Services) {
    val device = DeviceState(services.store, services.clock, services.calendar, services.blocking)
    private val peopleState = PeopleState()
    val presenter = Presenter()
    private val sharing = Sharing(services, device, peopleState)
    val access = Access(services, device, sharing, presenter)
    val modules =
        Modules(device, peopleState, sharing, access, WeakeningRequests(services, device, peopleState, sharing), services.whyMedia)
    val opens = Opens(services, device, peopleState)
    val unlocks = UnlockRequests(services, device, peopleState, sharing)
    val consent = Consent(services, device, peopleState, sharing, presenter)
    val squads = Squads(services, device, peopleState)
    val partners = Partners(services, device, peopleState, sharing, consent, modules, unlocks, squads)
    val requests = Requests(services, device, peopleState, modules, unlocks, partners)
    val journal = Journal(services, device)
    val notifications = Notifications(services, device, peopleState, presenter, squads, sharing)
    val accounts = Accounts(
        services, device, peopleState, sharing, consent, partners, requests, squads, notifications, journal,
    )
    val blockScreens = BlockScreens(services, device, peopleState, presenter)
    val pushes = Pushes(device, peopleState, presenter, partners, requests, unlocks, modules, squads)
    val lifecycle = Lifecycle(
        services, device, peopleState, access, sharing, modules, opens, unlocks, consent, partners, requests,
        notifications, journal, { presenter.isHelpOpen }, blockScreens,
    )

    val stored: StateFlow<StoredState> get() = device.stored
    val people: StateFlow<People> get() = peopleState.flow

    init {
        sharing.alsoOnDayClose = squads::publishStreak
        sharing.authStatus = access::wireStatus
        // The next question: what waited for this moment first, then P10.
        presenter.onFree = {
            services.scope.launch { if (!notifications.offerWaiting()) consent.offer() }
        }
    }
}
