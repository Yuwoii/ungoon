package ch.phish.ungoon.state

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.account.AppleSignIn
import ch.phish.ungoon.data.account.PushAddress
import ch.phish.ungoon.data.net.SignInError
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.work.PushSituation
import ch.phish.ungoon.data.work.PushSync

/** T2-Deleted. */
data class DeletedAccount(
    val apple: AppleSignIn,
    /** False: the notes on this phone are still there. Offer `Journal.erase` again. */
    val isJournalErased: Boolean,
)

/**
 * P2, T2, ON-5, PR-4: my account. Signing out or deleting it never loosens a block (W-Q5). Signing out while paired
 * does not silence reports either: they are kept and sent after the next sign-in, if there is a partner then.
 */
class Accounts internal constructor(
    private val services: Services,
    private val device: DeviceState,
    private val people: PeopleState,
    private val sharing: Sharing,
    private val consent: Consent,
    private val partners: Partners,
    private val requests: Requests,
    private val squads: Squads,
    private val notifications: Notifications,
    private val journal: Journal,
) {
    private val push = PushSync(services.store, services.accounts, services.phone::pushAddress)

    init {
        partners.syncPush = ::syncPush
        squads.onMembershipChange = ::syncPush
        notifications.syncPush = ::syncPush
    }

    /** The email code exists only on the local test stack. */
    val supportsEmailCode: Boolean get() = services.accounts.supportsEmailCode

    /** [rawNonce]: the one whose SHA-256 went to Google for this token. */
    suspend fun signInWithGoogle(idToken: String, rawNonce: String): Outcome<Account, SignInError> =
        services.accounts.signInWithGoogle(idToken, rawNonce).alsoDone(::signedIn)

    suspend fun sendEmailCode(email: String): Outcome<Unit, SignInError> = services.accounts.sendEmailCode(email)

    suspend fun signInWithEmailCode(email: String, code: String): Outcome<Account, SignInError> =
        services.accounts.signInWithEmailCode(email, code).alsoDone(::signedIn)

    /** P2-DisplayName. With `Account.needsName` nothing can be shared before this. */
    suspend fun setDisplayName(name: String): Outcome<Account, PartnerError> =
        services.accounts.setDisplayName(name).alsoDone { account -> people.update { it.copy(account = account) } }

    /** The privacy switch goes first: my partner's very first push already follows it (PR-5). */
    private suspend fun signedIn(account: Account) {
        partners.changed { it.copy(account = account) }
        push.signedIn()
        consent.signedIn()
        notifications.forgetPrivacySync()
        notifications.syncPrivacy()
        partners.refresh()
        requests.refresh()
        // Reports kept while signed out went out in the refresh. Without a partner now there is nobody to tell.
        if (device.snapshot?.keepsReportsSignedOut == true && people.now.isKnown) {
            if (!people.now.hasPartner) sharing.reports.clear()
            device.update { it.copy(keepsReportsSignedOut = false) }
        }
    }

    /** False: signed out, but the stored session could not be deleted and would be back later. Call it again. */
    suspend fun signOut(): Boolean {
        // While the session still exists: afterwards nobody could remove the address.
        push.willSignOut()
        val wasPaired = sharing.isPaired()
        val held = device.snapshot
        val isForgotten = services.accounts.signOut()
        forget()
        // The pairing itself is not over: what happens meanwhile is still reported, after the next sign-in.
        if (wasPaired) {
            device.update {
                it.copy(
                    keepsReportsSignedOut = true,
                    tamperQueue = held?.tamperQueue.orEmpty(),
                    tamperTried = held?.tamperTried.orEmpty(),
                )
            }
        }
        return isForgotten
    }

    suspend fun export(): Outcome<String, PartnerError> = services.accounts.exportData()

    /** PR-4. The private notes on this phone go too; modules and streaks stay. */
    suspend fun delete(): Outcome<DeletedAccount, PartnerError> {
        val apple = services.accounts.deleteAccount().getOrElse { return Outcome.Refused(it) }
        push.willSignOut()
        forget()
        return Outcome.Success(DeletedAccount(apple, journal.erase()))
    }

    private suspend fun forget() {
        partners.changed { People(isKnown = true) }
        partners.partnerGone()
        requests.clear()
        squads.signedOut()
        partners.notices.forget()
        notifications.forgetPrivacySync()
        device.update { it.withoutAccount() }
    }

    // Push

    internal suspend fun syncPush() {
        val known = people.now
        val hasOne = known.partner != MyPartner.None || known.friends.isNotEmpty() || squads.state.value.isIn == true
        // "Nobody" counts only once everything was read: an offline start must not delete a squad member's address.
        val hasRelationship = if (hasOne) true else if (known.isKnown && squads.state.value.isIn != null) false else null
        push.sync(PushSituation(known.isSignedIn, isNotificationAllowed(), hasRelationship))
    }

    private suspend fun isNotificationAllowed() =
        (notifications.permission.value ?: notifications.read()) == NotificationPermission.ALLOWED

    /** From the push service, whenever it hands out a new one. */
    suspend fun pushAddressChanged(address: PushAddress) {
        push.receive(address)
        syncPush()
    }
}
