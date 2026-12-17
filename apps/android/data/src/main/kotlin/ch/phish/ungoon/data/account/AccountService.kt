package ch.phish.ungoon.data.account

import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.net.AuthState
import ch.phish.ungoon.data.net.SignInError
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerSharing
import kotlinx.coroutines.flow.StateFlow
import java.util.UUID

/** My account (P2, T2, ON-5, PR-4) and this phone's push address. */
interface AccountService {
    val authState: StateFlow<AuthState>

    /** Only on the local test stack. */
    val supportsEmailCode: Boolean

    /** Null = nobody is signed in. Offline it still answers, without a name that was never read. */
    suspend fun currentAccount(): Outcome<Account?, PartnerError>

    /** [rawNonce]: the one whose SHA-256 was given to Google for this [idToken]. */
    suspend fun signInWithGoogle(idToken: String, rawNonce: String): Outcome<Account, SignInError>

    suspend fun sendEmailCode(email: String): Outcome<Unit, SignInError>

    suspend fun signInWithEmailCode(email: String, code: String): Outcome<Account, SignInError>

    /**
     * Works offline too. Call [unregisterPush] before, while the session still exists. False: signed out, but the
     * stored session could not be deleted and would be back after a restart. Call it again then.
     */
    suspend fun signOut(): Boolean

    suspend fun setDisplayName(name: String): Outcome<Account, PartnerError>

    /** PR-5: the server writes my partner's pushes by this. Before the profile exists it is remembered for it. */
    suspend fun setDiscreetNotifications(on: Boolean): Outcome<Unit, PartnerError>

    /** PA-8. Success means the server has it. Only `PartnerKindGate` calls this: it has to know every write. */
    suspend fun setPartnerView(view: PartnerView): Outcome<Unit, PartnerError>

    /** PA-8: what the server holds of my own sharing. */
    suspend fun partnerSharing(): Outcome<PartnerSharing, PartnerError>

    /** T2 export: everything the server has about me, as JSON. */
    suspend fun exportData(): Outcome<String, PartnerError>

    /** PR-4: ends every pairing (so the other side is told), deletes the account, signs out. */
    suspend fun deleteAccount(): Outcome<AppleSignIn, PartnerError>

    /** At every start while signed in, and whenever the address changes. */
    suspend fun registerPush(registration: PushRegistration): Outcome<Unit, PartnerError>

    /** Fine when there is nothing to remove. */
    suspend fun unregisterPush(deviceId: UUID): Outcome<Unit, PartnerError>

    /** After every sign-in: this installation no longer belongs to the account before. */
    suspend fun claimDevice(deviceId: UUID): Outcome<Unit, PartnerError>
}
