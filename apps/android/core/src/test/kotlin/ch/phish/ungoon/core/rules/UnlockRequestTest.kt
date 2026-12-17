package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.assertUnreadable
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.minutes
import ch.phish.ungoon.core.seconds
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

/** UR-1 … UR-6 unlock requests and grants. Twin of Swift `UnlockRequestAndStreakTests` / `UnlockRequestTests`. */
class UnlockRequestTest {
    private fun validate(
        history: List<UnlockRequestRecord>,
        minutes: Int = 15,
        partner: Boolean = true,
        now: Instant = TS.now,
    ) = UnlockRequestPolicy.validate(minutes, partner, history, now)

    private fun grant(minutes: Int = 15, approvedAt: Instant = TS.now) =
        UnlockGrant.make(ModuleSlot.PORN, approvedAt, minutes)

    private fun record(
        slot: ModuleSlot,
        sentAt: Instant,
        status: UnlockRequestStatus = UnlockRequestStatus.PENDING,
    ) = UnlockRequestRecord(slot, 15, sentAt, status)

    @Test
    fun allowedDurations() {
        for (minutes in listOf(5, 15, 30, 60)) {
            validate(emptyList(), minutes).value
            grant(minutes).value
        }
    }

    @Test
    fun otherDurationsRejected() {
        for (minutes in listOf(0, 1, 10, 45, 61, 120)) {
            assertRefused(RuleError.InvalidUnlockDuration, validate(emptyList(), minutes))
            assertRefused(RuleError.InvalidUnlockDuration, grant(minutes))
        }
    }

    @Test
    fun needsPartner() {
        assertRefused(RuleError.NoPartner, validate(emptyList(), partner = false))
    }

    /** A rolling window like on the server, not local midnight. */
    @Test
    fun sixPerRollingTwentyFourHours() {
        val morning = TS.date(2026, 12, 3, 8)
        val history = List(6) { record(ModuleSlot.GAMING, morning + (it * 20).minutes) }
        val blocked = RuleError.UnlockRequestDailyLimitReached
        assertRefused(blocked, validate(history))
        validate(history.take(5)).value
        assertRefused(blocked, validate(history, now = TS.date(2026, 12, 4)))
        assertRefused(blocked, validate(history, now = morning + 24.hours - 1.seconds))
        validate(history, now = morning + 24.hours).value
    }

    @Test
    fun tenMinuteGapBoundary() {
        val history = listOf(record(ModuleSlot.PORN, TS.now))
        assertRefused(
            RuleError.UnlockRequestTooSoon(TS.now + 600.seconds),
            validate(history, now = TS.now + 599.seconds),
        )
        validate(history, now = TS.now + 600.seconds).value
    }

    @Test
    fun pendingExpiresAfterThirtyMinutes() {
        val record = record(ModuleSlot.PORN, TS.now)
        assertEquals(UnlockRequestStatus.PENDING, record.effectiveStatus(TS.now + 1_799.seconds))
        assertEquals(UnlockRequestStatus.EXPIRED, record.effectiveStatus(TS.now + 1_800.seconds))
        val denied = record.copy(status = UnlockRequestStatus.DENIED)
        assertEquals(UnlockRequestStatus.DENIED, denied.effectiveStatus(TS.now + 9_999.seconds))
    }

    @Test
    fun newRequestReplacesPendingForSameModuleOnly() {
        val history = listOf(
            record(ModuleSlot.PORN, TS.now),
            record(ModuleSlot.GAMING, TS.now),
            record(ModuleSlot.PORN, TS.now - 60.seconds, UnlockRequestStatus.APPROVED),
        )
        val later = TS.now + 700.seconds
        val result = UnlockRequestPolicy.replacing(history, record(ModuleSlot.PORN, later), later)
        val expected = listOf(
            UnlockRequestStatus.CANCELLED,
            UnlockRequestStatus.PENDING,
            UnlockRequestStatus.APPROVED,
            UnlockRequestStatus.PENDING,
        )
        assertEquals(expected, result.map { it.status })
    }

    @Test
    fun countsForSevenAndThirtyDays() {
        fun ago(days: Int) = TS.now - (24 * days).hours
        val history = listOf(
            record(ModuleSlot.PORN, ago(2), UnlockRequestStatus.APPROVED),
            record(ModuleSlot.PORN, ago(3), UnlockRequestStatus.DENIED),
            record(ModuleSlot.PORN, ago(10), UnlockRequestStatus.APPROVED),
            record(ModuleSlot.GAMING, TS.now - 1.hours),
            record(ModuleSlot.GAMING, ago(40), UnlockRequestStatus.DENIED),
        )
        val gaming = ModuleSlot.GAMING to UnlockCounts(requests = 1)
        assertEquals(
            mapOf(ModuleSlot.PORN to UnlockCounts(2, 1, 1), gaming),
            UnlockRequestPolicy.counts(history, lastDays = 7, TS.now),
        )
        assertEquals(
            mapOf(ModuleSlot.PORN to UnlockCounts(3, 2, 1), gaming),
            UnlockRequestPolicy.counts(history, lastDays = 30, TS.now),
        )
    }

    @Test
    fun grantLifecycle() {
        val grant = grant(minutes = 30).value
        val applyBy = TS.now + 600.seconds
        assertEquals(UnlockGrant.State.AwaitingApply(applyBy), grant.state(TS.now + 60.seconds))
        assertEquals(UnlockGrant.State.ExpiredUnused, grant.state(TS.now + 601.seconds))
        val applied = grant.apply(applyBy).value
        assertEquals(UnlockGrant.State.Active(applyBy + 30.minutes), applied.state(applyBy))
        assertEquals(UnlockGrant.State.Ended, applied.state(TS.now + 2_400.seconds))
        assertRefused(RuleError.ApprovalAlreadyApplied, applied.apply(TS.now + 601.seconds))
    }

    /** UR-3: an approval time slightly ahead still gives exactly its minutes from the time it was applied. */
    @Test
    fun grantAppliedBeforeApprovalTimeLastsOnlyItsMinutes() {
        val early = TS.now - 30.seconds
        val grant = grant(minutes = 5).value.apply(early).value
        assertEquals(early, grant.appliedAt)
        assertEquals(UnlockGrant.State.Active(early + 5.minutes), grant.state(early))
        assertEquals(UnlockGrant.State.Ended, grant.state(early + 5.minutes))
    }

    /** UR-3: an approval one hour ahead of trusted time must not open anything for 65 min. */
    @Test
    fun grantApprovedFarInTheFutureIsRefused() {
        val grant = grant(minutes = 5, approvedAt = TS.now + 1.hours).value
        assertRefused(RuleError.ApprovalTimeInFuture, grant.apply(TS.now))
        assertFalse(grant.isActive(TS.now + 30.minutes))
        val skewed = grant(minutes = 5, approvedAt = TS.now + 120.seconds).value.apply(TS.now).value
        assertTrue(skewed.isActive(TS.now + 5.minutes - 1.seconds))
        assertFalse(skewed.isActive(TS.now + 5.minutes))
    }

    @Test
    fun grantStateNeverActiveOutsideItsWindow() {
        val grant = grant().value.apply(TS.now).value
        assertFalse(grant.isActive(TS.now - 1.seconds))
        assertTrue(grant.isActive(TS.now))
        assertFalse(grant.isActive(TS.now + 15.minutes))
    }

    @Test
    fun grantForAnotherModuleIsRefused() {
        val porn = TS.module(ModuleSlot.PORN)
        val foreign = UnlockGrant.make(ModuleSlot.GAMBLING, TS.now, 15).value
        assertRefused(RuleError.GrantForOtherModule, TS.runtime(porn).receiveGrant(foreign, porn))
        val received = TS.runtime(porn).receiveGrant(grant().value, porn).value
        assertRefused(
            RuleError.GrantForOtherModule,
            received.applyGrant(TS.module(ModuleSlot.GAMBLING), TS.now),
        )
    }

    @Test
    fun decodedGrantWithInvalidMinutesIsRejected() {
        val serializer = UnlockGrant.serializer()
        val text = SnapshotJson.encodeToString(serializer, grant().value)
        assertEquals(grant().value, SnapshotJson.decodeFromString(serializer, text))
        val forged = text.replace("\"minutes\":15", "\"minutes\":600")
        assertTrue(forged != text)
        assertUnreadable(forged) { SnapshotJson.decodeFromString(serializer, it) }
    }
}
