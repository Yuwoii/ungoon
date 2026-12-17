package ch.phish.ungoon.core.squads

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.rules.LocalDay
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** SQ-7, D6: the weekly squad streak. Twin of Swift `SquadStreakTests`. */
class SquadStreakTest {
    private val empty = SquadStreak.of()

    private fun week(number: Int) = SQ.thisWeek.adding(days = 7 * number)

    private fun SquadStreak.complete(week: LocalDay) = checkNotNull(recordComplete(week))

    private fun streak(weeks: IntRange) = weeks.fold(empty) { streak, number -> streak.complete(week(number)) }

    private fun isComplete(members: List<SquadMember>, vararg checkedIn: Int, week: LocalDay = SQ.thisWeek) =
        SquadStreakRules.isComplete(week, members, SQ.ids(*checkedIn))

    @Test
    fun SQ7_incrementsOncePerWeek() {
        val first = empty.complete(week(0))
        assertEquals(1, first.streakWeeks)
        assertNull(first.recordComplete(week(0))) // the same week never counts twice
        val second = first.complete(week(1))
        assertEquals(2, second.streakWeeks)
        assertEquals(SquadStreak.of(3, 3, week(2)), second.complete(week(2)))
    }

    @Test
    fun SQ7_olderWeeksAndNonMondaysAreIgnored() {
        val streak = empty.complete(week(2))
        assertNull(streak.recordComplete(week(1)))
        assertNull(streak.recordComplete(week(3).next()))
        assertEquals(1, streak.streakWeeks)
    }

    @Test
    fun D6_missedWeekRestartsAtOneAndKeepsBest() {
        val streak = streak(0..3).complete(week(5)) // week 4 missed
        assertEquals(1, streak.streakWeeks)
        assertEquals(4, streak.bestStreakWeeks)
    }

    @Test
    fun D6_readerShowsZeroAfterAMissedWeek() {
        val streak = streak(0..1)
        // Week 2 still running, last week complete: shown.
        assertEquals(2, streak.displayed(week(2), SquadPhase.ACTIVE))
        assertEquals(2, streak.displayed(week(1), SquadPhase.ACTIVE))
        // Week 2 ended incomplete: in week 3 the reader shows 0 although 2 is still stored.
        assertEquals(0, streak.displayed(week(3), SquadPhase.ACTIVE))
        assertEquals(2, streak.streakWeeks)
        assertEquals(0, empty.displayed(week(0), SquadPhase.ACTIVE))
        assertNull(streak.displayed(week(2), SquadPhase.FORMING))
    }

    /** Weeks 2 to 4 with too few members, active again in week 5. */
    @Test
    fun D6_formingFreezesTheStreak() {
        val streak = streak(0..1).resumeAfterForming(week(5))
        assertEquals(week(4), streak.lastCompleteWeek)
        assertEquals(2, streak.displayed(week(5), SquadPhase.ACTIVE))
        assertEquals(3, streak.complete(week(5)).streakWeeks)
    }

    @Test
    fun D6_resumeInTheSameWeekNeverCountsTwice() {
        val streak = empty.complete(week(0)).resumeAfterForming(week(0))
        assertEquals(week(0), streak.lastCompleteWeek)
        assertNull(streak.recordComplete(week(0)))
        // Without a streak there is nothing to freeze.
        assertNull(empty.resumeAfterForming(week(3)).lastCompleteWeek)
    }

    @Test
    fun boundsAreClamped() {
        assertEquals(5_300, SquadStreak.of(5_300, 5_300, week(0)).complete(week(1)).streakWeeks)
        assertEquals(10, SquadStreak.of(streakWeeks = 10, bestStreakWeeks = 3).bestStreakWeeks)
        assertEquals(0, SquadStreak.of(streakWeeks = -4).streakWeeks)
    }

    @Test
    fun streakAcrossNewYearAndDST() {
        val newYear = empty.complete(day(2026, 12, 21)).complete(day(2026, 12, 28)).complete(day(2027, 1, 4))
        assertEquals(3, newYear.streakWeeks)
        assertEquals(2, empty.complete(day(2026, 10, 19)).complete(day(2026, 10, 26)).streakWeeks)
    }

    // Who must answer

    @Test
    fun SQ7_everyoneInSinceMondayMustAnswer() {
        assertFalse(isComplete(SQ.squad(4), 1, 2, 3))
        assertTrue(isComplete(SQ.squad(4), 1, 2, 3, 4))
    }

    @Test
    fun SQ7_memberWhoJoinedThisWeekIsExempt() {
        val members = SQ.squad(3) + SQ.member(4, joinedWeek = SQ.thisWeek)
        assertEquals(SQ.ids(1, 2, 3), SquadStreakRules.requiredMembers(SQ.thisWeek, members))
        assertTrue(isComplete(members, 1, 2, 3))
        // Next week they count.
        assertFalse(isComplete(members, 1, 2, 3, week = week(1)))
    }

    @Test
    fun SQ7_joinOnMondayMorningIsStillDuringTheWeek() {
        val midnight = TS.cal.start(SQ.thisWeek)
        val joined = SquadMember(SQ.id(4), SquadRole.MEMBER, midnight, SquadWeek.start(midnight, SQ.zurich))
        assertEquals(SQ.ids(1, 2, 3), SquadStreakRules.requiredMembers(SQ.thisWeek, SQ.squad(3) + joined))
    }

    /** The third member joins this week: active, and the two founders must answer. */
    @Test
    fun SQ4_twoToThreeMembers() {
        assertFalse(isComplete(SQ.squad(2), 1, 2))
        assertTrue(isComplete(SQ.squad(2) + SQ.member(3, joinedWeek = SQ.thisWeek), 1, 2))
    }

    @Test
    fun SQ4_foundingWeekNeedsEveryone() {
        val members = SQ.squad(3, joinedWeek = SQ.thisWeek)
        assertEquals(SQ.ids(1, 2, 3), SquadStreakRules.requiredMembers(SQ.thisWeek, members))
        assertFalse(isComplete(members))
        assertFalse(isComplete(members, 1, 2))
        assertTrue(isComplete(members, 1, 2, 3))
    }

    @Test
    fun D6_leaveCanCompleteTheWeek() {
        val checkedIn = SQ.ids(1, 2, 3)
        assertNull(SquadStreakRules.evaluate(empty, SQ.thisWeek, SQ.squad(4), checkedIn))
        // The only member without an answer leaves or is removed.
        val rest = SQ.squad(4).filter { it.userId != SQ.id(4) }
        assertEquals(1, SquadStreakRules.evaluate(empty, SQ.thisWeek, rest, checkedIn)?.streakWeeks)
    }

    @Test
    fun leaveToFormingNeverCompletes() {
        assertFalse(isComplete(SQ.squad(3).filter { it.userId != SQ.id(3) }, 1, 2, 3))
    }

    @Test
    fun checkInsOfFormerMembersDoNotCount() {
        assertFalse(isComplete(SQ.squad(3), 1, 2, 9))
    }

    /** The rule takes weeks and account ids only: there is no input through which a relapse could reach it. */
    @Test
    fun relapseCannotBreakTheSquadStreak() {
        val streaks = (0..2).runningFold(empty) { streak, number ->
            checkNotNull(SquadStreakRules.evaluate(streak, week(number), SQ.squad(3), SQ.ids(1, 2, 3)))
        }
        assertEquals(listOf(0, 1, 2, 3), streaks.map { it.streakWeeks })
    }
}
