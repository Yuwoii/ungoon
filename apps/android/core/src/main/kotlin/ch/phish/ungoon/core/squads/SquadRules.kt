package ch.phish.ungoon.core.squads

import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.StreakSummary
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

typealias SquadOutcome = Outcome<Unit, SquadRefusal>

/**
 * The squad rules (SQ-1 … SQ-16) as the phone mirrors them, so that it never offers what the server would refuse. The
 * server checks all of them again.
 */
object SquadRules {
    // Phase and invites (SQ-1 … SQ-4)

    fun phase(memberCount: Int): SquadPhase =
        if (memberCount >= SquadLimits.MIN_ACTIVE_MEMBERS) SquadPhase.ACTIVE else SquadPhase.FORMING

    /** "Invite N more". */
    fun membersNeededToActivate(memberCount: Int): Int = maxOf(0, SquadLimits.MIN_ACTIVE_MEMBERS - memberCount)

    /** SQ-2, D2. "Full" comes first, because that is the screen the user needs then. */
    fun canCreateInvite(memberCount: Int, invites: List<SquadInviteStatus>, now: Instant): SquadOutcome {
        val open = invites.count { it.isOpen(now) }
        return check(
            SquadRefusal.SQUAD_FULL to (memberCount + open >= SquadLimits.MAX_MEMBERS),
            SquadRefusal.TOO_MANY_OPEN_INVITES to (open >= SquadLimits.MAX_OPEN_INVITES),
        )
    }

    fun inviteExpiry(createdAt: Instant): Instant = createdAt + SquadLimits.inviteLifetime

    /** SQ-3: checked before any server call. */
    fun canStartJoin(isInSquad: Boolean): SquadOutcome = check(SquadRefusal.ALREADY_IN_SQUAD to isInSquad)

    /** SQ-1. */
    fun canCreateSquad(isInSquad: Boolean): SquadOutcome = canStartJoin(isInSquad)

    /** D9: 30 days after a removal, counted in days. */
    fun isRejoinBarred(removedOn: LocalDay, today: LocalDay): Boolean =
        removedOn.daysUntil(today) < SquadLimits.REJOIN_BAR_DAYS

    // Leave and remove (SQ-10, SQ-11)

    /**
     * SQ-10: who owns the squad after [leaving] left: if the owner leaves, whoever joined first. Null = nobody left.
     */
    fun ownerAfterLeave(members: List<SquadMember>, leaving: UUID): UUID? {
        val rest = members.filter { it.userId != leaving }
        val owner = rest.firstOrNull { it.role == SquadRole.OWNER }
            // A tie goes by the id's text, like on the server; UUID.compareTo would order it differently.
            ?: rest.minWithOrNull(compareBy({ it.joinedAt }, { it.userId.toString() }))
        return owner?.userId
    }

    /** SQ-11: only the owner, only a member, never themself. */
    fun canRemove(target: UUID, actor: UUID, members: List<SquadMember>): SquadOutcome {
        val me = members.firstOrNull { it.userId == actor }
        return check(
            SquadRefusal.NOT_A_MEMBER to (me == null),
            SquadRefusal.NOT_OWNER to (me?.role != SquadRole.OWNER),
            SquadRefusal.CANNOT_REMOVE_SELF to (target == actor),
            SquadRefusal.NOT_A_MEMBER to members.none { it.userId == target },
        )
    }

    /** SQ-9. [sentToday] = the squad's cheers; only those of [today] count. */
    fun canCheer(
        sender: UUID,
        recipient: UUID,
        members: Set<UUID>,
        sentToday: List<SquadCheerRecord>,
        today: LocalDay,
    ): SquadOutcome {
        val todays = sentToday.filter { it.day == today }
        val toThisMember = todays.count { it.from == sender && it.to == recipient }
        return check(
            SquadRefusal.CANNOT_CHEER_SELF to (sender == recipient),
            SquadRefusal.NOT_A_MEMBER to (sender !in members || recipient !in members),
            SquadRefusal.CHEER_ALREADY_SENT_TODAY to (toThisMember >= SquadLimits.CHEERS_PER_PAIR_PER_DAY),
            SquadRefusal.SQUAD_CHEER_LIMIT_REACHED to (todays.size >= SquadLimits.CHEERS_PER_SQUAD_PER_DAY),
        )
    }

    // Weekly check-in (SQ-6, SQ-8, D5)

    /** D5: the mood is kept only when the member shares it. */
    fun storedMood(answer: SquadCheckInAnswer, sharesAnswer: Boolean): SquadWeekMood? =
        answer.mood.takeIf { sharesAnswer }

    /** SQ-6: as long as its week is the current one. */
    fun canChangeAnswer(answeredWeek: LocalDay, now: Instant, zone: ZoneId): Boolean =
        answeredWeek == SquadWeek.start(now, zone)

    /**
     * SQ-6: the next [count] Sundays with an 18:00 reminder still to come, without the weeks already answered. Days,
     * not moments: the app plans them as wall-clock times, so a time-zone or clock change still gives Sunday 18:00.
     */
    fun reminderDays(
        answeredWeeks: Set<LocalDay>,
        now: Instant,
        zone: ZoneId,
        count: Int = SquadLimits.REMINDERS_AHEAD,
    ): List<LocalDay> {
        val today = SquadWeek.localDay(now, zone)
        val hasPassed = today.isoWeekday == 7 && now.atZone(zone).hour >= SquadLimits.REMINDER_HOUR
        val firstWeek = today.isoWeekStart.adding(days = if (hasPassed) 7 else 0)
        return generateSequence(firstWeek) { it.adding(days = 7) }
            .filter { it !in answeredWeeks }
            .map { it.adding(days = 6) }
            .take(maxOf(0, count))
            .toList()
    }

    /**
     * SQ-8: the "rough week" signal goes out when the member shares the answer, it is Rough, and it did not go out this
     * week. It is never worked out from resets, unlocks or silence: there is no such input.
     */
    fun roughSignalDue(checkIn: SquadWeekCheckIn, sharesAnswer: Boolean): Boolean =
        sharesAnswer && checkIn.mood == SquadWeekMood.ROUGH && !checkIn.roughPushed

    /** SQ-8: no longer sharing clears the mood of this and the last week; the sent mark stays. */
    fun applyOptOut(checkIns: List<SquadWeekCheckIn>, currentWeek: LocalDay): List<SquadWeekCheckIn> {
        val affected = setOf(currentWeek, SquadWeek.previous(currentWeek))
        return checkIns.map { if (it.weekStart in affected) it.copy(mood = null) else it }
    }

    /** SQ-8: after starting to share, this week's answer may be sent once more. */
    fun shouldResendAfterOptIn(
        localAnswerWeek: LocalDay?,
        alreadyResentWeek: LocalDay?,
        now: Instant,
        zone: ZoneId,
    ): Boolean {
        val week = SquadWeek.start(now, zone)
        return localAnswerWeek == week && alreadyResentWeek != week
    }

    /** D10. */
    fun oldestRetainedWeek(currentWeek: LocalDay): LocalDay =
        currentWeek.adding(days = -SquadLimits.CHECK_IN_RETENTION_DAYS)

    // What members see (SQ-5, D5)

    /** D5: my own answer always; another member's only once I answered this week. */
    fun visibleMood(mood: SquadWeekMood?, isMe: Boolean, viewerAnsweredThisWeek: Boolean): SquadWeekMood? =
        mood.takeIf { isMe || viewerAnsweredThisWeek }

    /** SQ-5: "could use some encouragement", behind the same gate, so it cannot give a hidden answer away. */
    fun showsNeedsEncouragement(
        sharedMood: SquadWeekMood?,
        sharesAnswer: Boolean,
        isMe: Boolean,
        viewerAnsweredThisWeek: Boolean,
    ): Boolean = !isMe && viewerAnsweredThisWeek && sharesAnswer && sharedMood == SquadWeekMood.ROUGH

    /** SQ-5: nothing from before the viewer's first week. */
    fun isVisible(week: LocalDay, viewerJoinedWeek: LocalDay): Boolean = week >= viewerJoinedWeek

    // Overall streak (SQ-5, SQ-16, D7)

    /** SQ-16: the longest current and best streak over **all** modules. The result says nothing about which. */
    fun overallStreak(summaries: List<StreakSummary>): StreakSummary {
        val current = summaries.maxOfOrNull { it.current } ?: 0
        return StreakSummary(current, best = maxOf(current, summaries.maxOfOrNull { it.best } ?: 0))
    }

    /** SQ-5: a member's number, or null for "—": forming, not shared, nothing there, or older than 7 days. */
    fun displayedOverall(
        current: Int?,
        asOf: LocalDay?,
        sharesStreak: Boolean,
        phase: SquadPhase,
        today: LocalDay,
    ): Int? {
        if (phase != SquadPhase.ACTIVE || !sharesStreak || asOf == null) return null
        return current.takeIf { asOf.daysUntil(today) <= SquadLimits.STATS_STALE_AFTER_DAYS }
    }

    /** The first refusal whose condition holds. */
    private fun check(vararg refusals: Pair<SquadRefusal, Boolean>): SquadOutcome {
        val refusal = refusals.firstOrNull { (_, applies) -> applies }?.first
        return if (refusal == null) Outcome.ok else Outcome.Refused(refusal)
    }
}
