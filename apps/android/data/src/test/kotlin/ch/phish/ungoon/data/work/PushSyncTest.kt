package ch.phish.ungoon.data.work

import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.account.PushAddress
import ch.phish.ungoon.data.account.SignInMethod
import ch.phish.ungoon.data.fake.FakeAccountService
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.state.DeviceStateStore
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import kotlin.io.path.readText

class PushSyncTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val account = FakeAccountService(Account("Sam", SignInMethod.GOOGLE, needsName = false))
    private val path by lazy { folder.root.toPath().resolve("state.json") }
    private val store by lazy { DeviceStateStore(path) }
    private var address: PushAddress? = PushAddress("installation-id-0001", PushAddress.Kind.INSTALLATION_ID)
    private var requests = 0
    private val ready = PushSituation(isSignedIn = true, isNotificationAllowed = true, hasRelationship = true)

    private fun newProcess() = PushSync(store, account) {
        requests += 1
        address
    }

    @Test
    fun `an address goes out only for somebody signed in, allowed and connected`() = runBlocking {
        val sync = newProcess()
        val notYet = listOf(
            ready.copy(isSignedIn = false), ready.copy(isNotificationAllowed = false),
            ready.copy(hasRelationship = false), ready.copy(hasRelationship = null),
        )
        notYet.forEach { sync.sync(it) }
        assertEquals(0, requests)
        assertTrue(account.calls.isEmpty())
        sync.sync(ready)
        assertEquals(1, requests)
        val sent = account.pushRegistrations.values.single()
        assertEquals(address, sent.address)
        assertEquals(store.snapshot?.deviceId, sent.deviceId)
    }

    @Test
    fun `once per process, again when it changed`() = runBlocking {
        val sync = newProcess()
        repeat(3) { sync.sync(ready) }
        assertEquals(listOf("registerPush"), account.calls)
        newProcess().sync(ready)
        assertEquals(2, account.calls.size)
        val next = PushAddress("installation-id-0002", PushAddress.Kind.INSTALLATION_ID)
        sync.receive(next)
        sync.sync(ready)
        assertEquals(next, account.pushRegistrations.values.single().address)
    }

    @Test
    fun `the address itself is not stored`() = runBlocking {
        newProcess().sync(ready)
        assertEquals(64, store.snapshot?.pushMarker?.length)
        assertFalse(path.readText().contains("installation-id"))
    }

    @Test
    fun `failures are tried again`() = runBlocking {
        val sync = newProcess()
        val real = address
        address = null
        sync.sync(ready)
        address = real
        account.nextError = PartnerError.Offline
        sync.sync(ready)
        assertNull(store.snapshot?.pushMarker)
        sync.sync(ready)
        assertNotNull(store.snapshot?.pushMarker)
    }

    @Test
    fun `without anybody to hear from the address goes away`() = runBlocking {
        val sync = newProcess()
        sync.sync(ready)
        account.isOffline = true
        sync.sync(ready.copy(hasRelationship = false))
        assertNotNull(store.snapshot?.pushMarker)
        account.isOffline = false
        repeat(2) { sync.sync(ready.copy(hasRelationship = false)) }
        assertTrue(account.pushRegistrations.isEmpty())
        assertNull(store.snapshot?.pushMarker)
        assertEquals(2, account.calls.count { it == "unregisterPush" })
        sync.sync(ready)
        assertEquals(1, account.pushRegistrations.size)
    }

    @Test
    fun `the address moves with the account`() = runBlocking {
        val sync = newProcess()
        sync.sync(ready)
        sync.willSignOut()
        assertTrue(account.pushRegistrations.isEmpty())
        assertNull(store.snapshot?.pushMarker)
        val device = store.snapshot?.deviceId
        sync.signedIn()
        sync.sync(ready)
        assertEquals(listOf(device), account.claimedDevices)
        assertEquals(setOf(device), account.pushRegistrations.keys)
        assertEquals(listOf("registerPush", "unregisterPush", "claimDevice", "registerPush"), account.calls)
    }

    @Test
    fun `an address the server would refuse is not used`() = runBlocking {
        address = PushAddress("short", PushAddress.Kind.INSTALLATION_ID)
        newProcess().sync(ready)
        assertTrue(account.calls.isEmpty())
    }
}
