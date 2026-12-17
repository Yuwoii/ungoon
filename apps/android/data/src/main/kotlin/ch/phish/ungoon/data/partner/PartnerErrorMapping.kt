package ch.phish.ungoon.data.partner

import ch.phish.ungoon.data.net.HttpAnswer
import ch.phish.ungoon.data.net.TransportError
import ch.phish.ungoon.data.wire.ServerError
import java.time.Duration
import java.time.Instant

/** Which call failed: the same answer means different things on different screens. */
internal enum class CallContext {
    GENERAL,

    /** `pairing` `lookup` and `accept` (P4). */
    INVITE_CODE,

    /** `unlock-respond` (P6). */
    ANSWER,

    /** `sos` (X5). */
    SOS,

    /** `pairing` `request_back` (PA-7). */
    REQUEST_BACK,

    /** `pairing` `respond_back` and `cancel_back` (PA-7). */
    RESPOND_BACK,
}

internal object RetryWindows {
    /** Between two unlock requests or two "hard moments". */
    val tooSoon: Duration = Duration.ofMinutes(10)
    val dailyLimit: Duration = Duration.ofHours(24)

    /** The brake on wrong invite codes. */
    val codeBrake: Duration = Duration.ofHours(1)
}

internal fun TransportError.toPartnerError(): PartnerError = when (this) {
    TransportError.OFFLINE -> PartnerError.Offline
    TransportError.NOT_SIGNED_IN -> PartnerError.NotSignedIn
    // Not "signed out": the session is still there.
    TransportError.SESSION_UNREADABLE, TransportError.FAILED -> PartnerError.Server
}

/** [name]: of the inviter or asker, for [PartnerError.AlreadyPaired]. */
internal fun HttpAnswer.toPartnerError(now: Instant, context: CallContext, name: String = ""): PartnerError {
    val details = ServerError.from(body)
    return when (status) {
        // 403: only a confirmed account may try codes (PA-2).
        401, 403 -> PartnerError.NotSignedIn
        404 -> when (context) {
            CallContext.INVITE_CODE -> PartnerError.InvalidCode
            CallContext.ANSWER, CallContext.RESPOND_BACK -> PartnerError.RequestClosed
            else -> PartnerError.NotFound
        }
        409 -> conflict(details.error, context, name)
        410 -> PartnerError.RequestClosed
        429 -> PartnerError.RateLimited(details.retryAt ?: (now + retryWindow(details.error, context)))
        400 -> when (details.message) {
            "UG_NOT_FOUND" -> PartnerError.NotFound
            "UG_NAME_NOT_ALLOWED" -> PartnerError.NameNotAllowed
            "UG_NOT_PENDING" -> PartnerError.RequestClosed
            "UG_AUTH_REQUIRED", "UG_PROFILE_REQUIRED" -> PartnerError.NotSignedIn
            else -> PartnerError.Server
        }
        else -> PartnerError.Server
    }
}

private fun conflict(code: String?, context: CallContext, name: String): PartnerError = when (code) {
    "self_pairing" -> PartnerError.OwnInvite
    "inviter_has_partner" -> PartnerError.AlreadyPaired(name)
    "partner_limit" -> PartnerError.PartnerCap
    "not_pending" -> PartnerError.RequestClosed
    "profile_required" -> PartnerError.NotSignedIn
    "already_mutual" -> PartnerError.AlreadyMutual
    "already_has_partner" -> when (context) {
        CallContext.REQUEST_BACK -> PartnerError.OwnPartnerExists
        CallContext.RESPOND_BACK -> PartnerError.AlreadyPaired(name)
        else -> PartnerError.Server
    }
    else -> PartnerError.Server
}

/** The documented windows, for an answer without `retry_at`. */
private fun retryWindow(code: String?, context: CallContext): Duration = when {
    code == "daily_limit" -> RetryWindows.dailyLimit
    code == "too_soon" || context == CallContext.SOS -> RetryWindows.tooSoon
    else -> RetryWindows.codeBrake
}
