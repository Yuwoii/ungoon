package ch.phish.ungoon.features.squad

import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.squad.SquadMemberSummary
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.data.state.SquadLocalState
import ch.phish.ungoon.state.SquadState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

/** K1's states and rows (SQ-4, SQ-5, SQ-7, D5). */
class SquadHomeModelTest {
    private val zurich = ZoneId.of("Europe/Zurich")

    /** Wednesday 16 December 2026; its week starts Monday the 14th. */
    private val wednesday = Instant.parse("2026-12-16T12:00:00Z")
    private val week = LocalDay(2026, 12, 14)

    private fun member(name: String, isMe: Boolean = false, checkedIn: Boolean? = true, mood: SquadWeekMood? = null) =
        SquadMemberSummary(UUID.randomUUID(), name, SquadRole.MEMBER, isMe, checkedIn, mood, 12, false)

    private fun overview(members: List<SquadMemberSummary>, streak: Int? = 3, complete: LocalDay? = null) =
        SquadOverview(SquadPhase.ACTIVE, SquadRole.MEMBER, members.size, streak, streak, complete, null, members)

    @Test fun statesFollowTheAppState() {
        assertEquals(HomePhase.Loading, homePhase(SquadState(), isLoading = true))
        assertEquals(HomePhase.Loading, homePhase(SquadState(error = SquadError.Server), isLoading = true))
        assertEquals(HomePhase.Failed(SquadError.Server), homePhase(SquadState(error = SquadError.Server), false))
        assertEquals(HomePhase.None, homePhase(SquadState(isIn = false), isLoading = true))
        // Signed out is "start or join", never an error whose "Try again" cannot work.
        assertEquals(HomePhase.None, homePhase(SquadState(error = SquadError.NotSignedIn), false))
        assertEquals(HomePhase.Removed, homePhase(SquadState(isIn = false, wasRemoved = true), false))
        val squad = overview(listOf(member("Jo")))
        val offline = homePhase(SquadState(isIn = true, overview = squad, error = SquadError.Offline), false)
        assertEquals(HomePhase.InSquad(squad, isStale = true), offline)
    }

    @Test fun othersMoodsStayHiddenUntilIAnswered() {
        val jo = member("Jo")
        val rows = memberRows(overview(listOf(member("Me", isMe = true, checkedIn = false), jo)), answered = false)
        assertTrue(rows[1].isMoodHidden)
        val after = memberRows(overview(listOf(member("Me", isMe = true), jo.copy(mood = SquadWeekMood.GOOD))), true)
        assertFalse(after[1].isMoodHidden)
    }

    @Test fun myRowFollowsMyAnswerNotTheServersOtherWeek() {
        val me = member("Me", isMe = true, checkedIn = true, mood = SquadWeekMood.ROUGH)
        val row = memberRows(overview(listOf(me)), answered = false).single()
        assertEquals(false, row.member.checkedIn)
        assertNull(row.member.mood)
    }

    @Test fun formingShowsNoStats() {
        val row = MemberRow(member("Jo", checkedIn = null), viewerAnswered = false)
        assertFalse(row.showsStats)
    }

    @Test fun theServersFlagCountsOnlyInTheSameWeek() {
        val answered = overview(listOf(member("Me", isMe = true, checkedIn = true)))
        assertTrue(hasAnsweredThisWeek(answered, null, wednesday, zurich))
        // Sunday evening in New York: the server is already in the next week, the phone knows.
        val newYork = ZoneId.of("America/New_York")
        val sundayEvening = Instant.parse("2026-12-21T01:00:00Z")
        val local = SquadLocalState(answer = SquadLocalState.WeeklyAnswer(week, SquadCheckInAnswer.GOOD))
        val notYet = overview(listOf(member("Me", isMe = true, checkedIn = false)))
        assertTrue(hasAnsweredThisWeek(notYet, local, sundayEvening, newYork))
        assertFalse(hasAnsweredThisWeek(notYet, null, sundayEvening, newYork))
    }

    @Test fun aCompleteWeekIsCelebratedOnce() {
        val squad = overview(listOf(member("Jo")), streak = 4, complete = week)
        assertEquals(week, weekCompleteToShow(squad, celebrated = null))
        assertNull(weekCompleteToShow(squad, celebrated = week))
        assertNull(weekCompleteToShow(overview(listOf(member("Jo")), streak = 0, complete = week), null))
    }

    @Test fun leavingSaysWhatHappens() {
        val me = member("Me", isMe = true).copy(role = SquadRole.OWNER)
        val jo = member("Jo")
        val owner = overview(listOf(me, jo)).copy(myRole = SquadRole.OWNER, nextOwnerId = jo.id)
        assertEquals(LeaveOutcome.Handover("Jo"), leaveOutcome(owner))
        assertEquals(LeaveOutcome.Handover(null), leaveOutcome(owner.copy(nextOwnerId = null)))
        assertEquals(LeaveOutcome.Ends, leaveOutcome(overview(listOf(me)).copy(myRole = SquadRole.OWNER)))
        assertEquals(LeaveOutcome.Member, leaveOutcome(overview(listOf(jo))))
    }

    @Test fun theReportCarriesOpaqueIdsOnly() {
        val member = UUID.fromString("00000000-0000-0000-0000-000000000001")
        assertEquals("member: $member", SquadReport.body(member, null))
    }
}
