package ch.phish.ungoon.state

import java.util.UUID

/**
 * The content of a push or of one of our own reminders: a closed word and an id (D7). It opens a screen and makes the
 * app ask the server; it never changes anything by itself (UR-3).
 */
data class PushMessage(val type: String, val requestId: UUID? = null) {
    val destination: PushDestination
        get() = when {
            type.startsWith("squad_") -> PushDestination.SQUAD
            else -> destinations[type] ?: PushDestination.HOME
        }

    val isSquadRemoval: Boolean get() = type == "squad_removed"
    val isSquadReminder: Boolean get() = type == SQUAD_REMINDER

    companion object {
        /** Set on this phone only. */
        const val SQUAD_REMINDER = "squad_checkin_reminder"
        const val CHECK_IN_REMINDER = "checkin_reminder"

        const val KEY_TYPE = "type"
        const val KEY_REQUEST = "request_id"

        /** Null: not one of ours. */
        fun of(type: String?, requestId: String?): PushMessage? {
            if (type.isNullOrEmpty() || type.length > LONGEST_TYPE) return null
            val id = try {
                requestId?.let(UUID::fromString)
            } catch (_: IllegalArgumentException) {
                null
            }
            return PushMessage(type, id)
        }

        private const val LONGEST_TYPE = 64

        private val destinations = mapOf(
            "unlock_requested" to PushDestination.ANSWER_REQUEST,
            "weakening_requested" to PushDestination.ANSWER_REQUEST,
            "unlock_approved" to PushDestination.UNLOCK_STATUS,
            "unlock_denied" to PushDestination.UNLOCK_STATUS,
            "unlock_expired" to PushDestination.UNLOCK_STATUS,
            "weakening_approved" to PushDestination.WEAKENING_ANSWER,
            "weakening_denied" to PushDestination.WEAKENING_ANSWER,
            "weakening_expired" to PushDestination.WEAKENING_ANSWER,
            "auth_revoked" to PushDestination.ALERTS,
            "web_blocker_off" to PushDestination.ALERTS,
            "heartbeat_missing" to PushDestination.ALERTS,
            "back_online" to PushDestination.ALERTS,
            "protection_restored" to PushDestination.ALERTS,
            "module_weakened" to PushDestination.ALERTS,
            "weakening_started" to PushDestination.ALERTS,
            "weakening_cancelled" to PushDestination.ALERTS,
            "threshold_raised" to PushDestination.ALERTS,
            "sos" to PushDestination.ALERTS,
            "partner_paired" to PushDestination.PARTNER_TAB,
            "partner_back_requested" to PushDestination.REQUESTS,
            // Home shows M1-UnpairedCard; that friend is no longer in my list.
            "partner_unpaired" to PushDestination.HOME,
        )
    }
}

enum class PushDestination {
    /** P6. */
    ANSWER_REQUEST,

    /** S9. */
    UNLOCK_STATUS,

    /** M2 with the answer of M7. */
    WEAKENING_ANSWER,

    /** P7 of the one friend, else the Partner tab. */
    ALERTS,
    PARTNER_TAB,
    REQUESTS,
    SQUAD,
    HOME,
}
