package ch.phish.ungoon.core.squads

import ch.phish.ungoon.core.rules.LocalDay
import java.util.UUID

/**
 * SQ-7, D6: the weeks in a row in which every required member checked in; the same arithmetic as on the server. Its
 * only input is weeks and members, never a reset, an unlock or a module, so **a relapse can never break it**.
 */
@ConsistentCopyVisibility
data class SquadStreak private constructor(
    val streakWeeks: Int,
    val bestStreakWeeks: Int,
    /** The Monday of the last complete week. */
    val lastCompleteWeek: LocalDay?,
) {
    /**
     * Counts [week] as complete. Null when nothing changed: the same week again, an older one, or not a Monday. A gap
     * starts again at 1.
     */
    fun recordComplete(week: LocalDay): SquadStreak? {
        val isOld = lastCompleteWeek != null && week <= lastCompleteWeek
        if (!SquadWeek.isWeekStart(week) || isOld) return null
        val continues = lastCompleteWeek == SquadWeek.previous(week)
        return of(if (continues) streakWeeks + 1 else 1, bestStreakWeeks, week)
    }

    /**
     * D6: active again after too few members. The weeks in between do not count against the streak: the last complete
     * week moves to the one before [currentWeek], never back.
     */
    fun resumeAfterForming(currentWeek: LocalDay): SquadStreak {
        val previous = SquadWeek.previous(currentWeek)
        val isUpToDate = lastCompleteWeek != null && lastCompleteWeek >= previous
        return if (streakWeeks == 0 || isUpToDate) this else copy(lastCompleteWeek = previous)
    }

    /** D6: 0 once a whole week was missed; the running week never breaks it. Null while forming. */
    fun displayed(currentWeek: LocalDay, phase: SquadPhase): Int? = when {
        phase != SquadPhase.ACTIVE -> null
        lastCompleteWeek == null || lastCompleteWeek < SquadWeek.previous(currentWeek) -> 0
        else -> streakWeeks
    }

    companion object {
        /** Numbers out of range are moved into it; the best is never below the current one. */
        fun of(streakWeeks: Int = 0, bestStreakWeeks: Int = 0, lastCompleteWeek: LocalDay? = null): SquadStreak {
            val current = streakWeeks.coerceIn(0, SquadLimits.MAX_STREAK_WEEKS)
            return SquadStreak(
                current, bestStreakWeeks.coerceIn(current, SquadLimits.MAX_STREAK_WEEKS), lastCompleteWeek,
            )
        }
    }
}

/** SQ-7: who has to answer for a week to be complete. */
object SquadStreakRules {
    /**
     * Everyone who joined before [week]. In the squad's very first week nobody did: then everyone is required, so that
     * week can count but is never complete without an answer.
     */
    fun requiredMembers(week: LocalDay, members: List<SquadMember>): Set<UUID> {
        val earlier = members.filter { it.joinedWeek < week }
        return earlier.ifEmpty { members }.mapTo(mutableSetOf()) { it.userId }
    }

    /** Active and every required member answered. Check again after a leave: that can complete a week (D6). */
    fun isComplete(week: LocalDay, members: List<SquadMember>, checkedIn: Set<UUID>): Boolean =
        SquadWeek.isWeekStart(week) && SquadRules.phase(members.size) == SquadPhase.ACTIVE &&
            checkedIn.containsAll(requiredMembers(week, members))

    /** [streak] with [week] counted; null when it is not complete or already counted. */
    fun evaluate(
        streak: SquadStreak,
        week: LocalDay,
        members: List<SquadMember>,
        checkedIn: Set<UUID>,
    ): SquadStreak? = if (isComplete(week, members, checkedIn)) streak.recordComplete(week) else null
}
