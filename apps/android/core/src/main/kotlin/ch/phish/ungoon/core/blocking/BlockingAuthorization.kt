package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.rules.Coded
import java.time.Duration

/** Whether Loggout may block at all: usage access **and** "display over other apps" (Screen Time access on iPhone). */
enum class BlockingAuthorization(override val code: String) : Coded {
    /** Never set up. */
    NOT_DETERMINED("not_determined"),
    DENIED("denied"),
    APPROVED("approved"),
    ;

    companion object {
        fun of(usageAccess: Boolean, overlay: Boolean, wasEverApproved: Boolean): BlockingAuthorization = when {
            usageAccess && overlay -> APPROVED
            wasEverApproved -> DENIED
            else -> NOT_DETERMINED
        }
    }
}

/**
 * When an answer counts: approved at once, anything else only if it is still so after [window]. It only reads, it never
 * asks for access. Both functions are injected, so tests do not wait.
 */
data class AuthorizationSettle(val interval: Duration, val window: Duration) {
    /** How often a "no" is read again: the window in whole intervals, rounded up. */
    val rereadLimit: Int
        get() {
            if (interval <= Duration.ZERO || window <= Duration.ZERO) return 0
            // Not `window.dividedBy(interval)`: Android only has it from version 12 on.
            val step = interval.toNanos()
            val whole = window.toNanos() / step
            return (if (whole * step < window.toNanos()) whole + 1 else whole).toInt()
        }

    suspend fun settled(
        read: suspend () -> BlockingAuthorization,
        pause: suspend (Duration) -> Unit,
    ): BlockingAuthorization {
        var status = read()
        var left = rereadLimit
        while (status != BlockingAuthorization.APPROVED && left > 0) {
            pause(interval)
            status = read()
            left--
        }
        return status
    }

    companion object {
        /** The iPhone's values: about 3 s in steps of 300 ms. For screens that must not flicker. */
        val standard = AuthorizationSettle(Duration.ofMillis(300), Duration.ofSeconds(3))
    }
}
