package ch.phish.ungoon.data

import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.account.LiveAccountService
import ch.phish.ungoon.data.account.PushAddress
import ch.phish.ungoon.data.account.PushRegistration
import ch.phish.ungoon.data.net.BackendConfig
import ch.phish.ungoon.data.net.HttpAnswer
import ch.phish.ungoon.data.net.InMemorySessionStore
import ch.phish.ungoon.data.net.SessionLoad
import ch.phish.ungoon.data.partner.Invite
import ch.phish.ungoon.data.partner.LivePartnerService
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.squad.LiveSquadService
import ch.phish.ungoon.data.squad.SquadInvite
import ch.phish.ungoon.data.state.CommitReason
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.data.state.OwnSite
import ch.phish.ungoon.data.state.PrivateJournal
import ch.phish.ungoon.data.work.PushAction
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.PrintStream

/** What ends up in a log line or a crash text by accident must not hold a secret or a person's data. */
class RedactionTest {
    @get:Rule
    val backend = TestBackend()

    private val secrets = listOf(
        "access-1", "refresh-1", "access-2", "refresh-2", TestBackend.PUBLISHABLE_KEY, "Robin", "Q4ZK8M2T",
        "push-address-0123456789", "my why", "example.org", "com.example.app",
    )

    private fun assertClean(value: Any?) {
        val text = value.toString()
        secrets.forEach { assertFalse("${value?.javaClass?.simpleName} shows \"$it\"", text.contains(it)) }
    }

    @Test
    fun `sessions, clients, services and errors show nothing`() {
        val session = backend.session()
        val client = backend.client()
        val address = PushAddress("push-address-0123456789", PushAddress.Kind.INSTALLATION_ID)
        listOf(
            session, listOf(session), Outcome.Success(session), SessionLoad.Loaded(session),
            InMemorySessionStore(session), BackendConfig("https://example.org", TestBackend.PUBLISHABLE_KEY),
            client, LiveAccountService(client) { backend.now },
            LivePartnerService(client, "example.org") { backend.now },
            LiveSquadService(client) { backend.now }, HttpAnswer(200, TestBackend.tokens(1)),
            PartnerError.AlreadyPaired("Robin"), Outcome.Refused(PartnerError.AlreadyPaired("Robin")),
            Invite("Q4ZK8M2T", "https://example.org/i/Q4ZK8M2T", backend.now), SquadInvite("Q4ZK8M2T", backend.now),
            address, PushAction.Upload(PushRegistration(Fixture.me, address)),
        ).forEach(::assertClean)
    }

    @Test
    fun `stored state shows counts only`() {
        val journal = PrivateJournal(
            whyNote = "my why", commitReasons = listOf(CommitReason(ModuleSlot.SOCIAL, "my why", backend.now)),
        )
        val snapshot = DeviceSnapshot(journal = journal, ownSites = listOf(OwnSite("example.org", ModuleSlot.SOCIAL)))
        listOf(snapshot, journal, journal.commitReasons, snapshot.ownSites).forEach(::assertClean)
    }

    @Test
    fun `nothing is printed, also when things go wrong`() = runBlocking {
        val printed = ByteArrayOutputStream()
        val (out, err) = System.out to System.err
        try {
            System.setOut(PrintStream(printed, true))
            System.setErr(PrintStream(printed, true))
            backend.on(TOKEN, 200, TestBackend.tokens(2))
            backend.on("$RPC/partner_overview", 401, "Robin access-1")
            backend.on("$RPC/partner_overview", 200, "Robin is not JSON")
            LivePartnerService(backend.client(), "example.org") { backend.now }.friends()
        } finally {
            System.setOut(out)
            System.setErr(err)
        }
        assertClean(printed)
    }

    @Test
    fun `no source file of this module logs`() {
        val sources = File("src/main/kotlin").walk().filter { it.extension == "kt" }.toList()
        assertFalse(sources.isEmpty())
        val logging = Regex("""\bprintln\(|\bprint\(|\bLog\.|Logger|HttpLoggingInterceptor|printStackTrace""")
        sources.forEach { assertFalse(it.name, logging.containsMatchIn(it.readText())) }
    }
}
