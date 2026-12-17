package ch.phish.ungoon.data.partner

import java.time.Instant

/** Why a partner or account call failed. The screens turn it into text; a raw code is never shown. */
sealed interface PartnerError {
    /** No connection. Nothing else is called offline. */
    data object Offline : PartnerError

    /** P4-RateLimited, X5-Throttled, S8-LimitReached. */
    data class RateLimited(val retryAt: Instant) : PartnerError

    /** P4-Error: the same for an unknown, expired and used code (PA-2). */
    data object InvalidCode : PartnerError

    /** P4-Self. */
    data object OwnInvite : PartnerError

    /** P4-AlreadyPaired: the inviter already has a partner. The name is for the screen, never for a log. */
    data class AlreadyPaired(val name: String) : PartnerError {
        override fun toString(): String = "AlreadyPaired"
    }

    /** P4-PartnerCap: already partner for 5 people. */
    data object PartnerCap : PartnerError

    /** Already answered, expired or withdrawn. */
    data object RequestClosed : PartnerError
    data object NotSignedIn : PartnerError

    /** Not mine, or no longer there (the server never says which). */
    data object NotFound : PartnerError

    /** PA-7: the person I support is my partner already. */
    data object AlreadyMutual : PartnerError

    /** PA-7: I asked for a partner-back but have a partner of my own. */
    data object OwnPartnerExists : PartnerError

    /** P2: the server refused the display name. */
    data object NameNotAllowed : PartnerError
    data object Server : PartnerError
}
