package ch.phish.ungoon.core.squads

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.seconds
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneId

/** SQ-1 … SQ-4, SQ-10, SQ-11. Twin of Swift `SquadRulesTests` / `SquadMembershipTests`. */
class SquadMembershipTest {
    private fun invites(open: Int = 0, used: Int = 0, expired: Int = 0) =
        List(open) { SquadInviteStatus(TS.now + 1.hours) } +
            List(used) { SquadInviteStatus(TS.now + 1.hours, usedAt = TS.now - 60.seconds) } +
            List(expired) { SquadInviteStatus(TS.now - 1.seconds) }

    private fun invite(members: Int, invites: List<SquadInviteStatus> = emptyList()) =
        SquadRules.canCreateInvite(members, invites, TS.now)

    @Test
    fun SQ4_formingBelowThreeActiveFromThree() {
        for (count in 0..8) {
            assertEquals(if (count >= 3) SquadPhase.ACTIVE else SquadPhase.FORMING, SquadRules.phase(count))
            assertEquals(maxOf(0, 3 - count), SquadRules.membersNeededToActivate(count))
        }
    }

    @Test
    fun SQ4_twoToThreeAndBack() {
        val phases = listOf(SquadPhase.FORMING, SquadPhase.ACTIVE, SquadPhase.FORMING)
        assertEquals(phases, listOf(2, 3, 2).map(SquadRules::phase))
    }

    @Test
    fun phaseWireWordsAreTheProposedOnes() {
        assertEquals(listOf("forming", "active"), SquadPhase.entries.map { it.code })
        assertEquals(listOf("owner", "member"), SquadRole.entries.map { it.code })
        assertEquals(listOf("good", "mixed", "rough"), SquadWeekMood.entries.map { it.code })
    }

    @Test
    fun D2_maxThreeOpenCodes() {
        invite(1, invites(open = 2)).value
        assertRefused(SquadRefusal.TOO_MANY_OPEN_INVITES, invite(1, invites(open = 3)))
        // Used and expired codes do not count as open.
        invite(1, invites(open = 2, used = 5, expired = 5)).value
    }

    @Test
    fun D2_membersPlusOpenCodesNeverExceedEight() {
        invite(5, invites(open = 2)).value
        assertRefused(SquadRefusal.SQUAD_FULL, invite(6, invites(open = 2)))
        assertRefused(SquadRefusal.SQUAD_FULL, invite(8))
        invite(7, invites(expired = 3)).value
        // Full wins over "too many codes": K3-Full is the screen to show.
        assertRefused(SquadRefusal.SQUAD_FULL, invite(5, invites(open = 3)))
    }

    @Test
    fun SQ2_codesAreSingleUseAndLive24Hours() {
        val expiry = SquadRules.inviteExpiry(TS.now)
        assertEquals(TS.now + 24.hours, expiry)
        val code = SquadInviteStatus(expiry)
        assertTrue(code.isOpen(expiry - 1.seconds))
        assertFalse(code.isOpen(expiry))
        assertFalse(code.copy(usedAt = TS.now + 10.seconds).isOpen(TS.now + 11.seconds))
    }

    @Test
    fun SQ1_SQ3_oneSquadPerUser() {
        SquadRules.canCreateSquad(isInSquad = false).value
        SquadRules.canStartJoin(isInSquad = false).value
        assertRefused(SquadRefusal.ALREADY_IN_SQUAD, SquadRules.canCreateSquad(isInSquad = true))
        assertRefused(SquadRefusal.ALREADY_IN_SQUAD, SquadRules.canStartJoin(isInSquad = true))
    }

    @Test
    fun D9_thirtyDayRejoinBar() {
        val removed = day(2026, 12, 1)
        for ((days, barred) in mapOf(0 to true, 29 to true, 30 to false)) {
            assertEquals(barred, SquadRules.isRejoinBarred(removed, removed.adding(days)))
        }
    }

    @Test
    fun SQ10_memberLeavingKeepsTheOwner() {
        assertEquals(SQ.id(1), SquadRules.ownerAfterLeave(SQ.squad(4), leaving = SQ.id(3)))
    }

    @Test
    fun SQ10_ownerLeavingPromotesEarliestJoined() {
        val members = SQ.squad(3) + SQ.member(4, joinedWeek = day(2026, 11, 9))
        assertEquals(SQ.id(4), SquadRules.ownerAfterLeave(members, leaving = SQ.id(1)))
    }

    /** Ids from 0x80 on would sort the other way round with `UUID.compareTo`. */
    @Test
    fun SQ10_promotionTieBreaksDeterministically() {
        val owner = SquadMember(SQ.id(1), SquadRole.OWNER, TS.now - 10.seconds, SQ.thisWeek)
        fun joined(number: Int) = SquadMember(SQ.id(number), SquadRole.MEMBER, TS.now, SQ.thisWeek)
        for (late in listOf(9, 0x90)) {
            val members = listOf(owner, joined(late), joined(5))
            assertEquals(SQ.id(5), SquadRules.ownerAfterLeave(members, leaving = SQ.id(1)))
            assertEquals(SQ.id(5), SquadRules.ownerAfterLeave(members.reversed(), leaving = SQ.id(1)))
        }
    }

    @Test
    fun SQ10_lastMemberLeavingDeletesTheSquad() {
        assertNull(SquadRules.ownerAfterLeave(SQ.squad(1), leaving = SQ.id(1)))
        assertNull(SquadRules.ownerAfterLeave(emptyList(), leaving = SQ.id(1)))
    }

    @Test
    fun SQ11_onlyTheOwnerRemovesOthers() {
        fun remove(target: Int, actor: Int) = SquadRules.canRemove(SQ.id(target), SQ.id(actor), SQ.squad(4))
        remove(3, actor = 1).value
        assertRefused(SquadRefusal.NOT_OWNER, remove(3, actor = 2))
        assertRefused(SquadRefusal.CANNOT_REMOVE_SELF, remove(1, actor = 1))
        assertRefused(SquadRefusal.NOT_A_MEMBER, remove(7, actor = 1))
        assertRefused(SquadRefusal.NOT_A_MEMBER, remove(3, actor = 7))
    }
}

/** SQ-9 cheers. Twin of Swift `SquadRulesTests` / `SquadCheerTests`. */
class SquadCheerTest {
    private val today = day(2026, 12, 3)
    private val members = SQ.ids(1, 2, 3, 4, 5, 6, 7, 8)

    private fun cheer(from: Int, to: Int, day: LocalDay = today) = SquadCheerRecord(SQ.id(from), SQ.id(to), day)

    private fun check(from: Int, to: Int, sent: List<SquadCheerRecord> = emptyList()) =
        SquadRules.canCheer(SQ.id(from), SQ.id(to), members, sent, today)

    @Test
    fun onePerPairPerDay() {
        val sent = listOf(cheer(1, 2))
        assertRefused(SquadRefusal.CHEER_ALREADY_SENT_TODAY, check(1, 2, sent))
        check(2, 1, sent).value // the other direction is another pair
        check(1, 3, sent).value
        check(1, 2, listOf(cheer(1, 2, today.previous()))).value
    }

    @Test
    fun twentyPerSquadPerDay() {
        val sent = (1..8).flatMap { from -> (1..8).filter { it != from }.map { cheer(from, it) } }.take(20)
        assertEquals(20, sent.size)
        assertRefused(SquadRefusal.SQUAD_CHEER_LIMIT_REACHED, check(8, 7, sent))
        check(8, 7, sent.take(19)).value
    }

    @Test
    fun neverToSelfAndMembersOnly() {
        assertRefused(SquadRefusal.CANNOT_CHEER_SELF, check(1, 1))
        assertRefused(SquadRefusal.NOT_A_MEMBER, check(1, 9))
        assertRefused(SquadRefusal.NOT_A_MEMBER, check(9, 1))
    }
}

/** SQ-6, SQ-8, D5: check-in, reveal, Rough signal. Twin of Swift `SquadRulesTests` / `SquadCheckInTests`. */
class SquadCheckInTest {
    private val sunday = day(2026, 12, 6)
    private val rough = SquadWeekCheckIn(SQ.thisWeek, SquadWeekMood.ROUGH)

    private fun reminders(answered: Set<LocalDay>, now: Instant, count: Int = 2, zone: ZoneId = SQ.zurich) =
        SquadRules.reminderDays(answered, now, zone, count)

    @Test
    fun answersAndMoods() {
        val expected = mapOf(
            SquadCheckInAnswer.GOOD to SquadWeekMood.GOOD,
            SquadCheckInAnswer.MIXED to SquadWeekMood.MIXED,
            SquadCheckInAnswer.ROUGH to SquadWeekMood.ROUGH,
            SquadCheckInAnswer.JUST_CHECKING_IN to null,
        )
        assertEquals(expected, SquadCheckInAnswer.entries.associateWith { it.mood })
    }

    @Test
    fun D5_moodStoredOnlyWithConsent() {
        for (answer in SquadCheckInAnswer.entries) {
            assertNull(SquadRules.storedMood(answer, sharesAnswer = false))
            assertEquals(answer.mood, SquadRules.storedMood(answer, sharesAnswer = true))
        }
    }

    @Test
    fun SQ6_answerChangeableWithinTheWeekOnly() {
        fun canChange(week: LocalDay, now: Instant) = SquadRules.canChangeAnswer(week, now, SQ.zurich)
        val lastMinute = TS.date(2026, 12, 6, 23, 59)
        assertTrue(canChange(SQ.thisWeek, lastMinute))
        assertFalse(canChange(SQ.thisWeek, lastMinute + 60.seconds))
        assertFalse(canChange(SQ.lastWeek, TS.now))
    }

    @Test
    fun SQ6_reminderDaysAreTheNextUnansweredSundays() {
        val next = sunday.adding(days = 7)
        val afterNext = sunday.adding(days = 14)
        // Unanswered: this Sunday, until 18:00 sharp.
        assertEquals(listOf(sunday, next), reminders(emptySet(), TS.date(2026, 11, 30)))
        assertEquals(sunday, reminders(emptySet(), TS.date(2026, 12, 6, 17, 59)).first())
        assertEquals(next, reminders(emptySet(), TS.date(2026, 12, 6, 18)).first())
        // Answered: this week is left out; last week's answer changes nothing.
        val wednesday = TS.date(2026, 12, 2, 9)
        assertEquals(listOf(next, afterNext), reminders(setOf(SQ.thisWeek), wednesday))
        assertEquals(sunday, reminders(setOf(SQ.lastWeek), wednesday).first())
        // The other week of the server's window may be answered too.
        val both = setOf(SQ.thisWeek, SQ.thisWeek.adding(days = 7))
        assertEquals(afterNext, reminders(both, TS.date(2026, 12, 6, 20)).first())
        assertTrue(reminders(emptySet(), TS.now, count = 0).isEmpty())
        val all = SquadRules.reminderDays(emptySet(), TS.now, SQ.zurich)
        assertEquals(SquadLimits.REMINDERS_AHEAD, all.size)
        assertTrue(all.all { it.isoWeekday == 7 })
    }

    /** Sunday 18:30 in Zurich is still Sunday noon in New York. */
    @Test
    fun SQ6_reminderDaysFollowTheLocalZone() {
        val now = TS.date(2026, 12, 6, 18, 30)
        assertEquals(sunday, reminders(emptySet(), now, zone = ZoneId.of("America/New_York")).first())
        assertEquals(sunday.adding(days = 7), reminders(emptySet(), now).first())
    }

    @Test
    fun serverWeekIsTheZurichWeek() {
        assertEquals(SQ.thisWeek, SquadWeek.serverWeekStart(TS.date(2026, 12, 6, 23, 59)))
        assertEquals(SQ.thisWeek.adding(days = 7), SquadWeek.serverWeekStart(TS.date(2026, 12, 7)))
    }

    @Test
    fun wireDaysReadBack() {
        assertEquals(day(2026, 2, 3), LocalDay.fromWire("${day(2026, 2, 3)}"))
        val bad = listOf(
            "", "2026-2-3", "2026-02-30", "2026-13-01", "2026-02-03T10:00:00Z", "-026-02-03", "2026-02",
        )
        for (text in bad) assertNull(text, LocalDay.fromWire(text))
    }

    @Test
    fun D5_othersMoodsOnlyAfterMyOwnAnswer() {
        fun visible(mood: SquadWeekMood?, isMe: Boolean, answered: Boolean) =
            SquadRules.visibleMood(mood, isMe, viewerAnsweredThisWeek = answered)
        assertNull(visible(SquadWeekMood.ROUGH, isMe = false, answered = false))
        assertEquals(SquadWeekMood.ROUGH, visible(SquadWeekMood.ROUGH, isMe = false, answered = true))
        assertNull(visible(null, isMe = false, answered = true))
        assertEquals(SquadWeekMood.GOOD, visible(SquadWeekMood.GOOD, isMe = true, answered = false))
    }

    @Test
    fun SQ5_encouragementFlagNeedsOptInRoughAndMyAnswer() {
        fun flag(
            mood: SquadWeekMood?,
            shares: Boolean = true,
            me: Boolean = false,
            answered: Boolean = true,
        ) = SquadRules.showsNeedsEncouragement(mood, shares, me, answered)
        assertTrue(flag(SquadWeekMood.ROUGH))
        assertFalse(flag(SquadWeekMood.ROUGH, answered = false)) // the same gate as the mood
        assertFalse(flag(SquadWeekMood.ROUGH, shares = false))
        assertFalse(flag(SquadWeekMood.MIXED))
        assertFalse(flag(null))
        assertFalse(flag(SquadWeekMood.ROUGH, me = true))
    }

    @Test
    fun SQ5_joinWeekCutOff() {
        assertFalse(SquadRules.isVisible(SQ.lastWeek, viewerJoinedWeek = SQ.thisWeek))
        assertTrue(SquadRules.isVisible(SQ.thisWeek, viewerJoinedWeek = SQ.thisWeek))
    }

    @Test
    fun SQ8_roughSignalAtMostOncePerWeek() {
        assertTrue(SquadRules.roughSignalDue(rough, sharesAnswer = true))
        assertFalse(SquadRules.roughSignalDue(rough, sharesAnswer = false))
        // Sent, then Good, then Rough again in the same week: no second signal.
        val sent = rough.copy(roughPushed = true)
        assertFalse(SquadRules.roughSignalDue(sent, sharesAnswer = true))
        val again = sent.copy(mood = SquadWeekMood.GOOD).copy(mood = SquadWeekMood.ROUGH)
        assertFalse(SquadRules.roughSignalDue(again, sharesAnswer = true))
        // A new week starts fresh.
        val newWeek = SquadWeekCheckIn(day(2026, 12, 7), SquadWeekMood.ROUGH)
        assertTrue(SquadRules.roughSignalDue(newWeek, sharesAnswer = true))
    }

    @Test
    fun SQ8_changedAwayFromRoughBeforeTheDigestSendsNothing() {
        for (mood in listOf(SquadWeekMood.MIXED, null)) {
            assertFalse(SquadRules.roughSignalDue(rough.copy(mood = mood), sharesAnswer = true))
        }
    }

    @Test
    fun SQ8_optOutNullsCurrentAndPreviousWeekOnly() {
        val rows = listOf(
            rough.copy(roughPushed = true),
            SquadWeekCheckIn(SQ.lastWeek, SquadWeekMood.GOOD),
            SquadWeekCheckIn(SQ.twoWeeksAgo, SquadWeekMood.MIXED),
        )
        val after = SquadRules.applyOptOut(rows, currentWeek = SQ.thisWeek)
        assertEquals(listOf(null, null, SquadWeekMood.MIXED), after.map { it.mood })
        // Sharing again cannot send this week a second time.
        assertEquals(listOf(true, false, false), after.map { it.roughPushed })
        assertFalse(SquadRules.roughSignalDue(after.first(), sharesAnswer = true))
    }

    @Test
    fun SQ8_optInResendsTheCurrentWeekOnce() {
        fun resend(answered: LocalDay?, resent: LocalDay? = null) =
            SquadRules.shouldResendAfterOptIn(answered, resent, TS.now, SQ.zurich)
        assertTrue(resend(SQ.thisWeek))
        assertFalse(resend(SQ.thisWeek, resent = SQ.thisWeek))
        assertFalse(resend(SQ.lastWeek))
        assertFalse(resend(null))
    }

    @Test
    fun D10_retentionKeepsTwoWeeks() {
        assertEquals(SQ.twoWeeksAgo, SquadRules.oldestRetainedWeek(SQ.thisWeek))
    }
}

/** SQ-5, SQ-16: the overall streak without a kind. Twin of Swift `SquadRulesTests` / `SquadOverallStreakTests`. */
class SquadOverallStreakTest {
    @Test
    fun overallIsMaxOverAllModules() {
        val summaries = listOf(StreakSummary(3, 40), StreakSummary(12, 12), StreakSummary(0, 5))
        assertEquals(StreakSummary(12, 40), SquadRules.overallStreak(summaries))
        assertEquals(StreakSummary(0, 0), SquadRules.overallStreak(emptyList()))
        // A relapse only lowers the number if that module had the longest streak.
        val afterReset = listOf(StreakSummary(0, 40), StreakSummary(12, 12))
        assertEquals(12, SquadRules.overallStreak(afterReset).current)
    }

    @Test
    fun SQ5_staleAfterSevenDaysAndHiddenWhenNotShared() {
        val today = day(2026, 12, 13)
        fun shown(asOf: LocalDay?, shares: Boolean = true, phase: SquadPhase = SquadPhase.ACTIVE) =
            SquadRules.displayedOverall(9, asOf, shares, phase, today)
        assertEquals(9, shown(today))
        assertEquals(9, shown(today.adding(days = -7)))
        assertNull(shown(today.adding(days = -8)))
        assertEquals(9, shown(today.next())) // a member east of me is already a day ahead
        assertNull(shown(today, shares = false))
        assertNull(shown(null))
        assertNull(shown(today, phase = SquadPhase.FORMING))
    }
}
