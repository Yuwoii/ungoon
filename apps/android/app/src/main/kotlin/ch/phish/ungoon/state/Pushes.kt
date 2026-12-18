package ch.phish.ungoon.state

import ch.phish.ungoon.core.rules.ModuleSlot

/** What a push leads to: a tap opens a screen, one that arrives while the app is in front makes it ask the server. */
class Pushes internal constructor(
    private val device: DeviceState,
    private val people: PeopleState,
    private val presenter: Presenter,
    private val partners: Partners,
    private val requests: Requests,
    private val unlocks: UnlockRequests,
    private val modules: Modules,
    private val squads: Squads,
) {
    /** A tap. Ignored before the first run is finished. */
    suspend fun open(message: PushMessage) {
        device.load()
        if (device.snapshot?.onboardingComplete != true) return
        // A cold start from the tap: nothing is known yet.
        if (!people.now.isSignedIn || !people.now.isKnown) partners.refresh()
        route(message)?.let(presenter::go)
    }

    private suspend fun route(message: PushMessage): AppRoute? = when (message.destination) {
        PushDestination.ANSWER_REQUEST -> message.requestId
            // Answered, expired or withdrawn meanwhile: Home shows how things are now.
            ?.let { requests.find(it) }?.let { AppRoute.AnswerRequest(it.id) } ?: AppRoute.Home
        PushDestination.UNLOCK_STATUS -> message.requestId
            ?.let { unlocks.adopt(it).valueOrNull }?.let(AppRoute::UnlockStatus) ?: AppRoute.Home
        PushDestination.WEAKENING_ANSWER -> weakeningSlot(message)?.let(AppRoute::ModulePage) ?: AppRoute.Home
        PushDestination.ALERTS ->
            people.now.friends.singleOrNull()?.let { AppRoute.FriendAlerts(it.id) } ?: AppRoute.PartnerTab
        PushDestination.PARTNER_TAB -> AppRoute.PartnerTab
        PushDestination.REQUESTS -> {
            requests.refresh()
            AppRoute.Requests
        }
        PushDestination.SQUAD -> {
            squads.refresh()
            // Also in a fresh process, which never saw me in the squad. Only if the server agrees.
            if (message.isSquadRemoval && squads.state.value.isIn == false) squads.noteRemoved()
            AppRoute.Squad(opensCheckIn = message.isSquadReminder)
        }
        PushDestination.HOME -> AppRoute.Home
    }

    /** One that arrives while the app is open. */
    suspend fun arrived(message: PushMessage) {
        if (!people.now.isSignedIn) return
        when (message.type) {
            "unlock_approved", "unlock_denied", "unlock_expired" -> {
                val slot = message.requestId?.let(unlocks::slot)
                if (slot != null) unlocks.check(slot) else unlocks.refresh()
            }
            "weakening_approved", "weakening_denied", "weakening_expired" -> {
                val slot = weakeningSlot(message)
                if (slot != null) modules.requests.check(slot) else modules.requests.refresh()
            }
            "unlock_requested", "weakening_requested", "partner_back_requested" -> requests.refresh()
            "partner_paired", "partner_unpaired" -> {
                partners.refresh()
                requests.refresh()
            }
        }
    }

    private fun weakeningSlot(message: PushMessage): ModuleSlot? =
        device.snapshot?.weakeningRequests?.values?.firstOrNull { it.id == message.requestId }?.slot
}
