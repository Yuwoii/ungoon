package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.privacy.PartnerKindConsent
import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.account.AccountService
import ch.phish.ungoon.data.account.SignInMethod
import ch.phish.ungoon.data.fake.FakeAccountService
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerSharing
import ch.phish.ungoon.data.state.DeviceStateStore
import ch.phish.ungoon.data.success
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

/** PA-8: the server's view and the kinds that go out never get in each other's way. */
class PartnerKindGateTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val fake = FakeAccountService(Account("Sam", SignInMethod.GOOGLE, needsName = false))

    /** The next write waits here on its way to the server. */
    private var hold: CompletableDeferred<Unit>? = null
    private var isAnswerLost = false
    private val arrived = CompletableDeferred<PartnerView>()
    private val account = object : AccountService by fake {
        override suspend fun setPartnerView(view: PartnerView): Outcome<Unit, PartnerError> {
            hold?.let {
                hold = null
                arrived.complete(view)
                it.await()
            }
            val answer = fake.setPartnerView(view)
            return if (isAnswerLost) Outcome.Refused(PartnerError.Offline) else answer
        }
    }
    private val store by lazy { DeviceStateStore(folder.root.toPath().resolve("state.json")) }
    private var outdated = 0
    private val gate by lazy { PartnerKindGate(store, account) { outdated += 1 } }
    private val consent get() = store.snapshot!!.partnerConsent

    private suspend fun start(vararg slots: ModuleSlot, change: (PartnerKindConsent) -> PartnerKindConsent) {
        store.update { it.copy(modules = slots.map(::Module), partnerConsent = change(it.partnerConsent)) }
    }

    private suspend fun answer(change: (PartnerKindConsent) -> PartnerKindConsent) =
        store.update { it.copy(partnerConsent = change(it.partnerConsent)) }

    @Test
    fun `a yes opens the view once, a no closes it`() = runBlocking {
        start(ModuleSlot.SOCIAL) { it.agree(setOf(ModuleKind.SOCIAL)) }
        repeat(2) { gate.storeView().success() }
        assertEquals(listOf(PartnerView.PER_MODULE), fake.partnerViews)
        assertEquals(PartnerView.PER_MODULE, consent.storedView)
        answer { it.refuse() }
        repeat(2) { gate.storeView().success() }
        assertEquals(listOf(PartnerView.PER_MODULE, PartnerView.OVERALL), fake.partnerViews)
    }

    @Test
    fun `a new kind waits for a view being opened and closes it first`() = runBlocking {
        start(ModuleSlot.SOCIAL) { it.agree(setOf(ModuleKind.SOCIAL)) }
        val release = CompletableDeferred<Unit>().also { hold = it }
        val opening = async { gate.storeView() }
        assertEquals(PartnerView.PER_MODULE, withTimeout(5_000) { arrived.await() })
        val naming = async { gate.mayName(setOf(ModuleKind.PORN)) }
        release.complete(Unit)
        opening.await()
        assertTrue(naming.await())
        assertEquals(PartnerView.OVERALL, fake.sharing.view)
        assertEquals(listOf(PartnerView.PER_MODULE, PartnerView.OVERALL), fake.partnerViews)
        // And the yes for social alone does not open it again over the new kind.
        gate.storeView().success()
        assertEquals(PartnerView.OVERALL, fake.sharing.view)
    }

    @Test
    fun `an opening that failed takes the confirmation away`() = runBlocking {
        start(ModuleSlot.SOCIAL) { it.refuse() }
        assertTrue(gate.mayName(setOf(ModuleKind.SOCIAL)))
        answer { it.agree(setOf(ModuleKind.SOCIAL)) }
        isAnswerLost = true
        assertEquals(Outcome.Refused(PartnerError.Offline), gate.storeView())
        // It arrived all the same.
        assertEquals(PartnerView.PER_MODULE, fake.sharing.view)
        assertNull(consent.storedView)
        assertFalse(gate.mayName(setOf(ModuleKind.PORN)))
        isAnswerLost = false
        assertTrue(gate.mayName(setOf(ModuleKind.PORN)))
        assertEquals(PartnerView.OVERALL, fake.sharing.view)
    }

    @Test
    fun `a no during the opening is written after it`() = runBlocking {
        start(ModuleSlot.SOCIAL) { it.agree(setOf(ModuleKind.SOCIAL)) }
        val release = CompletableDeferred<Unit>().also { hold = it }
        val opening = async { gate.storeView() }
        withTimeout(5_000) { arrived.await() }
        answer { it.refuse() }
        release.complete(Unit)
        opening.await().success()
        assertEquals(PartnerView.OVERALL, fake.sharing.view)
        assertEquals(PartnerView.OVERALL, consent.storedView)
    }

    @Test
    fun `a yes does not open kinds the server has from before`() = runBlocking {
        fake.sharing = PartnerSharing(PartnerView.OVERALL, earlierKinds = setOf(ModuleKind.GAMBLING))
        start(ModuleSlot.SOCIAL) { it.agree(setOf(ModuleKind.SOCIAL)) }
        gate.storeView().success()
        assertEquals(listOf(PartnerView.OVERALL), fake.partnerViews)
        assertEquals("the question can name it", setOf(ModuleKind.GAMBLING), consent.newKinds(emptySet()))
    }

    @Test
    fun `old module states in the way are published again first`() = runBlocking {
        fake.sharing = PartnerSharing(PartnerView.OVERALL, publishedKinds = setOf(ModuleKind.GAMBLING))
        start(ModuleSlot.SOCIAL) { it.agree(setOf(ModuleKind.SOCIAL)) }
        assertEquals(Outcome.Refused(PartnerError.Server), gate.storeView())
        assertEquals(1, outdated)
        assertTrue(fake.partnerViews.isEmpty())
        fake.sharing = PartnerSharing(PartnerView.OVERALL, publishedKinds = setOf(ModuleKind.SOCIAL))
        gate.storeView().success()
        assertEquals(listOf(PartnerView.PER_MODULE), fake.partnerViews)
    }

    @Test
    fun `a confirmation from before signing out does not count afterwards`() = runBlocking {
        start(ModuleSlot.SOCIAL) { it }
        val release = CompletableDeferred<Unit>().also { hold = it }
        val naming = async { gate.mayName(setOf(ModuleKind.SOCIAL)) }
        withTimeout(5_000) { arrived.await() }
        gate.forget()
        release.complete(Unit)
        assertFalse(naming.await())
        assertTrue(gate.mayName(setOf(ModuleKind.SOCIAL)))
        assertEquals(2, fake.partnerViews.size)
    }

    @Test
    fun `offline nothing is confirmed`() = runBlocking {
        start(ModuleSlot.SOCIAL) { it.refuse() }
        fake.isOffline = true
        assertEquals(Outcome.Refused(PartnerError.Offline), gate.storeView())
        assertFalse(gate.mayName(setOf(ModuleKind.SOCIAL)))
        fake.isOffline = false
        gate.storeView().success()
        assertTrue(gate.mayName(setOf(ModuleKind.SOCIAL)))
    }

    /** The wiring `:app` uses: the kinds are taken from the value that goes out. */
    @Test
    fun `a module added while the server answers goes out only once its kind is noted`() = runBlocking {
        val publisher = ChangePublisher<Set<ModuleKind>>()
        start(ModuleSlot.SOCIAL) { it }
        var kinds = setOf(ModuleKind.SOCIAL)
        val sent = mutableListOf<Set<ModuleKind>>()
        suspend fun publish() = publisher.publishIfNeeded({ gate.mayName(it) }, { kinds }) {
            assertTrue("noted first", consent.unagreedSentKinds.containsAll(it))
            sent += it
            Outcome.ok
        }
        val release = CompletableDeferred<Unit>().also { hold = it }
        val first = async { publish() }
        withTimeout(5_000) { arrived.await() }
        kinds = kinds + ModuleKind.PORN
        publish()
        release.complete(Unit)
        first.await()
        assertEquals(listOf(setOf(ModuleKind.SOCIAL), kinds), sent)
    }

    @Test
    fun `a no says why`() = runBlocking {
        start(ModuleSlot.PORN) { it.refuse() }
        val kinds = setOf(ModuleKind.PORN)
        fake.nextError = PartnerError.Server
        assertEquals(PartnerError.Server, gate.clear(kinds).errorOrNull)
        fake.isOffline = true
        assertEquals(PartnerError.Offline, gate.clear(kinds).errorOrNull)
        fake.isOffline = false
        gate.clear(kinds).success()
        assertTrue(gate.mayName(kinds))
    }
}
