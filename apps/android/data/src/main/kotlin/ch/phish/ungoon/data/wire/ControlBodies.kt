package ch.phish.ungoon.data.wire

import ch.phish.ungoon.core.privacy.ModuleStatePayload
import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.privacy.SquadAction
import ch.phish.ungoon.core.privacy.StreakCountPayload
import ch.phish.ungoon.core.privacy.WireJson
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.util.UUID

/**
 * Every request body that is not a payload of `:core`: an action word, an id, a code or a switch.
 *
 * PRIVACY (brief D7): the only texts a person types are the display name, the invite code and, on the local test stack,
 * the email address. A new key has to be added to [keys] too; the tests compare every body that is sent with that list.
 */
internal object ControlBodies {
    val keys: Set<String> = setOf(
        "action", "code", "partnership_id", "request_id", "accept", "decision", "granted_minutes",
        "id", "display_name", "discreet_notifications", "partner_view",
        "p_user", "p_limit", "p_id", "p_request_id", "p_modules", "p_counts",
        "p_device_id", "p_address", "p_address_kind",
        "user_id", "share_streak", "share_struggling_signal",
    )

    /** Sign-in only (`/auth/v1`). */
    val signInKeys: Set<String> =
        setOf("provider", "id_token", "nonce", "refresh_token", "email", "create_user", "type", "token")

    const val EMPTY = "{}"

    // Sign-in

    @Serializable
    private class IdToken(
        val provider: String,
        @SerialName("id_token") val idToken: String,
        val nonce: String,
    )

    @Serializable
    private class RefreshToken(@SerialName("refresh_token") val refreshToken: String)

    @Serializable
    private class EmailCode(val email: String, @SerialName("create_user") val createUser: Boolean)

    @Serializable
    private class VerifyEmailCode(val type: String, val email: String, val token: String)

    fun idToken(token: String, rawNonce: String): String =
        WireJson.encode(IdToken.serializer(), IdToken("google", token, rawNonce))

    fun refresh(token: String): String = WireJson.encode(RefreshToken.serializer(), RefreshToken(token))

    fun emailCode(email: String): String = WireJson.encode(EmailCode.serializer(), EmailCode(email, createUser = true))

    fun verifyEmailCode(email: String, code: String): String =
        WireJson.encode(VerifyEmailCode.serializer(), VerifyEmailCode("email", email, code))

    // Profile

    @Serializable
    private class Profile(
        val id: ServerId? = null,
        @SerialName("display_name") val displayName: String? = null,
        @SerialName("discreet_notifications") val discreet: Boolean? = null,
        @SerialName("partner_view") val partnerView: PartnerView? = null,
    )

    fun newProfile(id: UUID, name: String, discreet: Boolean?): String =
        WireJson.encode(Profile.serializer(), Profile(id, name, discreet))

    fun displayName(name: String): String = WireJson.encode(Profile.serializer(), Profile(displayName = name))

    fun discreet(on: Boolean): String = WireJson.encode(Profile.serializer(), Profile(discreet = on))

    fun partnerView(view: PartnerView): String =
        WireJson.encode(Profile.serializer(), Profile(partnerView = view))

    // `pairing`

    @Serializable
    private class Pairing(
        val action: String,
        val code: String? = null,
        @SerialName("partnership_id") val partnershipId: ServerId? = null,
        @SerialName("request_id") val requestId: ServerId? = null,
        val accept: Boolean? = null,
    )

    private fun pairing(body: Pairing): String = WireJson.encode(Pairing.serializer(), body)

    fun createInvite(): String = pairing(Pairing("create_invite"))
    fun lookUp(code: String): String = pairing(Pairing("lookup", code = code))
    fun accept(code: String): String = pairing(Pairing("accept", code = code))
    fun endPairing(id: UUID): String = pairing(Pairing("end", partnershipId = id))
    fun requestBack(pairing: UUID): String = pairing(Pairing("request_back", partnershipId = pairing))
    fun respondBack(request: UUID, accept: Boolean): String =
        pairing(Pairing("respond_back", requestId = request, accept = accept))
    fun cancelBack(request: UUID): String = pairing(Pairing("cancel_back", requestId = request))

    // Requests

    @Serializable
    private class Respond(
        @SerialName("request_id") val requestId: ServerId,
        val decision: String,
        @SerialName("granted_minutes") val grantedMinutes: Int? = null,
    )

    fun approve(request: UUID, minutes: Int?): String =
        WireJson.encode(Respond.serializer(), Respond(request, "approve", minutes))

    fun deny(request: UUID): String = WireJson.encode(Respond.serializer(), Respond(request, "deny"))

    // RPC parameters

    @Serializable
    private class UserParams(
        @SerialName("p_user") val user: ServerId,
        @SerialName("p_limit") val limit: Int? = null,
    )

    @Serializable
    private class NoticeParams(@SerialName("p_id") val id: ServerId)

    @Serializable
    private class WithdrawParams(@SerialName("p_request_id") val id: ServerId)

    @Serializable
    private class ModulesParams(@SerialName("p_modules") val modules: List<ModuleStatePayload>)

    @Serializable
    private class CountsParams(@SerialName("p_counts") val counts: List<StreakCountPayload>)

    @Serializable
    private class DeviceParams(
        @SerialName("p_device_id") val deviceId: ServerId,
        @SerialName("p_address") val address: String? = null,
        @SerialName("p_address_kind") val kind: String? = null,
    )

    fun user(id: UUID, limit: Int? = null): String = WireJson.encode(UserParams.serializer(), UserParams(id, limit))
    fun notice(id: UUID): String = WireJson.encode(NoticeParams.serializer(), NoticeParams(id))
    fun withdraw(request: UUID): String = WireJson.encode(WithdrawParams.serializer(), WithdrawParams(request))
    fun modules(states: List<ModuleStatePayload>): String =
        WireJson.encode(ModulesParams.serializer(), ModulesParams(states))
    fun counts(counts: List<StreakCountPayload>): String =
        WireJson.encode(CountsParams.serializer(), CountsParams(counts))
    fun device(id: UUID): String = WireJson.encode(DeviceParams.serializer(), DeviceParams(id))
    fun pushAddress(device: UUID, address: String, kind: String): String =
        WireJson.encode(DeviceParams.serializer(), DeviceParams(device, address, kind))

    // `squad`

    @Serializable
    private class Squad(
        val action: SquadAction,
        val code: String? = null,
        @SerialName("user_id") val userId: ServerId? = null,
        @SerialName("share_streak") val shareStreak: Boolean? = null,
        @SerialName("share_struggling_signal") val shareAnswer: Boolean? = null,
    )

    fun squad(action: SquadAction, member: UUID? = null): String =
        WireJson.encode(Squad.serializer(), Squad(action, userId = member))

    fun joinSquad(code: String): String = WireJson.encode(Squad.serializer(), Squad(SquadAction.JOIN, code = code))

    fun squadSharing(streak: Boolean?, answer: Boolean?): String = WireJson.encode(
        Squad.serializer(), Squad(SquadAction.SET_SHARING, shareStreak = streak, shareAnswer = answer),
    )
}
