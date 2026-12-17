package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.privacy.LevelDrop
import ch.phish.ungoon.core.privacy.PartnerKindConsent
import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.privacy.TamperEventKind
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.data.Fixture
import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.account.SignInMethod
import ch.phish.ungoon.data.fake.FakeAccountService
import ch.phish.ungoon.data.fake.FakePartnerService
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.state.DeviceStateStore
import ch.phish.ungoon.data.success
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.time.Duration

class TamperQueueTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val now = Fixture.now
    private val service = FakePartnerService { now }
    private val account = FakeAccountService(Account("Sam", SignInMethod.GOOGLE, needsName = false))

    private inner class Phone {
        val store = DeviceStateStore(folder.root.toPath().resolve("state.json"))
        val gate = PartnerKindGate(store, account) {}
        val queue = TamperQueue(store, gate::mayName, service::reportTamper, service::hasTamperReport)
        val waiting get() = store.snapshot?.tamperQueue.orEmpty()
    }

    private val phone by lazy { Phone() }

    private fun revoked(minutesAgo: Long) = TamperEventPayload.authRevoked(now - Duration.ofMinutes(minutesAgo))

    private val weakened = TamperEventPayload.weakening(
        TamperEventKind.MODULE_WEAKENED, WeakeningReason.LOWER_LEVEL, ModuleSlot.GAMBLING, now,
        LevelDrop(Level.LOCKDOWN, Level.COMMIT),
    ).success()

    @Test
    fun `a report made offline goes out later with the time it happened, also after a restart`() = runBlocking {
        service.isOffline = true
        phone.queue.report(revoked(90), hasPartner = true, now)
        phone.queue.report(revoked(60), hasPartner = true, now)
        assertEquals(2, phone.waiting.size)
        service.isOffline = false
        val restarted = Phone()
        restarted.store.load()
        restarted.queue.flush(hasPartner = true, now)
        assertEquals(listOf(revoked(90), revoked(60)), service.tamperEvents)
        assertTrue(restarted.waiting.isEmpty())
    }

    @Test
    fun `without a partner nothing is kept or sent`() = runBlocking {
        phone.queue.report(revoked(0), hasPartner = false, now)
        phone.store.load()
        assertTrue(phone.waiting.isEmpty())
        assertTrue(service.tamperEvents.isEmpty())
    }

    @Test
    fun `the newest 50 stay, and none older than the server takes`() = runBlocking {
        service.isOffline = true
        phone.queue.report(TamperEventPayload.authRevoked(now - Duration.ofDays(31)), hasPartner = true, now)
        assertTrue(phone.waiting.isEmpty())
        (60L downTo 1L).forEach { phone.queue.report(revoked(it), hasPartner = true, now) }
        assertEquals((50L downTo 1L).map(::revoked), phone.waiting)
    }

    @Test
    fun `one report the server does not like does not hold up the others`() = runBlocking {
        service.isOffline = true
        listOf(3L, 2L, 1L).forEach { phone.queue.report(revoked(it), hasPartner = true, now) }
        service.isOffline = false
        service.nextError = PartnerError.Server
        phone.queue.flush(hasPartner = true, now)
        assertEquals(listOf(revoked(2), revoked(1)), service.tamperEvents)
        assertEquals(listOf(revoked(3)), phone.waiting)
    }

    @Test
    fun `a limit keeps everything in order`() = runBlocking {
        service.nextError = PartnerError.RateLimited(now)
        phone.queue.report(revoked(1), hasPartner = true, now)
        assertEquals(listOf(revoked(1)), phone.waiting)
    }

    @Test
    fun `unpairing ends the reports that still wait`() = runBlocking {
        service.isOffline = true
        phone.queue.report(revoked(1), hasPartner = true, now)
        phone.queue.clear()
        service.isOffline = false
        phone.queue.flush(hasPartner = true, now)
        assertTrue(service.tamperEvents.isEmpty())
    }

    @Test
    fun `a report whose answer was lost reaches the server once`() = runBlocking {
        phone.store.update { it.copy(partnerConsent = PartnerKindConsent().agree(setOf(ModuleKind.GAMBLING))) }
        service.losesTamperAnswers = true
        phone.queue.report(weakened, hasPartner = true, now)
        assertEquals(listOf(weakened), phone.waiting)
        // Also in the next process.
        val restarted = Phone()
        restarted.store.load()
        repeat(3) { restarted.queue.flush(hasPartner = true, now) }
        assertEquals(listOf(weakened), service.tamperEvents)
        assertTrue(restarted.waiting.isEmpty())
        assertTrue(restarted.store.snapshot!!.tamperTried.isEmpty())
    }

    @Test
    fun `a report that was tried and did not arrive is sent again`() = runBlocking {
        service.nextError = PartnerError.Offline
        phone.queue.report(revoked(5), hasPartner = true, now)
        assertTrue(service.tamperEvents.isEmpty())
        // As long as the server cannot say, nothing goes out.
        service.nextError = PartnerError.Offline
        phone.queue.flush(hasPartner = true, now)
        assertTrue(service.tamperEvents.isEmpty())
        phone.queue.flush(hasPartner = true, now)
        assertEquals(listOf(revoked(5)), service.tamperEvents)
        assertTrue(phone.waiting.isEmpty())
    }

    // PA-8

    @Test
    fun `without a yes the kind goes out only after the server has confirmed that it hides it`() = runBlocking {
        account.isOffline = true
        phone.queue.report(weakened, hasPartner = true, now)
        phone.queue.report(revoked(0), hasPartner = true, now)
        assertEquals("protection off names no kind", listOf(revoked(0)), service.tamperEvents)
        assertEquals(listOf(weakened), phone.waiting)
        // Noted before anything was sent.
        assertEquals(setOf(ModuleKind.GAMBLING), phone.store.snapshot?.partnerConsent?.unagreedSentKinds)
        assertNull(phone.store.snapshot?.partnerConsent?.storedView)

        account.isOffline = false
        phone.queue.flush(hasPartner = true, now)
        assertEquals(listOf(PartnerView.OVERALL), account.partnerViews)
        assertEquals(weakened, service.tamperEvents.last())
        // Confirmed once per process.
        phone.queue.report(weakened, hasPartner = true, now)
        assertEquals(1, account.partnerViews.size)
        Phone().run {
            store.load()
            queue.report(weakened, hasPartner = true, now)
        }
        assertEquals(2, account.partnerViews.size)
    }

    @Test
    fun `with a yes for this kind the view stays open`() = runBlocking {
        phone.store.update { it.copy(partnerConsent = PartnerKindConsent().agree(setOf(ModuleKind.GAMBLING))) }
        phone.queue.report(weakened, hasPartner = true, now)
        assertEquals(listOf(weakened), service.tamperEvents)
        assertTrue(account.partnerViews.isEmpty())
    }

    @Test
    fun `a yes for other kinds closes the view first`() = runBlocking {
        phone.store.update { it.copy(partnerConsent = PartnerKindConsent().agree(setOf(ModuleKind.SOCIAL))) }
        assertTrue(phone.gate.mayName(setOf(ModuleKind.GAMBLING)))
        assertEquals(listOf(PartnerView.OVERALL), account.partnerViews)
        // From now on the per-module view would show a kind nobody agreed to.
        assertFalse(phone.store.snapshot!!.partnerConsent.covers(setOf(ModuleKind.SOCIAL)))
        phone.gate.forget()
        account.isOffline = true
        assertFalse(phone.gate.mayName(setOf(ModuleKind.GAMBLING)))
    }
}
