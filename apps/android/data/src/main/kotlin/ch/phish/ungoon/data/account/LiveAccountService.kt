package ch.phish.ungoon.data.account

import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.map
import ch.phish.ungoon.data.OutcomeScope
import ch.phish.ungoon.data.net.AuthState
import ch.phish.ungoon.data.net.AuthUser
import ch.phish.ungoon.data.net.SignInError
import ch.phish.ungoon.data.net.SupabaseClient
import ch.phish.ungoon.data.outcome
import ch.phish.ungoon.data.partner.PartnerCalls
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerSharing
import ch.phish.ungoon.data.partner.PerSignIn
import ch.phish.ungoon.data.wire.ControlBodies
import ch.phish.ungoon.data.wire.IdRow
import ch.phish.ungoon.data.wire.ProfileRow
import ch.phish.ungoon.data.wire.SharingRow
import kotlinx.coroutines.flow.StateFlow
import java.time.Instant
import java.util.UUID

/** [now] is trusted time. */
class LiveAccountService(private val client: SupabaseClient, now: () -> Instant) : AccountService {
    private val calls = PartnerCalls(client, now)
    private val memory = PerSignIn(::Memory)

    private sealed interface Profile {
        data object Unknown : Profile
        data object Missing : Profile
        class Present(val name: String) : Profile
    }

    private class Memory {
        @Volatile
        var profile: Profile = Profile.Unknown

        /** Asked for before there was a profile. */
        @Volatile
        var discreet: Boolean? = null
    }

    override val authState: StateFlow<AuthState> get() = client.authState

    override val supportsEmailCode: Boolean get() = client.supportsEmailCode

    override suspend fun currentAccount(): Outcome<Account?, PartnerError> {
        val user = when (val found = calls.user()) {
            is Outcome.Success -> found.value
            is Outcome.Refused ->
                return if (found.error == PartnerError.NotSignedIn) Outcome.Success(null) else found
        }
        return Outcome.Success(account(user))
    }

    override suspend fun signInWithGoogle(idToken: String, rawNonce: String): Outcome<Account, SignInError> =
        client.signInWithGoogle(idToken, rawNonce).map { account(it) }

    override suspend fun sendEmailCode(email: String): Outcome<Unit, SignInError> = client.sendEmailCode(email)

    override suspend fun signInWithEmailCode(email: String, code: String): Outcome<Account, SignInError> =
        client.signInWithEmailCode(email, code).map { account(it) }

    override suspend fun signOut(): Boolean = client.signOut()

    override suspend fun setDisplayName(name: String): Outcome<Account, PartnerError> = outcome {
        if (!isDisplayName(name)) refuse(PartnerError.NameNotAllowed)
        val me = user()
        val memory = memory.of(me)
        val isCreated = loadProfile(me) == Profile.Missing &&
            calls.insert("profiles", ControlBodies.newProfile(me.userId, name, memory.discreet)).orRefuse()
        // There already, also when another phone was faster.
        if (!isCreated) patch(me, ControlBodies.displayName(name))
        memory.profile = Profile.Present(name)
        Account(name, me.method, needsName = false)
    }

    override suspend fun setDiscreetNotifications(on: Boolean): Outcome<Unit, PartnerError> = outcome {
        val me = user()
        memory.of(me).discreet = on
        if (loadProfile(me) != Profile.Missing) patch(me, ControlBodies.discreet(on))
    }

    override suspend fun setPartnerView(view: PartnerView): Outcome<Unit, PartnerError> = outcome {
        val me = user()
        when {
            loadProfile(me) != Profile.Missing -> patch(me, ControlBodies.partnerView(view))
            // Without a profile the server shows the overall state anyway; kinds cannot be opened yet.
            view == PartnerView.PER_MODULE -> refuse(PartnerError.Server)
        }
    }

    override suspend fun partnerSharing(): Outcome<PartnerSharing, PartnerError> = outcome {
        user()
        val row = calls.decodeList(
            SharingRow.serializer(), calls.rpc("my_partner_sharing", ControlBodies.EMPTY).orRefuse(),
        ).orRefuse().firstOrNull()
        row?.let { PartnerSharing(it.view, it.publishedKinds, it.earlierKinds) }
            ?: PartnerSharing(PartnerView.OVERALL)
    }

    override suspend fun exportData(): Outcome<String, PartnerError> =
        calls.rpc("export_my_data", ControlBodies.EMPTY)

    override suspend fun deleteAccount(): Outcome<AppleSignIn, PartnerError> = outcome {
        val me = user()
        val open = calls.decodeList(
            IdRow.serializer(),
            calls.read("partnerships", "select" to "id", "status" to "in.(pending,active)").orRefuse(),
        ).orRefuse()
        for (pairing in open) {
            val ended = calls.function("pairing", ControlBodies.endPairing(pairing.id))
            // Gone already: the goal is reached.
            if (ended.errorOrNull != PartnerError.NotFound) ended.orRefuse()
        }
        calls.rpc("delete_my_account", ControlBodies.EMPTY).orRefuse()
        client.signOut()
        if ("apple" in me.providers) AppleSignIn.REMOVE_BY_HAND else AppleSignIn.NOT_USED
    }

    override suspend fun registerPush(registration: PushRegistration): Outcome<Unit, PartnerError> = outcome {
        val address = registration.address
        if (!address.isValid) refuse(PartnerError.Server)
        calls.rpc(
            "register_android_push",
            ControlBodies.pushAddress(registration.deviceId, address.value, address.kind.code),
        ).orRefuse()
    }

    override suspend fun unregisterPush(deviceId: UUID): Outcome<Unit, PartnerError> = outcome {
        calls.rpc("unregister_device_token", ControlBodies.device(deviceId)).orRefuse()
    }

    override suspend fun claimDevice(deviceId: UUID): Outcome<Unit, PartnerError> = outcome {
        calls.rpc("claim_device", ControlBodies.device(deviceId)).orRefuse()
    }

    /** Never fails: somebody is signed in even when the name cannot be read now. */
    private suspend fun account(user: AuthUser): Account {
        val profile = outcome { loadProfile(user) }.valueOrNull
        return Account((profile as? Profile.Present)?.name, user.method, needsName = profile == Profile.Missing)
    }

    private suspend fun OutcomeScope<PartnerError>.user(): AuthUser = calls.user().orRefuse()

    /** Read once per sign-in. */
    private suspend fun OutcomeScope<PartnerError>.loadProfile(user: AuthUser): Profile {
        val memory = memory.of(user)
        if (memory.profile == Profile.Unknown) {
            val row = calls.decodeList(
                ProfileRow.serializer(),
                calls.read("profiles", "select" to "id,display_name", "id" to "eq.${user.userId}").orRefuse(),
            ).orRefuse().firstOrNull()
            memory.profile = row?.let { Profile.Present(it.displayName) } ?: Profile.Missing
        }
        return memory.profile
    }

    private suspend fun OutcomeScope<PartnerError>.patch(user: AuthUser, body: String) {
        calls.patch("profiles", "id" to "eq.${user.userId}", body).orRefuse()
    }

    override fun toString(): String = "LiveAccountService"
}
