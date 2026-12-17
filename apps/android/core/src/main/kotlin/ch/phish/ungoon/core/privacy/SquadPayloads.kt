package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.RuleOutcome
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.UuidSerializer
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadLimits
import ch.phish.ungoon.core.squads.SquadRefusal
import ch.phish.ungoon.core.squads.SquadRules
import ch.phish.ungoon.core.squads.SquadWeek
import ch.phish.ungoon.core.squads.SquadWeekMood
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

/** The actions of the `squad` function. */
@Serializable
enum class SquadAction(override val code: String) : Coded {
    @SerialName("create")
    CREATE("create"),

    @SerialName("invite")
    INVITE("invite"),

    @SerialName("join")
    JOIN("join"),

    @SerialName("leave")
    LEAVE("leave"),

    @SerialName("remove")
    REMOVE("remove"),

    @SerialName("checkin")
    CHECKIN("checkin"),

    @SerialName("set_sharing")
    SET_SHARING("set_sharing"),

    @SerialName("cheer")
    CHEER("cheer"),

    @SerialName("block")
    BLOCK("block"),

    @SerialName("unblock")
    UNBLOCK("unblock"),
}

/** SQ-6: one weekly check-in: the Monday of the week and, only if the user shares it, the mood (D5). */
@Serializable
@ConsistentCopyVisibility
data class SquadCheckInPayload private constructor(
    val action: SquadAction,
    @SerialName("week_start") @Serializable(with = WireDaySerializer::class) val weekStart: LocalDay,
    val mood: SquadWeekMood? = null,
) {
    init {
        require(action == SquadAction.CHECKIN) { "not a check-in" }
        require(SquadWeek.isWeekStart(weekStart)) { "week_start must be a Monday" }
    }

    companion object {
        /** For the user's current local week. The mood is already dropped here unless it is shared. */
        fun make(
            answer: SquadCheckInAnswer,
            sharesAnswer: Boolean,
            now: Instant,
            zone: ZoneId,
        ): Outcome<SquadCheckInPayload, SquadRefusal> =
            make(SquadWeek.start(now, zone), SquadRules.storedMood(answer, sharesAnswer), now)

        /** Refuses a week the server would not take now. */
        fun make(week: LocalDay, mood: SquadWeekMood?, now: Instant): Outcome<SquadCheckInPayload, SquadRefusal> =
            if (SquadWeek.isAcceptedByServer(week, now)) {
                Outcome.Success(SquadCheckInPayload(SquadAction.CHECKIN, week, mood))
            } else {
                Outcome.Refused(SquadRefusal.WEEK_NOT_ACCEPTED)
            }
    }
}

/** SQ-9: one cheer. Only the other member's account id. */
@Serializable
@ConsistentCopyVisibility
data class SquadCheerPayload private constructor(
    val action: SquadAction,
    @SerialName("user_id") @Serializable(with = UuidSerializer::class) val recipient: UUID,
) {
    init {
        require(action == SquadAction.CHEER) { "not a cheer" }
    }

    companion object {
        fun make(recipient: UUID, sender: UUID): Outcome<SquadCheerPayload, SquadRefusal> =
            if (recipient == sender) {
                Outcome.Refused(SquadRefusal.CANNOT_CHEER_SELF)
            } else {
                Outcome.Success(SquadCheerPayload(SquadAction.CHEER, recipient))
            }
    }
}

/** SQ-16, D7: `publish_squad_stats`: the overall streak, made from all modules so that none can be read from it. */
@Serializable
@ConsistentCopyVisibility
data class SquadStatsPayload private constructor(
    @SerialName("p_current") val current: Int,
    @SerialName("p_best") val best: Int,
    @SerialName("p_as_of") @Serializable(with = WireDaySerializer::class) val asOf: LocalDay,
) {
    init {
        require(isValid(StreakSummary(current, best), asOf)) { "invalid squad stats" }
    }

    companion object {
        fun make(summaries: List<StreakSummary>, day: LocalDay): RuleOutcome<SquadStatsPayload> =
            make(SquadRules.overallStreak(summaries), day)

        fun make(overall: StreakSummary, day: LocalDay): RuleOutcome<SquadStatsPayload> =
            if (isValid(overall, day)) {
                Outcome.Success(SquadStatsPayload(overall.current, overall.best, day))
            } else {
                Outcome.Refused(RuleError.InvalidStreakCount)
            }

        private fun isValid(overall: StreakSummary, day: LocalDay): Boolean =
            overall.current in SquadLimits.overallStreakRange && overall.best in SquadLimits.overallStreakRange &&
                overall.best >= overall.current && day.isValidDate
    }
}
