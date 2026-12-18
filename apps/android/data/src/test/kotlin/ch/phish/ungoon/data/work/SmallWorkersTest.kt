package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.privacy.WireAuthStatus
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.TimeReference
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.core.privacy.UnlockRequestPayload
import ch.phish.ungoon.data.Fixture
import ch.phish.ungoon.data.fake.FakePartnerService
import ch.phish.ungoon.data.net.ServerTimeSample
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerNotice
import ch.phish.ungoon.data.state.HeartbeatContext
import ch.phish.ungoon.data.state.ShieldCounts
import ch.phish.ungoon.data.success
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration
import java.time.Instant
import java.util.UUID

class SmallWorkersTest {
    private var now = Fixture.now
    private val partner = FakePartnerService { now }.apply {
        partner = MyPartner.Paired("Alex", now() - Duration.ofDays(1), isMutual = false)
    }

    // Server time

    private fun sample(time: Instant, uptime: Duration, boot: String = "a", roundTrip: Duration = Duration.ZERO) =
        ServerTimeSample(time, uptime, boot, roundTrip)

    @Test
    fun `the first server time replaces the phone's, a similar one does not`() {
        val hour = Duration.ofHours(1)
        val wrongClock = TimeReference().observe(ClockReading(now + Duration.ofDays(3), hour, "a"))
        val confirmed = ServerTime.adopt(wrongClock, sample(now, hour))!!
        assertTrue(confirmed.anchor!!.isServerTime)
        assertEquals(now, confirmed.trustedNow(ClockReading(now + Duration.ofDays(3), hour, "a")))

        val later = hour + Duration.ofMinutes(1)
        val inAMinute = now + Duration.ofMinutes(1)
        assertNull(ServerTime.adopt(confirmed, sample(inAMinute - Duration.ofSeconds(1), later)))
        assertNotNull(ServerTime.adopt(confirmed, sample(inAMinute + Duration.ofSeconds(40), later)))
        assertNotNull("after a reboot", ServerTime.adopt(confirmed, sample(inAMinute, Duration.ofMinutes(2), "b")))
    }

    @Test
    fun `an answer that took long tells no time`() {
        assertNull(ServerTime.adopt(TimeReference(), sample(now, Duration.ZERO, roundTrip = Duration.ofSeconds(11))))
    }

    // Heartbeat

    private val context = HeartbeatContext(Fixture.friend, hasPartner = true, nudgeOn = 1, lockdownOn = 1)

    private fun isDue(minutesAgo: Long?, inFront: Boolean, hasPartner: Boolean = true, isStart: Boolean = false) =
        HeartbeatRules.isDue(hasPartner, minutesAgo?.let { now - Duration.ofMinutes(it) }, now, inFront, isStart)

    @Test
    fun `when a check-in is due`() {
        assertTrue(isDue(null, inFront = false))
        assertFalse(isDue(14, inFront = true))
        assertTrue(isDue(15, inFront = true))
        assertFalse(isDue(8 * 60 - 1, inFront = false))
        assertTrue(isDue(8 * 60, inFront = false))
        assertTrue(isDue(1, inFront = true, isStart = true))
        assertTrue("the clock was corrected", isDue(-5, inFront = true))
        assertFalse(isDue(null, inFront = true, hasPartner = false, isStart = true))
        fun withNews(hasPartner: Boolean) =
            HeartbeatRules.isDue(hasPartner, now - Duration.ofMinutes(1), now, isInFront = false, isStatusNews = true)
        assertTrue(withNews(hasPartner = true))
        assertFalse(withNews(hasPartner = false))
    }

    @Test
    fun `the reminder comes 30 h after the last accepted check-in`() {
        assertEquals(now + Duration.ofHours(30), HeartbeatRules.reminderAt(now, context))
        assertNull(HeartbeatRules.reminderAt(null, context))
        assertNull(HeartbeatRules.reminderAt(now, context.copy(hasPartner = false)))
        assertNull(HeartbeatRules.reminderAt(now, context.copy(nudgeOn = 0, lockdownOn = 0)))
    }

    @Test
    fun `a check-in with an unclear permission tells the last known one`() {
        fun make(status: WireAuthStatus?, last: WireAuthStatus?, context: HeartbeatContext = this.context) =
            HeartbeatRules.payload(context, status, last, now, "0.1").success()
        assertEquals(WireAuthStatus.DENIED, make(WireAuthStatus.DENIED, WireAuthStatus.APPROVED).authStatus)
        assertEquals(WireAuthStatus.APPROVED, make(null, WireAuthStatus.APPROVED).authStatus)
        assertEquals(WireAuthStatus.NOT_DETERMINED, make(null, null).authStatus)
        val counted = make(null, null, context.copy(shieldCounts = ShieldCounts(4, 3)))
        assertEquals(4 to 3, counted.shieldsExpectedCount to counted.shieldsAppliedCount)
        assertEquals(1 to 0, counted.enabledNudgeCount to counted.enabledCommitCount)
    }

    // Notices

    private fun notice(name: String, hoursAgo: Long) =
        PartnerNotice(UUID.randomUUID(), name, now - Duration.ofHours(hoursAgo))

    @Test
    fun `notices show one at a time and go at once`() = runBlocking {
        val notices = PartnerNotices(partner)
        val (old, new) = notice("Alex", 5) to notice("Kim", 1)
        partner.noticeList = listOf(old, new)
        notices.load()
        assertEquals(new, notices.state.value.card)
        notices.dismiss(new.id)
        assertEquals(old, notices.state.value.card)
        assertEquals(listOf(old), partner.noticeList)
    }

    @Test
    fun `a notice comes back when the server did not hear it`() = runBlocking {
        val notices = PartnerNotices(partner)
        val mine = notice("Alex", 1)
        partner.noticeList = listOf(mine)
        notices.load()
        partner.isOffline = true
        notices.dismiss(mine.id)
        assertEquals(mine, notices.state.value.card)
        assertEquals(PartnerError.Offline, notices.state.value.dismissError)
        notices.load()
        assertEquals("a failed fetch keeps it", mine, notices.state.value.card)
        partner.isOffline = false
        partner.noticeList = emptyList()
        notices.dismiss(mine.id)
        assertNull("gone there already", notices.state.value.card)
        assertNull(notices.state.value.dismissError)
    }

    @Test
    fun `signing out takes the notices along`() = runBlocking {
        val notices = PartnerNotices(partner)
        partner.noticeList = listOf(notice("Alex", 1))
        notices.load()
        partner.isSignedIn = false
        notices.load()
        assertNull(notices.state.value.card)
    }

    // Unlock requests

    private val module = Module(ModuleSlot.SOCIAL, level = Level.LOCKDOWN)
    private val runtime = ModuleRuntime(LocalDay(2026, 12, 10), Level.LOCKDOWN)
    private val followUp = UnlockFollowUp(partner::unlockRequest)

    private suspend fun ask() = partner.createUnlockRequest(
        UnlockRequestPayload
            .make(ModuleSlot.SOCIAL, Level.LOCKDOWN, 15, UnlockPresetReason.TALKING_TO_SOMEONE).success(),
    ).success()

    @Test
    fun `an approval opens the module, with the minutes the server has`() = runBlocking {
        val request = ask()
        partner.answerMine(request.id, isApproved = true, minutes = 30)
        val result = followUp.apply(request, module, runtime) { now } as ApprovalResult.Opened
        assertEquals(UnlockRequestStatus.APPROVED, result.request.status)
        assertEquals(now + Duration.ofMinutes(30), result.runtime.exemptUntil(now))
        val again = followUp.apply(result.request, module, result.runtime) { now }
        assertFalse("only once", again is ApprovalResult.Opened)
    }

    @Test
    fun `an old approval on the phone opens nothing if the server says otherwise`() = runBlocking {
        val request = ask()
        partner.answerMine(request.id, isApproved = true)
        val approved = followUp.refresh(request).success()
        partner.isOffline = true
        assertEquals(
            ApprovalResult.NotConfirmed(PartnerError.Offline), followUp.apply(approved, module, runtime) { now },
        )
        partner.isOffline = false
        assertTrue(followUp.apply(ask(request.sentAt), module, runtime) { now } is ApprovalResult.NotApproved)
    }

    private suspend fun ask(after: Instant) = run {
        now = after + Duration.ofMinutes(11)
        ask()
    }

    @Test
    fun `an approval used too late opens nothing`() = runBlocking {
        val request = ask()
        partner.answerMine(request.id, isApproved = true)
        val late = followUp.apply(request, module, runtime) { now + Duration.ofDays(1) }
        assertTrue(late is ApprovalResult.NotValid)
    }

    @Test
    fun `a request that is gone there has expired here`() = runBlocking {
        val request = ask()
        partner.nextError = PartnerError.NotFound
        assertEquals(UnlockRequestStatus.EXPIRED, followUp.refresh(request).success().status)
        assertTrue(UnlockFollowUp.shouldPoll(request, now))
        assertFalse(UnlockFollowUp.shouldPoll(request, now + Duration.ofMinutes(31)))
        assertFalse(UnlockFollowUp.shouldPoll(followUp.refresh(request).success().let {
            partner.answerMine(it.id, isApproved = false)
            followUp.refresh(it).success()
        }, now))
    }
}
