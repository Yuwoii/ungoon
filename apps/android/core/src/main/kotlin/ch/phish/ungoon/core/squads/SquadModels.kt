package ch.phish.ungoon.core.squads

import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.LocalDay
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Duration
import java.time.Instant
import java.util.UUID

/** Why a squad action is refused. The app maps it to texts. */
enum class SquadRefusal {
    /** SQ-1: one squad per person. */
    ALREADY_IN_SQUAD,

    /** Members and open codes together are at 8. */
    SQUAD_FULL,

    /** D2: 3 open codes. */
    TOO_MANY_OPEN_INVITES,
    NOT_A_MEMBER,

    /** SQ-11: only the owner removes. */
    NOT_OWNER,

    /** SQ-11: leave instead. */
    CANNOT_REMOVE_SELF,

    // Cheers (SQ-9)
    CANNOT_CHEER_SELF,
    CHEER_ALREADY_SENT_TODAY,
    SQUAD_CHEER_LIMIT_REACHED,

    /** SQ-6: not a Monday, or not a week the server takes now. */
    WEEK_NOT_ACCEPTED,
}

/** SQ-4: forming below 3 members, active from 3 on. */
@Serializable
enum class SquadPhase(override val code: String) : Coded {
    @SerialName("forming")
    FORMING("forming"),

    @SerialName("active")
    ACTIVE("active"),
}

@Serializable
enum class SquadRole(override val code: String) : Coded {
    @SerialName("owner")
    OWNER("owner"),

    @SerialName("member")
    MEMBER("member"),
}

/** D11. "Just checking in" has no mood. */
@Serializable
enum class SquadWeekMood(override val code: String) : Coded {
    @SerialName("good")
    GOOD("good"),

    @SerialName("mixed")
    MIXED("mixed"),

    @SerialName("rough")
    ROUGH("rough"),
}

/** SQ-6: the four answers of the weekly check-in. */
enum class SquadCheckInAnswer(val mood: SquadWeekMood?) {
    GOOD(SquadWeekMood.GOOD),
    MIXED(SquadWeekMood.MIXED),
    ROUGH(SquadWeekMood.ROUGH),
    JUST_CHECKING_IN(null),
}

/** Every number of the squad rules. */
object SquadLimits {
    const val MIN_ACTIVE_MEMBERS = 3
    const val MAX_MEMBERS = 8
    const val MAX_OPEN_INVITES = 3
    val inviteLifetime: Duration = Duration.ofHours(24)
    const val CHEERS_PER_PAIR_PER_DAY = 1
    const val CHEERS_PER_SQUAD_PER_DAY = 20

    /** SQ-5: an overall streak older than this shows "—". */
    const val STATS_STALE_AFTER_DAYS = 7

    /** D9: after a removal. */
    const val REJOIN_BAR_DAYS = 30

    /** D10: older check-ins are deleted. */
    const val CHECK_IN_RETENTION_DAYS = 14
    const val MAX_STREAK_WEEKS = 5300
    val overallStreakRange = 0..36_600

    /** SQ-6: Sunday 18:00. */
    const val REMINDER_HOUR = 18

    /** How many Sundays ahead are planned at a time. */
    const val REMINDERS_AHEAD = 4
}

/** A member as the rules need it. */
data class SquadMember(
    val userId: UUID,
    val role: SquadRole,
    val joinedAt: Instant,
    /** The Monday of the week they joined in (SQ-5, SQ-7). */
    val joinedWeek: LocalDay,
)

/** An invite code as the phone knows it, never the code itself. */
data class SquadInviteStatus(val expiresAt: Instant, val usedAt: Instant? = null) {
    /** SQ-2: works once, for 24 h. */
    fun isOpen(now: Instant): Boolean = usedAt == null && now < expiresAt
}

data class SquadCheerRecord(val from: UUID, val to: UUID, val day: LocalDay)

/** One member's stored weekly check-in. */
data class SquadWeekCheckIn(
    val weekStart: LocalDay,
    /** Null unless the member shared the answer (D5) and it had a mood. */
    val mood: SquadWeekMood?,
    /** SQ-8: the signal for this week already went out. */
    val roughPushed: Boolean = false,
)
