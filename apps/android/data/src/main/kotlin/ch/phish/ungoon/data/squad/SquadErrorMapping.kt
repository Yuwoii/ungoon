package ch.phish.ungoon.data.squad

import ch.phish.ungoon.data.net.HttpAnswer
import ch.phish.ungoon.data.net.TransportError
import ch.phish.ungoon.data.partner.RetryWindows
import ch.phish.ungoon.data.wire.ServerError
import java.time.Instant

internal fun TransportError.toSquadError(): SquadError = when (this) {
    TransportError.OFFLINE -> SquadError.Offline
    TransportError.NOT_SIGNED_IN -> SquadError.NotSignedIn
    TransportError.SESSION_UNREADABLE, TransportError.FAILED -> SquadError.Server
}

/** [isCode]: a code was tried, so a 404 is about the code. */
internal fun HttpAnswer.toSquadError(now: Instant, isCode: Boolean = false): SquadError {
    val details = ServerError.from(body)
    return when (status) {
        401, 403 -> SquadError.NotSignedIn
        404 -> if (isCode || details.error == "invalid_code") SquadError.InvalidCode else SquadError.NotInSquad
        409 -> when (details.error) {
            "already_in_squad", "in_squad" -> SquadError.AlreadyInSquad
            "squad_full" -> SquadError.SquadFull
            "invite_limit" -> SquadError.InviteLimit
            "profile_required" -> SquadError.NotSignedIn
            else -> SquadError.Server
        }
        429 -> if (details.error == "daily_limit") {
            SquadError.CheerLimit
        } else {
            SquadError.RateLimited(details.retryAt ?: (now + RetryWindows.codeBrake))
        }
        400 -> when {
            details.error == "invalid_week" || details.message == "UG_INVALID_WEEK" -> SquadError.InvalidWeek
            details.message == "UG_NOT_FOUND" -> SquadError.NotInSquad
            details.message == "UG_AUTH_REQUIRED" || details.message == "UG_PROFILE_REQUIRED" ->
                SquadError.NotSignedIn
            else -> SquadError.Server
        }
        else -> SquadError.Server
    }
}
