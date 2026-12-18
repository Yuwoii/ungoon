package ch.phish.ungoon.features.squad

import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.core.squads.SquadWeek
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.squad.SquadMemberSummary
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.data.state.SquadLocalState
import ch.phish.ungoon.state.SquadState
import java.time.Instant
import java.time.ZoneId

/** K1's states (wireframes 7a). Only names, roles, check-in states, shared moods and numbers: never a module (SQ-5). */
sealed interface HomePhase {
    data object Loading : HomePhase

    /** K1-None: in no squad, or signed out (Start / Join then ask for the sign-in). */
    data object None : HomePhase

    /** K1-Removed, until "Got it". Neutral: no reason, no name (SQ-11). */
    data object Removed : HomePhase

    /** K1-Forming / K1-Active; [isStale] = K1-Offline: the last loaded squad with the offline line on top. */
    data class InSquad(val overview: SquadOverview, val isStale: Boolean) : HomePhase {
        val isActive: Boolean get() = overview.phase == SquadPhase.ACTIVE
    }

    /** K1-Offline / K1-Error with nothing loaded before. */
    data class Failed(val error: SquadError) : HomePhase
}

/** [isLoading] = a read is under way: then "nothing yet" is loading, not an error. */
fun homePhase(state: SquadState, isLoading: Boolean): HomePhase {
    val overview = state.overview
    return when {
        state.wasRemoved -> HomePhase.Removed
        overview != null -> HomePhase.InSquad(overview, isStale = state.error == SquadError.Offline)
        // Signed out is K1-None, never an error whose "Try again" cannot succeed.
        state.isIn == false || state.error == SquadError.NotSignedIn -> HomePhase.None
        isLoading -> HomePhase.Loading
        state.error != null -> HomePhase.Failed(state.error)
        else -> HomePhase.Loading
    }
}

/**
 * Did I do this week's Weekly check-in? "This week" is the phone's. The server's flag is about its own week (Zurich),
 * so it counts only while both are the same week; otherwise this phone knows (an answer here or one the server
 * reported earlier).
 */
fun hasAnsweredThisWeek(overview: SquadOverview?, local: SquadLocalState?, now: Instant, zone: ZoneId): Boolean {
    val week = SquadWeek.start(now, zone)
    val checked = overview?.me?.checkedIn
    if (checked != null && SquadWeek.serverWeekStart(now) == week) return checked
    return week in local?.answeredWeeks.orEmpty()
}

/** K1-WeekComplete (SQ-7): the server counted a week as complete and its card was not closed yet. */
fun weekCompleteToShow(overview: SquadOverview, celebrated: LocalDay?): LocalDay? {
    if (overview.phase != SquadPhase.ACTIVE || (overview.streakWeeks ?: 0) <= 0) return null
    return overview.lastCompleteWeek?.takeIf { it != celebrated }
}

/** One K1 row (SQ-5): what is shown of [member] when the viewer did ([viewerAnswered]) or did not answer. */
data class MemberRow(val member: SquadMemberSummary, val viewerAnswered: Boolean) {
    val isOwner: Boolean get() = member.role == SquadRole.OWNER

    /** The answer hides until I answered this week (D5): "Hidden" for a member who checked in. */
    val isMoodHidden: Boolean
        get() = !member.isMe && !viewerAnswered && member.checkedIn == true && member.mood == null

    /** Null while Forming: no stats then (SQ-4). */
    val showsStats: Boolean get() = member.checkedIn != null
}

/**
 * The rows in the server's order. My own row agrees with the check-in card ([answered]); the reveal gate (D5) is the
 * server's, so the others keep its flag.
 */
fun memberRows(overview: SquadOverview, answered: Boolean): List<MemberRow> {
    val viewerAnswered = overview.me?.checkedIn ?: answered
    return overview.members.map { member ->
        val checked = member.checkedIn
        val shown = if (member.isMe && checked != null && checked != answered) {
            // A mood of the server's other week.
            member.copy(checkedIn = answered, mood = null)
        } else {
            member
        }
        MemberRow(shown, viewerAnswered)
    }
}

/** K6-ConfirmLeave / -LeaveOwner and K5 after a block: what leaving does. */
sealed interface LeaveOutcome {
    data object Member : LeaveOutcome
    data object Ends : LeaveOutcome

    /** Null name: the server did not say who; described instead. */
    data class Handover(val nextOwner: String?) : LeaveOutcome
}

fun leaveOutcome(overview: SquadOverview?): LeaveOutcome = when {
    overview == null || overview.myRole != SquadRole.OWNER -> LeaveOutcome.Member
    overview.memberCount <= 1 -> LeaveOutcome.Ends
    else -> LeaveOutcome.Handover(overview.nextOwnerName)
}
