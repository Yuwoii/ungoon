package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.minutes
import ch.phish.ungoon.core.seconds
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.util.UUID

/** S9 states (UR-2 … UR-5) and the S8 limit (UR-4). Twin of Swift `UnlockRequestLifecycleTests`. */
class UnlockRequestLifecycleTest {
    private val requestId = UUID(1, 1)

    private fun request(
        status: UnlockRequestStatus = UnlockRequestStatus.PENDING,
        granted: Int? = null,
        respondedAt: Instant? = null,
        id: UUID = requestId,
    ) = OutgoingUnlockRequest(
        id = id,
        slot = ModuleSlot.GAMING,
        requestedMinutes = 15,
        reason = UnlockPresetReason.WORK,
        sentAt = TS.now,
        status = status,
        grantedMinutes = granted,
        respondedAt = respondedAt,
    )

    private fun record(kind: PartnerRequestKind, minutesAgo: Int, slot: ModuleSlot = ModuleSlot.GAMING) =
        UnlockRequestRecord(slot, 15, TS.now - minutesAgo.minutes, kind = kind)

    private fun unlock(minutesAgo: Int, slot: ModuleSlot = ModuleSlot.GAMING) =
        record(PartnerRequestKind.UNLOCK, minutesAgo, slot)

    private fun weakening(minutesAgo: Int) = record(PartnerRequestKind.WEAKENING, minutesAgo)

    private fun history(vararg minutesAgo: Int) = minutesAgo.map { unlock(it) }

    private fun limit(history: List<UnlockRequestRecord>, kind: PartnerRequestKind = PartnerRequestKind.UNLOCK) =
        UnlockRequestPolicy.limit(history, TS.now, kind)

    private fun validate(history: List<UnlockRequestRecord>, kind: PartnerRequestKind) =
        UnlockRequestPolicy.validate(15, hasPartner = true, history, TS.now, kind)

    @Test
    fun pendingWaitsUntilThirtyMinutesThenNoAnswer() {
        val value = request()
        assertEquals(TS.now + 30.minutes, value.expiresAt)
        assertEquals(UnlockRequestPhase.Waiting(value.expiresAt), value.phase(TS.now + 29.minutes))
        assertEquals(UnlockRequestPhase.NoAnswer, value.phase(TS.now + 30.minutes))
        assertTrue(value.phase(TS.now).isInFlight)
        assertFalse(value.phase(TS.now).isFinished)
    }

    @Test
    fun approvedIsApplyingForTenMinutesThenStale() {
        val answered = TS.now + 3.minutes
        val value = request(UnlockRequestStatus.APPROVED, respondedAt = answered)
        val applyBy = answered + 10.minutes
        assertEquals(UnlockRequestPhase.Approved(15, applyBy), value.phase(applyBy))
        assertEquals(UnlockRequestPhase.ApprovalStale(answered), value.phase(applyBy + 1.seconds))
        assertTrue(value.phase(answered + 11.minutes).isFinished)
    }

    @Test
    fun approveForOtherMinutesUsesTheGrantedMinutes() {
        val answered = TS.now + 1.minutes
        val value = request(UnlockRequestStatus.APPROVED, granted = 30, respondedAt = answered)
        val grant = checkNotNull(value.pendingGrant)
        assertEquals(30, grant.minutes)
        val applied = value.recordApplied(grant.apply(answered + 1.minutes).value).value
        assertNull(applied.pendingGrant)
        val until = answered + 31.minutes
        assertEquals(UnlockRequestPhase.Active(until, 30), applied.phase(answered + 5.minutes))
        assertEquals(UnlockRequestPhase.Ended(until), applied.phase(until))
        assertTrue(applied.phase(until).isFinished)
    }

    @Test
    fun appliedGrantSurvivesAStaleServerRead() {
        val answered = TS.now + 1.minutes
        val value = request(UnlockRequestStatus.APPROVED, respondedAt = answered)
        val grant = checkNotNull(value.pendingGrant).apply(answered).value
        val updated = value.recordApplied(grant).value.updated(server = request())
        assertEquals(UnlockRequestStatus.APPROVED, updated.status)
        assertEquals(
            UnlockRequestPhase.Active(answered + 15.minutes, 15),
            updated.phase(answered + 2.minutes),
        )
    }

    @Test
    fun recordAppliedRefusesAnUnappliedOrForeignGrant() {
        val value = request(UnlockRequestStatus.APPROVED, respondedAt = TS.now)
        val unapplied = UnlockGrant.make(ModuleSlot.GAMING, TS.now, 15).value
        assertRefused(RuleError.ApprovalExpiredUnused, value.recordApplied(unapplied))
        val other = UnlockGrant.make(ModuleSlot.PORN, TS.now, 15).value.apply(TS.now).value
        assertRefused(RuleError.GrantForOtherModule, value.recordApplied(other))
    }

    @Test
    fun missingAnswerTimeFailsClosedToTheSendTime() {
        val value = request(UnlockRequestStatus.APPROVED)
        assertEquals(UnlockRequestPhase.ApprovalStale(TS.now), value.phase(TS.now + 11.minutes))
    }

    @Test
    fun deniedExpiredAndCancelled() {
        val denied = request(UnlockRequestStatus.DENIED, respondedAt = TS.now)
        assertEquals(UnlockRequestPhase.Denied, denied.phase(TS.now))
        assertEquals(UnlockRequestPhase.NoAnswer, request(UnlockRequestStatus.EXPIRED).phase(TS.now))
        assertEquals(UnlockRequestPhase.Withdrawn, request(UnlockRequestStatus.CANCELLED).phase(TS.now))
        assertEquals("S9-Denied", UnlockRequestPhase.Denied.stateId)
    }

    @Test
    fun updateIgnoresAnotherRequest() {
        val other = request(UnlockRequestStatus.DENIED, id = UUID(2, 2))
        assertEquals(UnlockRequestStatus.PENDING, request().updated(server = other).status)
    }

    @Test
    fun historyRecordCarriesCountsOnly() {
        assertEquals(
            UnlockRequestRecord(ModuleSlot.GAMING, 15, TS.now, UnlockRequestStatus.DENIED),
            request(UnlockRequestStatus.DENIED).historyRecord,
        )
    }

    // S8 limit (UR-4)

    @Test
    fun noLimitWhenTheGapAndTheDayAreFree() {
        assertNull(limit(emptyList()))
        assertNull(limit(history(10)))
    }

    @Test
    fun tenMinuteGap() {
        assertEquals(UnlockRequestLimit.TooSoon(TS.now + 6.minutes), limit(history(4)))
    }

    @Test
    fun sixInTwentyFourHoursUntilTheOldestLeaves() {
        assertEquals(
            UnlockRequestLimit.DailyLimit(TS.now + 4.hours),
            limit(history(1200, 600, 300, 180, 120, 60)),
        )
        // Older than 24 h does not count.
        assertNull(limit(history(1500, 600, 300)))
    }

    @Test
    fun theLaterRetryWins() {
        // Six in the window and the last one 2 min ago: the daily limit ends later than the gap.
        assertEquals(
            UnlockRequestLimit.DailyLimit(TS.now + 1.hours),
            limit(history(1380, 600, 300, 180, 60, 2)),
        )
        // The oldest leaves in 1 min but the gap needs 8 more: the gap wins.
        assertEquals(
            UnlockRequestLimit.TooSoon(TS.now + 8.minutes),
            limit(history(1439, 600, 300, 180, 60, 2)),
        )
    }

    // UR-4: the gap is only between unlock requests (owner decision 2026-12-12)

    @Test
    fun UR4_unlockAfterUnlockWithinTenMinutesIsLimited() {
        val history = listOf(unlock(4, ModuleSlot.PORN)) // across modules too
        val retryAt = TS.now + 6.minutes
        assertEquals(UnlockRequestLimit.TooSoon(retryAt), limit(history))
        assertRefused(RuleError.UnlockRequestTooSoon(retryAt), validate(history, PartnerRequestKind.UNLOCK))
    }

    @Test
    fun UR4_weakeningAfterUnlockIsNotGapLimited() {
        assertNull(limit(history(1), PartnerRequestKind.WEAKENING))
        validate(history(1), PartnerRequestKind.WEAKENING).value
    }

    @Test
    fun UR4_unlockAfterWeakeningIsNotGapLimited() {
        assertNull(limit(listOf(weakening(1))))
        validate(listOf(weakening(1)), PartnerRequestKind.UNLOCK).value
        // The gap counts the last unlock request, not a later weakening one.
        val mixed = listOf(unlock(8), weakening(1))
        assertEquals(UnlockRequestLimit.TooSoon(TS.now + 2.minutes), limit(mixed))
        // Weakening after weakening: no gap either.
        assertNull(limit(mixed, PartnerRequestKind.WEAKENING))
    }

    @Test
    fun UR4_dailyCapCountsBothKindsForBothKinds() {
        val six = listOf(unlock(1200), weakening(600), unlock(300), weakening(180), unlock(120), weakening(60))
        for (kind in PartnerRequestKind.entries) {
            assertEquals("$kind", UnlockRequestLimit.DailyLimit(TS.now + 4.hours), limit(six, kind))
            assertRefused(RuleError.UnlockRequestDailyLimitReached, validate(six, kind))
        }
        assertNull(limit(six.take(5), PartnerRequestKind.WEAKENING))
    }

    /** No gap applies to a weakening request, so `rate_limited` can only be the daily cap. */
    @Test
    fun UR4_serverRetryForAWeakeningIsTheDailyLimit() {
        val retryAt = TS.now + 7.minutes
        assertEquals(
            UnlockRequestLimit.DailyLimit(retryAt),
            UnlockRequestPolicy.limit(emptyList(), TS.now, retryAt, PartnerRequestKind.WEAKENING),
        )
    }

    /** State stored before `kind` existed still reads, as an unlock request. */
    @Test
    fun recordKindDefaultsToUnlockAndOldStateDecodes() {
        assertEquals(PartnerRequestKind.UNLOCK, UnlockRequestRecord(ModuleSlot.PORN, 5, TS.now).kind)
        val old = """{"slot":"porn","requestedMinutes":5,"sentAt":"2026-12-03T09:00:00Z","status":"denied"}"""
        val serializer = UnlockRequestRecord.serializer()
        assertEquals(
            UnlockRequestRecord(ModuleSlot.PORN, 5, TS.now, UnlockRequestStatus.DENIED),
            SnapshotJson.decodeFromString(serializer, old),
        )
        val text = SnapshotJson.encodeToString(serializer, weakening(3))
        assertEquals(weakening(3), SnapshotJson.decodeFromString(serializer, text))
    }

    @Test
    fun newUnlockRequestDoesNotCancelAPendingWeakeningRequest() {
        val result = UnlockRequestPolicy.replacing(listOf(weakening(20), unlock(15)), unlock(0), TS.now)
        val expected =
            listOf(UnlockRequestStatus.PENDING, UnlockRequestStatus.CANCELLED, UnlockRequestStatus.PENDING)
        assertEquals(expected, result.map { it.status })
    }

    @Test
    fun unlockCountsIgnoreWeakeningRequests() {
        val counts = UnlockRequestPolicy.counts(listOf(weakening(20), unlock(15)), lastDays = 7, TS.now)
        assertEquals(UnlockCounts(requests = 1), counts[ModuleSlot.GAMING])
    }

    @Test
    fun serverRetryAtIsMappedToALimit() {
        fun mapped(history: List<UnlockRequestRecord>, retryAt: Instant) =
            UnlockRequestPolicy.limit(history, TS.now, retryAt)
        val soon = TS.now + 7.minutes
        assertEquals(UnlockRequestLimit.TooSoon(soon), mapped(emptyList(), soon))
        val late = TS.now + 3.hours
        assertEquals(UnlockRequestLimit.DailyLimit(late), mapped(emptyList(), late))
        assertEquals(
            UnlockRequestLimit.DailyLimit(TS.now + 4.hours),
            mapped(history(1200, 600, 300, 180, 120, 60), TS.now + 5.minutes),
        )
    }

    /** UR-1 "Ask partner". */
    @Test
    fun canRequestPartnerFollowsTheDecision() {
        assertTrue(UnlockDecision.LockedRequestPartner(null).canRequestPartner)
        assertFalse(UnlockDecision.LockedNoPartner(null).canRequestPartner)
        assertTrue(UnlockDecision.DailyLimitReached(true).canRequestPartner)
        assertFalse(UnlockDecision.DailyLimitReached(false).canRequestPartner)
        assertTrue(UnlockDecision.Cooldown(10, 0, 0, true).canRequestPartner)
        assertFalse(UnlockDecision.Pause(8, 3).canRequestPartner)
        assertFalse(UnlockDecision.Open(null, OpenReason.NOT_SHIELDED).canRequestPartner)
    }
}
