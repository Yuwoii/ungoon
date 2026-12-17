package ch.phish.ungoon.data.account

import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.FUNCTIONS
import ch.phish.ungoon.data.Fixture
import ch.phish.ungoon.data.GET
import ch.phish.ungoon.data.LOGOUT
import ch.phish.ungoon.data.RPC
import ch.phish.ungoon.data.TOKEN
import ch.phish.ungoon.data.TestBackend
import ch.phish.ungoon.data.net.InMemorySessionStore
import ch.phish.ungoon.data.net.Session
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerSharing
import ch.phish.ungoon.data.success
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.UUID

class LiveAccountServiceTest {
    @get:Rule
    val backend = TestBackend()

    private val profiles = "$GET/profiles"
    private val create = "POST /rest/v1/profiles"
    private val patch = "PATCH /rest/v1/profiles"
    private val pairing = "$FUNCTIONS/pairing"
    private val device = UUID.fromString("11111111-2222-4333-8444-555555555555")

    private fun service(sessions: InMemorySessionStore = InMemorySessionStore(backend.session())) =
        LiveAccountService(backend.client(sessions)) { backend.now }

    private fun refused(error: PartnerError) = Outcome.Refused(error)

    @Test
    fun `the account is nobody, or a name read once`() = runBlocking {
        assertNull(service(InMemorySessionStore()).currentAccount().success())
        backend.onFixture(profiles, "profile")
        val service = service()
        repeat(2) {
            val account = Account("Sam", SignInMethod.GOOGLE, needsName = false)
            assertEquals(account, service.currentAccount().success())
        }
        assertEquals(mapOf("select" to "id,display_name", "id" to "eq.${Fixture.me}"), backend.calls.single().query)
    }

    @Test
    fun `offline the account is there, without pretending that the name is missing`() = runBlocking {
        val client = backend.client(baseUrl = "http://127.0.0.1:1/")
        val account = LiveAccountService(client) { backend.now }.currentAccount().success()
        assertEquals(Account(null, SignInMethod.GOOGLE, needsName = false), account)
    }

    @Test
    fun `a first sign-in asks for a name, a later one does not`() = runBlocking {
        backend.on(TOKEN, 200, TestBackend.tokens(1))
        backend.on(profiles, 200, "[]")
        backend.onFixture(profiles, "profile")
        backend.on(LOGOUT, 204)
        val service = service(InMemorySessionStore())
        assertTrue(service.signInWithGoogle("t", "n").success().needsName)
        service.signOut()
        assertEquals("Sam", service.signInWithGoogle("t", "n").success().displayName)
    }

    @Test
    fun `the profile is created with the name and the discreet choice`() = runBlocking {
        backend.on(profiles, 200, "[]")
        backend.on(create, 201)
        val service = service()
        service.setDiscreetNotifications(true).success()
        assertTrue(backend.calls(patch).isEmpty())
        assertFalse(service.setDisplayName("Sam").success().needsName)
        assertEquals(
            """{"discreet_notifications":true,"display_name":"Sam","id":"${Fixture.me}"}""",
            backend.calls(create).single().body,
        )
    }

    @Test
    fun `an existing profile is changed, also one made meanwhile`() = runBlocking {
        backend.on(profiles, 200, "[]")
        backend.on(create, 409, """{"code":"23505","message":"duplicate key"}""")
        backend.on(patch, 204)
        val service = service()
        service.setDisplayName("Sam").success()
        service.setDisplayName("Robin").success()
        service.setDiscreetNotifications(false).success()
        assertEquals(
            listOf(
                """{"display_name":"Sam"}""",
                """{"display_name":"Robin"}""",
                """{"discreet_notifications":false}""",
            ),
            backend.calls(patch).map { it.body },
        )
        assertEquals("eq.${Fixture.me}", backend.calls(patch).first().query["id"])
        assertEquals(1, backend.calls(create).size)
    }

    @Test
    fun `names the server would refuse`() = runBlocking {
        val service = service()
        for (name in listOf("", "  ", "x".repeat(31), "two\nlines")) {
            assertEquals(refused(PartnerError.NameNotAllowed), service.setDisplayName(name))
        }
        assertTrue(backend.calls.isEmpty())
        backend.onFixture(profiles, "profile")
        backend.on(patch, 400, """{"message":"UG_NAME_NOT_ALLOWED"}""")
        assertEquals(refused(PartnerError.NameNotAllowed), service.setDisplayName("Admin"))
    }

    @Test
    fun `the partner view needs a profile to open, none to close`() = runBlocking {
        backend.on(profiles, 200, "[]")
        val without = service()
        without.setPartnerView(PartnerView.OVERALL).success()
        assertEquals(refused(PartnerError.Server), without.setPartnerView(PartnerView.PER_MODULE))
        assertTrue(backend.calls(patch).isEmpty())

        backend.reset()
        backend.onFixture(profiles, "profile")
        backend.on(patch, 204)
        service().setPartnerView(PartnerView.PER_MODULE).success()
        assertEquals("""{"partner_view":"per_module"}""", backend.calls(patch).single().body)
    }

    @Test
    fun `my own sharing as the server has it`() = runBlocking {
        val route = "$RPC/my_partner_sharing"
        backend.on(
            route, 200,
            """[{"partner_view":"per_module","published_kinds":["social","custom"],"earlier_kinds":["porn"]}]""",
        )
        backend.on(route, 200, "[]")
        backend.on(
            route, 200, """[{"partner_view":"overall","published_kinds":["something_new"],"earlier_kinds":[]}]""",
        )
        val service = service()
        assertEquals(
            PartnerSharing(
                PartnerView.PER_MODULE, setOf(ModuleKind.SOCIAL, ModuleKind.CUSTOM), setOf(ModuleKind.PORN),
            ),
            service.partnerSharing().success(),
        )
        assertEquals(PartnerSharing(PartnerView.OVERALL), service.partnerSharing().success())
        assertEquals(refused(PartnerError.Server), service.partnerSharing())
    }

    @Test
    fun `the export is handed over as it is`() = runBlocking {
        backend.on("$RPC/export_my_data", 200, """{"profile":{"display_name":"Sam"}}""")
        assertEquals("""{"profile":{"display_name":"Sam"}}""", service().exportData().success())
    }

    @Test
    fun `deleting ends every pairing first, then the account, then the session`() = runBlocking {
        backend.on("$GET/partnerships", 200, """[{"id":"${Fixture.pairing}"},{"id":"$device"}]""")
        backend.on(pairing, 404, """{"error":"not_found"}""")
        backend.on(pairing, 200, """{"ok":true}""")
        backend.on("$RPC/delete_my_account", 204)
        backend.on(LOGOUT, 403)
        val sessions = InMemorySessionStore(backend.session())
        assertEquals(AppleSignIn.NOT_USED, service(sessions).deleteAccount().success())
        assertEquals(
            listOf("$GET/partnerships", pairing, pairing, "$RPC/delete_my_account", LOGOUT),
            backend.calls.map { it.route },
        )
        // Both roles: no filter by requester.
        assertNull(backend.calls.first().query["requester_id"])
        assertNull(sessions.session)
    }

    @Test
    fun `a failure before the end deletes nothing and keeps the session`() = runBlocking {
        backend.on("$GET/partnerships", 200, """[{"id":"${Fixture.pairing}"}]""")
        backend.on(pairing, 500)
        val sessions = InMemorySessionStore(backend.session())
        assertEquals(refused(PartnerError.Server), service(sessions).deleteAccount())
        assertTrue(backend.calls("$RPC/delete_my_account").isEmpty())
        assertNotNull(sessions.session)
    }

    @Test
    fun `an account that also uses Apple gets the hint`() = runBlocking {
        backend.on("$GET/partnerships", 200, "[]")
        backend.on("$RPC/delete_my_account", 204)
        backend.on(LOGOUT, 204)
        val session = Session("a", "r", Fixture.me, backend.now, 3600, setOf("google", "apple"))
        assertEquals(
            AppleSignIn.REMOVE_BY_HAND, service(InMemorySessionStore(session)).deleteAccount().success(),
        )
    }

    @Test
    fun `the push address of this installation`() = runBlocking {
        listOf("register_android_push", "claim_device", "unregister_device_token")
            .forEach { backend.on("$RPC/$it", 204) }
        val service = service()
        val address = PushAddress("fid_0123456789ABCDEF", PushAddress.Kind.INSTALLATION_ID)
        service.registerPush(PushRegistration(device, address)).success()
        service.registerPush(PushRegistration(device, address.copy(kind = PushAddress.Kind.TOKEN))).success()
        service.claimDevice(device).success()
        service.unregisterPush(device).success()
        assertEquals(
            listOf(
                """{"p_address":"fid_0123456789ABCDEF","p_address_kind":"fid","p_device_id":"$device"}""",
                """{"p_address":"fid_0123456789ABCDEF","p_address_kind":"fcm_token","p_device_id":"$device"}""",
                """{"p_device_id":"$device"}""",
                """{"p_device_id":"$device"}""",
            ),
            backend.calls.map { it.body },
        )
        for (value in listOf("short", "x".repeat(513), "has a space 0123456789")) {
            val wrong = PushRegistration(device, address.copy(value = value))
            assertEquals(refused(PartnerError.Server), service.registerPush(wrong))
        }
        assertEquals(4, backend.calls.size)
    }
}
