package ch.phish.ungoon.data.fake

import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.OutcomeScope
import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.account.AccountService
import ch.phish.ungoon.data.account.AppleSignIn
import ch.phish.ungoon.data.account.PushRegistration
import ch.phish.ungoon.data.account.SignInMethod
import ch.phish.ungoon.data.account.isDisplayName
import ch.phish.ungoon.data.net.AuthState
import ch.phish.ungoon.data.net.AuthUser
import ch.phish.ungoon.data.net.SignInError
import ch.phish.ungoon.data.outcome
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerSharing
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.UUID

/** For previews and tests: an account in memory. Everything that would be sent is recorded. */
class FakeAccountService(account: Account? = null) : AccountService {
    var account: Account? = account
        set(value) {
            field = value
            mutableState.value = stateOf(value)
        }
    var isOffline = false

    /** The next call fails with this, once. */
    var nextError: PartnerError? = null
    var nextSignInError: SignInError? = null
    var sharing = PartnerSharing(PartnerView.OVERALL)

    /** Every call with an effect, in order. */
    val calls = mutableListOf<String>()
    val partnerViews = mutableListOf<PartnerView>()
    val pushRegistrations = mutableMapOf<UUID, PushRegistration>()
    val claimedDevices = mutableListOf<UUID>()
    var discreetNotifications: Boolean? = null
        private set

    private val mutableState = MutableStateFlow(stateOf(account))
    override val authState: StateFlow<AuthState> = mutableState.asStateFlow()
    override val supportsEmailCode = true

    /** Something else that happens while [currentAccount] is being answered. Once. */
    var duringCurrentAccount: (suspend () -> Unit)? = null

    override suspend fun currentAccount(): Outcome<Account?, PartnerError> = Outcome.Success(account).also {
        val meanwhile = duringCurrentAccount
        duringCurrentAccount = null
        meanwhile?.invoke()
    }

    override suspend fun signInWithGoogle(idToken: String, rawNonce: String): Outcome<Account, SignInError> =
        signIn(SignInMethod.GOOGLE)

    override suspend fun sendEmailCode(email: String): Outcome<Unit, SignInError> =
        signInError()?.let { Outcome.Refused(it) } ?: Outcome.ok

    override suspend fun signInWithEmailCode(email: String, code: String): Outcome<Account, SignInError> =
        signIn(SignInMethod.EMAIL)

    override suspend fun signOut(): Boolean {
        calls += "signOut"
        account = null
        return true
    }

    override suspend fun setDisplayName(name: String): Outcome<Account, PartnerError> = outcome {
        val current = call("setDisplayName")
        if (!isDisplayName(name)) refuse(PartnerError.NameNotAllowed)
        current.copy(displayName = name, needsName = false).also { account = it }
    }

    override suspend fun setDiscreetNotifications(on: Boolean): Outcome<Unit, PartnerError> = outcome {
        call("setDiscreetNotifications")
        discreetNotifications = on
    }

    override suspend fun setPartnerView(view: PartnerView): Outcome<Unit, PartnerError> = outcome {
        call("setPartnerView")
        sharing = sharing.copy(view = view)
        partnerViews += view
    }

    override suspend fun partnerSharing(): Outcome<PartnerSharing, PartnerError> = outcome {
        call("partnerSharing")
        sharing
    }

    override suspend fun exportData(): Outcome<String, PartnerError> = outcome {
        call("exportData")
        "{}"
    }

    override suspend fun deleteAccount(): Outcome<AppleSignIn, PartnerError> = outcome {
        val method = call("deleteAccount").method
        account = null
        pushRegistrations.clear()
        if (method == SignInMethod.APPLE) AppleSignIn.REMOVE_BY_HAND else AppleSignIn.NOT_USED
    }

    override suspend fun registerPush(registration: PushRegistration): Outcome<Unit, PartnerError> = outcome {
        call("registerPush")
        pushRegistrations[registration.deviceId] = registration
    }

    override suspend fun unregisterPush(deviceId: UUID): Outcome<Unit, PartnerError> = outcome {
        call("unregisterPush")
        pushRegistrations -= deviceId
    }

    override suspend fun claimDevice(deviceId: UUID): Outcome<Unit, PartnerError> = outcome {
        call("claimDevice")
        claimedDevices += deviceId
    }

    private fun OutcomeScope<PartnerError>.call(name: String): Account {
        calls += name
        nextError?.let {
            nextError = null
            refuse(it)
        }
        if (isOffline) refuse(PartnerError.Offline)
        return account ?: refuse(PartnerError.NotSignedIn)
    }

    private fun signIn(method: SignInMethod): Outcome<Account, SignInError> {
        calls += "signIn"
        signInError()?.let { return Outcome.Refused(it) }
        val signedIn = account ?: Account(displayName = null, method, needsName = true)
        account = signedIn
        return Outcome.Success(signedIn)
    }

    private fun signInError(): SignInError? =
        nextSignInError.also { nextSignInError = null } ?: SignInError.OFFLINE.takeIf { isOffline }

    private fun stateOf(account: Account?): AuthState = if (account == null) {
        AuthState.SignedOut(byServer = false)
    } else {
        AuthState.SignedIn(AuthUser(myId, setOf(account.method.name.lowercase()), signInId = 1))
    }

    companion object {
        val myId: UUID = UUID.fromString("5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11")
    }
}
