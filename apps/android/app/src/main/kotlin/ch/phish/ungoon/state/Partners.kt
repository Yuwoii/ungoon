package ch.phish.ungoon.state

import ch.phish.ungoon.core.rules.ChangePolicy
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.partner.FriendSummary
import ch.phish.ungoon.data.partner.Invite
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.work.PartnerNotices
import java.util.UUID

/** P1, P3, P4, P8: my partner and the people I support. The lists themselves are in [PeopleState]. */
class Partners internal constructor(
    private val services: Services,
    private val device: DeviceState,
    private val people: PeopleState,
    private val sharing: Sharing,
    private val consent: Consent,
    private val modules: Modules,
    private val unlocks: UnlockRequests,
    private val squads: Squads,
) {
    /** M1-UnpairedCard. */
    val notices = PartnerNotices(services.partners)

    internal var syncPush: suspend () -> Unit = {}

    /** Counts what I changed here: a list asked for before is older. */
    private var changes = 0

    /**
     * Who is there (P1, and every refresh). Offline the old picture stays, and `People.isKnown` says that it is old.
     * Then, with a partner: the consent, held reports, notices, the squad, the push address.
     */
    suspend fun refresh() {
        val wasPaired = people.now.hasPartner
        if (!read()) {
            squads.planReminder()
            return
        }
        if (!people.now.isSignedIn) {
            notices.forget()
            sharing.forgetPublished()
            squads.refresh()
            return
        }
        if (people.now.isKnown && !people.now.hasPartner) sharing.forgetPublished()
        // Before anything is uploaded.
        consent.bind()
        if (people.now.isKnown && people.now.hasPartner) {
            sharing.gate.storeView()
            consent.checkServer()
            sharing.flushReports()
        }
        notices.load()
        squads.refresh()
        syncPush()
        // Just paired: their screen is filled now, not at my next change.
        if (!wasPaired && people.now.hasPartner) sharing.publish()
    }

    /** The account too: signing out meanwhile must not be undone by an older answer. False = who I am is not known. */
    private suspend fun read(): Boolean {
        repeat(READ_AGAIN) {
            val before = changes
            val answer = services.accounts.currentAccount()
            if (changes != before) return@repeat
            val account = answer.getOrElse { error ->
                people.update { it.copy(isKnown = false, syncError = error) }
                return false
            }
            if (account == null) {
                people.update { People(isKnown = true) }
                return true
            }
            people.update { it.copy(account = account) }
            val partner = services.partners.myPartner()
            val friends = if (partner is Outcome.Success) services.partners.friends() else null
            if (changes != before) return@repeat
            people.update {
                val error = partner.errorOrNull ?: friends?.errorOrNull
                if (error != null) return@update it.copy(isKnown = false, syncError = error)
                it.copy(
                    partner = partner.valueOrNull ?: it.partner,
                    friends = friends?.valueOrNull ?: it.friends,
                    isKnown = true,
                    syncError = null,
                )
            }
            return true
        }
        return true
    }

    // P3, P4

    /** P3, after `Consent.answerBeforePairing`. A new code ends the one before. */
    suspend fun invite(): Outcome<Invite, PartnerError> = services.partners.createInvite().alsoDone { invite ->
        changed { it.copy(partner = if (it.hasPartner) it.partner else MyPartner.InviteOpen(invite)) }
        syncPush()
    }

    suspend fun cancelInvite(): Outcome<Unit, PartnerError> = services.partners.cancelInvite().alsoDone {
        changed { if (it.partner is MyPartner.InviteOpen) it.copy(partner = MyPartner.None) else it }
        syncPush()
    }

    /**
     * P4-Entry "Continue": the inviter's display name, for P4-Confirm. Nothing changes here or on the server; the code
     * is passed through and never kept (iOS `AcceptInviteStore.lookUp`).
     */
    suspend fun lookUp(code: String): Outcome<String, PartnerError> = services.partners.lookUpInvite(code)

    /** P4: I become their partner. */
    suspend fun accept(code: String): Outcome<FriendSummary, PartnerError> =
        services.partners.acceptInvite(code).alsoDone { friend ->
            changed { now -> now.copy(friends = now.friends.filterNot { it.id == friend.id } + friend) }
            syncPush()
        }

    // P8

    /** P8 names them: they keep blocking, and need a lock period or a lower level at the next edit (LV-12). */
    val lockdownLeftByUnpair: List<ModuleSlot>
        get() = ChangePolicy.lockdownSlotsLeftByUnpair(device.snapshot?.modules.orEmpty(), device.now())

    /** P8 names them: 24-h changes that could never apply without a partner. */
    val waitingCancelledByUnpair: List<ModuleSlot> get() = modules.waitingCancelledByUnpair()

    /**
     * PA-5: never gated, at once, at any level. The server tells the other person (name and time only). No module gets
     * weaker by it; open requests and [waitingCancelledByUnpair] end.
     */
    suspend fun unpair(): Outcome<Unit, PartnerError> {
        val cancelled = modules.waitingCancelledByUnpair()
        return services.partners.unpair().alsoDone {
            changed { it.copy(partner = MyPartner.None, isKnown = true, syncError = null) }
            partnerGone()
            modules.dropWaiting(cancelled)
            // Mutual before: in the other direction it no longer is.
            val before = changes
            val friends = services.partners.friends().valueOrNull
            if (friends != null && before == changes) people.update { it.copy(friends = friends) }
            syncPush()
        }
    }

    /** Nothing about the former partner stays, and nothing waits for them. */
    internal suspend fun partnerGone() {
        consent.forget()
        sharing.forgetPublished()
        sharing.stopCheckIns()
        modules.requests.forget()
        unlocks.cancelPending()
    }

    /** P5: I stop being somebody's partner. They leave my list even if reading it again fails. */
    suspend fun stopSupporting(friend: UUID): Outcome<Unit, PartnerError> =
        services.partners.stopSupporting(friend).alsoDone {
            changed { now -> now.copy(friends = now.friends.filterNot { it.id == friend }) }
            refresh()
        }

    internal fun changed(change: (People) -> People) {
        changes += 1
        people.update(change)
    }

    private companion object {
        const val READ_AGAIN = 3
    }
}
