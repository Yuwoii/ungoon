package ch.phish.ungoon.data.squad

import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.core.squads.SquadRules
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.data.partner.InviteCode
import java.time.Instant
import java.util.UUID

/** K1: my squad, this week only (SQ-4, SQ-5). */
data class SquadOverview(
    val phase: SquadPhase,
    val myRole: SquadRole,
    val memberCount: Int,
    /** Null while forming; 0 after a missed week (D6). */
    val streakWeeks: Int?,
    val bestStreakWeeks: Int?,
    /** SQ-7: the Monday of the last week everybody answered: this or last week, or null. */
    val lastCompleteWeek: LocalDay?,
    /** SQ-10: who becomes owner when I leave; only for the owner. */
    val nextOwnerId: UUID?,
    /** By name, as the server sorts them. */
    val members: List<SquadMemberSummary>,
) {
    val me: SquadMemberSummary? get() = members.firstOrNull { it.isMe }
    val ownerName: String? get() = members.firstOrNull { it.role == SquadRole.OWNER }?.displayName
    val nextOwnerName: String? get() = members.firstOrNull { it.id == nextOwnerId }?.displayName

    /** K1-Forming: "Invite N more". */
    val membersNeeded: Int get() = SquadRules.membersNeededToActivate(memberCount)
}

/** Everything a member may see of another one (SQ-5). */
data class SquadMemberSummary(
    val id: UUID,
    val displayName: String,
    val role: SquadRole,
    val isMe: Boolean,
    /** Null while forming. */
    val checkedIn: Boolean?,
    /** Only if they share it, and only after I answered (D5). */
    val mood: SquadWeekMood?,
    /** Null = "—": not shared, too old, or forming. */
    val overallStreak: Int?,
    val needsEncouragement: Boolean,
)

/** K3: shown once. [toString] leaves the code out. */
data class SquadInvite(val code: String, val expiresAt: Instant) {
    val displayCode: String get() = InviteCode.display(code)

    override fun toString(): String = "SquadInvite(expiresAt=$expiresAt)"
}

/** P4: where a code leads. The name only, never how big the squad is (D3). */
sealed interface InviteLookup {
    val inviterName: String

    data class Partner(override val inviterName: String) : InviteLookup
    data class Squad(override val inviterName: String) : InviteLookup

    /** P4-InSquad. */
    data class SquadWhileInSquad(override val inviterName: String) : InviteLookup
}

/** K6. */
data class SquadSharing(
    /** SQ-13, on by default. */
    val shareStreak: Boolean,
    /** SQ-8, D5, off by default. */
    val shareAnswer: Boolean,
)

sealed interface SquadError {
    data object Offline : SquadError
    data object NotSignedIn : SquadError

    /** In no squad (K1-None), or the member is no longer in it. */
    data object NotInSquad : SquadError
    data object AlreadyInSquad : SquadError

    /** K3-Full. */
    data object SquadFull : SquadError

    /** D2: 3 open codes. */
    data object InviteLimit : SquadError

    /** D13: the same for unknown, expired, used, full, removed and blocked. */
    data object InvalidCode : SquadError
    data class RateLimited(val retryAt: Instant) : SquadError

    /** SQ-6: the phone's date is far off. */
    data object InvalidWeek : SquadError

    /** K5-CheerLimit. */
    data object CheerLimit : SquadError
    data object Server : SquadError
}
