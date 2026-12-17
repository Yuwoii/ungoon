package ch.phish.ungoon.data.net

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.Fixture
import ch.phish.ungoon.data.GET
import ch.phish.ungoon.data.LOGOUT
import ch.phish.ungoon.data.RPC
import ch.phish.ungoon.data.TOKEN
import ch.phish.ungoon.data.TestBackend
import ch.phish.ungoon.data.success
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import mockwebserver3.MockResponse
import mockwebserver3.SocketEffect
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.io.IOException
import java.io.OutputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.time.Duration
import java.time.Instant
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

class SupabaseClientTest {
    @get:Rule
    val backend = TestBackend()

    private val route = "$RPC/ping"
    private val expired = Duration.ofHours(2)
    private val refusal = Outcome.Refused(TransportError.NOT_SIGNED_IN)

    private suspend fun SupabaseClient.ping() = rpc("ping", "{}")

    // Requests

    @Test
    fun `a call carries the key, the user's token and the body as given`() = runBlocking {
        backend.on(route, 200, "[]")
        assertEquals("[]", backend.client().rpc("ping", """{"p_id":"x"}""").success().body)
        val call = backend.calls.single()
        assertEquals("""{"p_id":"x"}""", call.body)
        assertEquals(TestBackend.PUBLISHABLE_KEY, call.headers["apikey"])
        assertEquals("Bearer access-1", call.headers["authorization"])
        assertEquals("application/json", call.headers["content-type"])
        assertEquals("application/json", call.headers["accept"])
    }

    @Test
    fun `table filters arrive unchanged`() = runBlocking {
        backend.on("$GET/partnerships", 200, "[]")
        val query = listOf(QueryParam("status", "in.(pending,active)"), QueryParam("order", "created_at.desc"))
        backend.client().table("GET", "partnerships", query).success()
        val sent = mapOf("status" to "in.(pending,active)", "order" to "created_at.desc")
        assertEquals(sent, backend.calls.single().query)
    }

    @Test
    fun `nothing is sent while nobody is signed in`() = runBlocking {
        val client = backend.client(InMemorySessionStore())
        assertEquals(refusal, client.ping())
        assertEquals(refusal, client.currentUser())
        assertEquals(AuthState.SignedOut(byServer = false), client.authState.value)
        assertTrue(backend.calls.isEmpty())
    }

    @Test
    fun `a redirect is not followed, so the token stays with this server`() = runBlocking {
        backend.on(route) { MockResponse.Builder().code(302).addHeader("Location", "${backend.url}other").build() }
        assertEquals(302, backend.client().ping().success().status)
        assertEquals(1, backend.calls.size)
    }

    // Errors

    @Test
    fun `a closed port and a lost connection are offline`() = runBlocking {
        backend.on(route) { MockResponse.Builder().onResponseStart(SocketEffect.CloseSocket()).build() }
        assertEquals(Outcome.Refused(TransportError.OFFLINE), backend.client().ping())
        val closed = backend.client(baseUrl = "http://127.0.0.1:1/")
        assertEquals(Outcome.Refused(TransportError.OFFLINE), closed.ping())
        val unknownHost = backend.client(baseUrl = "https://backend.invalid/")
        assertEquals(Outcome.Refused(TransportError.OFFLINE), unknownHost.ping())
    }

    @Test
    fun `a request whose connection was lost is not sent a second time`() = runBlocking {
        backend.on(route) { MockResponse.Builder().onResponseStart(SocketEffect.CloseSocket()).build() }
        backend.client().ping()
        assertEquals(1, backend.calls.size)
    }

    @Test
    fun `no answer in time is offline`() = runBlocking {
        backend.on(route) { MockResponse.Builder().onResponseStart(SocketEffect.Stall).build() }
        val short = Duration.ofMillis(200)
        assertEquals(
            Outcome.Refused(TransportError.OFFLINE),
            backend.client(timeouts = Timeouts(short, short, short)).ping(),
        )
    }

    @Test
    fun `a broken secure connection is a failure, never offline`() = runBlocking {
        // Answers the TLS hello in plain text and then waits: closing early could reset the connection, which is "offline".
        ServerSocket(0, 5, InetAddress.getLoopbackAddress()).use { server ->
            thread(isDaemon = true) { while (answerInPlainText(server)) { /* next try of the client */ } }
            val secure = backend.client(baseUrl = "https://127.0.0.1:${server.localPort}")
            assertEquals(Outcome.Refused(TransportError.FAILED), secure.ping())
        }
    }

    /** False when the server socket is closed. */
    private fun answerInPlainText(server: ServerSocket): Boolean = try {
        server.accept().use { socket ->
            socket.getInputStream().read(ByteArray(16_384))
            socket.getOutputStream().write("HTTP/1.1 400 Bad Request\r\n\r\n".toByteArray())
            socket.getInputStream().copyTo(OutputStream.nullOutputStream())
        }
        true
    } catch (_: IOException) {
        !server.isClosed
    }

    @Test
    fun `only a server on this computer may be reached without encryption`() {
        assertThrows(IllegalArgumentException::class.java) { BackendConfig("http://example.com", "k") }
        assertThrows(IllegalArgumentException::class.java) { BackendConfig("nonsense", "k") }
        assertFalse(BackendConfig("https://example.com", "k").isLocalStack)
        assertTrue(BackendConfig("http://10.0.2.2:54321", "k").isLocalStack)
    }

    // Sign-in

    @Test
    fun `Google sign-in sends the raw nonce and keeps the session`() = runBlocking {
        backend.on(TOKEN, 200, TestBackend.tokens(7))
        val sessions = InMemorySessionStore()
        val client = backend.client(sessions)
        val user = client.signInWithGoogle("google.id.token", "raw-nonce").success()
        assertEquals(Fixture.me, user.userId)
        assertEquals(setOf("google"), user.providers)
        val call = backend.calls.single()
        assertEquals("""{"id_token":"google.id.token","nonce":"raw-nonce","provider":"google"}""", call.body)
        assertEquals("id_token", call.query["grant_type"])
        assertEquals(TestBackend.PUBLISHABLE_KEY, call.headers["apikey"])
        // The publishable key is no user token.
        assertNull(call.headers["authorization"])
        assertEquals("access-7", sessions.session?.accessToken)
        assertEquals(AuthState.SignedIn(user), client.authState.value)
    }

    @Test
    fun `a failed sign-in says why and stores nothing`() = runBlocking {
        val cases = listOf(
            429 to """{"error_code":"over_request_rate_limit"}""" to SignInError.TOO_MANY_TRIES,
            400 to """{"error_code":"bad_jwt"}""" to SignInError.FAILED,
            500 to "oops" to SignInError.FAILED,
            200 to """{"access_token":"only"}""" to SignInError.FAILED,
        )
        for ((answer, expected) in cases) {
            backend.reset()
            backend.on(TOKEN, answer.first, answer.second)
            val sessions = InMemorySessionStore()
            assertEquals(Outcome.Refused(expected), backend.client(sessions).signInWithGoogle("t", "n"))
            assertNull(sessions.session)
        }
        val offline = backend.client(InMemorySessionStore(), baseUrl = "http://127.0.0.1:1/")
        assertEquals(Outcome.Refused(SignInError.OFFLINE), offline.signInWithGoogle("t", "n"))
    }

    @Test
    fun `email codes work on the local stack`() = runBlocking {
        backend.on("POST /auth/v1/otp", 200, "{}")
        backend.on("POST /auth/v1/verify", 403, """{"error_code":"otp_expired"}""")
        backend.on("POST /auth/v1/verify", 200, TestBackend.tokens(1, provider = "email"))
        val client = backend.client(InMemorySessionStore())
        client.sendEmailCode("sam@example.com").success()
        assertEquals(
            Outcome.Refused(SignInError.CODE_REFUSED), client.signInWithEmailCode("sam@example.com", "000000"),
        )
        assertEquals(setOf("email"), client.signInWithEmailCode("sam@example.com", "123456").success().providers)
        assertEquals("""{"create_user":true,"email":"sam@example.com"}""", backend.calls.first().body)
        assertEquals(
            """{"email":"sam@example.com","token":"123456","type":"email"}""", backend.calls.last().body,
        )
    }

    @Test
    fun `email codes do not exist on the hosted backend`() = runBlocking {
        val hosted = backend.client(InMemorySessionStore(), baseUrl = "https://backend.invalid/")
        assertFalse(hosted.supportsEmailCode)
        assertEquals(Outcome.Refused(SignInError.FAILED), hosted.sendEmailCode("a@example.com"))
        assertEquals(Outcome.Refused(SignInError.FAILED), hosted.signInWithEmailCode("a@example.com", "1"))
    }

    // Refresh

    @Test
    fun `a 401 leads to one refresh and one more try`() = runBlocking {
        backend.on(route) { TestBackend.answer(if (it.headers["authorization"] == "Bearer access-2") 200 else 401) }
        backend.on(TOKEN, 200, TestBackend.tokens(2))
        val sessions = InMemorySessionStore(backend.session())
        assertEquals(200, backend.client(sessions).ping().success().status)
        assertEquals(listOf(route, TOKEN, route), backend.calls.map { it.route })
        assertEquals("""{"refresh_token":"refresh-1"}""", backend.calls(TOKEN).single().body)
        assertEquals("refresh_token", backend.calls(TOKEN).single().query["grant_type"])
        assertEquals("refresh-2", sessions.session?.refreshToken)
    }

    @Test
    fun `a second 401 is handed back, not tried for ever`() = runBlocking {
        backend.on(route, 401)
        backend.on(TOKEN, 200, TestBackend.tokens(2))
        assertEquals(401, backend.client().ping().success().status)
        assertEquals(2, backend.calls(route).size)
        assertEquals(1, backend.calls(TOKEN).size)
    }

    @Test
    fun `an old session is renewed before the call`() = runBlocking {
        backend.on(route, 200)
        backend.on(TOKEN, 200, TestBackend.tokens(2))
        val client = backend.client(InMemorySessionStore(backend.session(age = Duration.ofSeconds(3590))))
        client.ping().success()
        assertEquals(listOf(TOKEN, route), backend.calls.map { it.route })
        assertEquals("Bearer access-2", backend.calls(route).single().headers["authorization"])
    }

    @Test
    fun `many calls at once cause one refresh`() = runBlocking {
        backend.on(TOKEN) {
            Thread.sleep(150)
            TestBackend.answer(200, TestBackend.tokens(2))
        }
        backend.on(route) { TestBackend.answer(if (it.headers["authorization"] == "Bearer access-2") 200 else 401) }
        for (session in listOf(backend.session(), backend.session(age = expired))) {
            backend.calls.clear()
            val client = backend.client(InMemorySessionStore(session))
            val answers = List(12) { async(Dispatchers.IO) { client.ping() } }.awaitAll()
            assertTrue(answers.all { it.success().status == 200 })
            assertEquals(1, backend.calls(TOKEN).size)
        }
    }

    @Test
    fun `the new tokens are on the disk before they are used`() = runBlocking {
        val sessions = InMemorySessionStore(backend.session(age = expired))
        val storedAtCall = CompletableDeferred<String?>()
        backend.on(TOKEN, 200, TestBackend.tokens(2))
        backend.on(route) {
            storedAtCall.complete(sessions.session?.refreshToken)
            TestBackend.answer(200)
        }
        backend.client(sessions).ping().success()
        assertEquals("refresh-2", storedAtCall.await())
    }

    @Test
    fun `tokens that cannot be stored are not used`() = runBlocking {
        val sessions = object : SessionStore by InMemorySessionStore(backend.session(age = expired)) {
            override suspend fun save(session: Session) = false
        }
        backend.on(TOKEN, 200, TestBackend.tokens(2))
        assertEquals(Outcome.Refused(TransportError.FAILED), backend.client(sessions).ping())
        assertTrue(backend.calls(route).isEmpty())
    }

    @Test
    fun `a refresh token used twice ends the session`() = runBlocking {
        val answers = listOf(
            400 to """{"code":400,"error_code":"refresh_token_already_used","msg":"Invalid Refresh Token"}""",
            400 to """{"code":"refresh_token_not_found","message":"x"}""",
            400 to """{"error":"invalid_grant","error_description":"x"}""",
            403 to """{"error_code":"session_not_found"}""",
        )
        for ((status, body) in answers) {
            backend.reset()
            backend.on(TOKEN, status, body)
            val sessions = InMemorySessionStore(backend.session(age = expired))
            val client = backend.client(sessions)
            assertEquals(refusal, client.ping())
            assertNull(sessions.session)
            assertEquals(AuthState.SignedOut(byServer = true), client.authState.value)
            assertEquals(refusal, client.ping())
            assertEquals(1, backend.calls.size)
        }
    }

    @Test
    fun `no other failure costs anybody the session`() = runBlocking {
        val answers = listOf(
            500 to "", 503 to "<html>", 429 to """{"error_code":"over_request_rate_limit"}""",
            401 to """{"message":"Invalid API key"}""", 400 to "", 200 to "nonsense",
            200 to TestBackend.tokens(2, user = Fixture.friend),
        )
        for ((status, body) in answers) {
            backend.reset()
            backend.on(TOKEN, status, body)
            val sessions = InMemorySessionStore(backend.session(age = expired))
            assertEquals("$status", Outcome.Refused(TransportError.FAILED), backend.client(sessions).ping())
            assertEquals("refresh-1", sessions.session?.refreshToken)
        }
        val sessions = InMemorySessionStore(backend.session(age = expired))
        val offline = backend.client(sessions, baseUrl = "http://127.0.0.1:1/")
        assertEquals(Outcome.Refused(TransportError.OFFLINE), offline.ping())
        assertNotNull(sessions.session)
        // Still signed in, with no network at all.
        assertEquals(Fixture.me, offline.currentUser().success().userId)
    }

    @Test
    fun `a session that cannot be read now is not signed out`() = runBlocking {
        var isLocked = true
        val sessions = object : SessionStore by InMemorySessionStore(backend.session()) {
            override suspend fun load() =
                if (isLocked) SessionLoad.Unreadable else SessionLoad.Loaded(backend.session())
        }
        backend.on(route, 200)
        val client = backend.client(sessions)
        assertEquals(Outcome.Refused(TransportError.SESSION_UNREADABLE), client.ping())
        assertEquals(AuthState.Unknown, client.authState.value)
        isLocked = false
        assertEquals(200, client.ping().success().status)
    }

    // Sign-out

    @Test
    fun `signing out tells the server and forgets the session`() = runBlocking {
        backend.on(LOGOUT, 204)
        val sessions = InMemorySessionStore(backend.session())
        val client = backend.client(sessions)
        client.signOut()
        val call = backend.calls.single()
        assertEquals("local", call.query["scope"])
        assertEquals("Bearer access-1", call.headers["authorization"])
        assertNull(sessions.session)
        assertEquals(AuthState.SignedOut(byServer = false), client.authState.value)
    }

    @Test
    fun `signing out with an old session still ends it on the server`() = runBlocking {
        // What Supabase Auth 2.199 answers to an expired token; 401 in case that changes.
        val refusals = listOf(
            403 to """{"code":403,"error_code":"bad_jwt","msg":"invalid JWT: token is expired"}""",
            401 to "",
        )
        for ((status, body) in refusals) {
            backend.reset()
            backend.on(LOGOUT, status, body)
            backend.on(LOGOUT, 204)
            backend.on(TOKEN, 200, TestBackend.tokens(2))
            val sessions = InMemorySessionStore(backend.session(age = expired))
            assertTrue(backend.client(sessions).signOut())
            assertEquals("$status", "Bearer access-2", backend.calls(LOGOUT).last().headers["authorization"])
            assertNull(sessions.session)
        }
    }

    @Test
    fun `a session that has ended on the server already is not renewed to end it`() = runBlocking {
        backend.on(LOGOUT, 403, """{"code":403,"error_code":"session_not_found","msg":"gone"}""")
        assertTrue(backend.client().signOut())
        assertEquals(1, backend.calls.size)
    }

    @Test
    fun `a session that cannot be deleted is reported and tried again`() = runBlocking {
        var isStuck = true
        val inner = InMemorySessionStore(backend.session())
        val sessions = object : SessionStore by inner {
            override suspend fun clear() = !isStuck && inner.clear()
        }
        backend.on(LOGOUT, 204)
        val client = backend.client(sessions)
        assertFalse("it would be back after a restart", client.signOut())
        assertEquals(AuthState.SignedOut(byServer = false), client.authState.value)
        assertEquals(refusal, client.ping())
        assertFalse(client.signOut())
        assertNotNull(inner.session)
        isStuck = false
        // Any later call makes up for it.
        assertEquals(refusal, client.ping())
        assertNull(inner.session)
        assertTrue(client.signOut())
        assertEquals("the server heard it once", 1, backend.calls(LOGOUT).size)
    }

    @Test
    fun `a delete that is still due does not hit the next person's session`() = runBlocking {
        val inner = InMemorySessionStore(backend.session())
        var isStuck = true
        val sessions = object : SessionStore by inner {
            override suspend fun clear() = !isStuck && inner.clear()
        }
        backend.on(LOGOUT, 204)
        backend.on(TOKEN, 200, TestBackend.tokens(2))
        val client = backend.client(sessions)
        client.signOut()
        client.signInWithGoogle("t", "n").success()
        isStuck = false
        assertEquals(Fixture.me, client.currentUser().success().userId)
        assertEquals("refresh-2", inner.session?.refreshToken)
    }

    @Test
    fun `signing out works offline`() = runBlocking {
        val sessions = InMemorySessionStore(backend.session())
        val client = backend.client(sessions, baseUrl = "http://127.0.0.1:1/")
        client.signOut()
        assertNull(sessions.session)
        assertEquals(refusal, client.ping())
    }

    @Test
    fun `an answer that arrives after signing out belongs to nobody`() = runBlocking {
        val arrived = CountDownLatch(1)
        val release = CountDownLatch(1)
        backend.on(LOGOUT, 204)
        backend.on(route) {
            arrived.countDown()
            release.await(5, TimeUnit.SECONDS)
            TestBackend.answer(200, "private")
        }
        val client = backend.client()
        val call = async(Dispatchers.IO) { client.ping() }
        assertTrue(arrived.await(5, TimeUnit.SECONDS))
        client.signOut()
        release.countDown()
        assertEquals(refusal, call.await())
    }

    @Test
    fun `signing out does not wait for a refresh, whose result is thrown away`() = runBlocking {
        val arrived = CountDownLatch(1)
        val release = CountDownLatch(1)
        backend.on(LOGOUT, 204)
        backend.on(TOKEN) {
            arrived.countDown()
            release.await(5, TimeUnit.SECONDS)
            TestBackend.answer(200, TestBackend.tokens(2))
        }
        val sessions = InMemorySessionStore(backend.session(age = expired))
        val client = backend.client(sessions)
        val call = async(Dispatchers.IO) { client.ping() }
        assertTrue(arrived.await(5, TimeUnit.SECONDS))
        withTimeout(2_000) { client.signOut() }
        release.countDown()
        assertEquals(refusal, call.await())
        assertNull(sessions.session)
        assertTrue(backend.calls(route).isEmpty())
    }

    @Test
    fun `a request is never repeated with somebody else's session`() = runBlocking {
        val other = UUID.randomUUID()
        val client = backend.client()
        backend.on(LOGOUT, 204)
        backend.on(TOKEN, 200, TestBackend.tokens(9, user = other))
        backend.on(route) {
            runBlocking {
                client.signOut()
                client.signInWithGoogle("t", "n")
            }
            TestBackend.answer(401)
        }
        assertEquals(refusal, client.ping())
        assertEquals(1, backend.calls(route).size)
        assertEquals(other, client.currentUser().success().userId)
    }

    // Server time

    @Test
    fun `the server's date comes with the phone's monotonic clock`() = runBlocking {
        backend.on(route) {
            MockResponse.Builder().addHeader("Date", "Thu, 10 Dec 2026 09:00:07 GMT").build()
        }
        backend.client().ping()
        val sample = backend.serverTimes.single()
        assertEquals(Instant.parse("2026-12-10T09:00:07Z"), sample.time)
        assertEquals(Duration.ofHours(5), sample.uptime)
        assertEquals("boot-1", sample.bootId)
    }

    @Test
    fun `an answer from a cache tells no time`() = runBlocking {
        backend.on(route) {
            MockResponse.Builder().addHeader("Date", "Thu, 10 Dec 2026 09:00:07 GMT").addHeader("Age", "30").build()
        }
        backend.client().ping()
        assertTrue(backend.serverTimes.isEmpty())
    }

    // Stored text

    @Test
    fun `a session survives being stored, nonsense is no session`() {
        val session = backend.session()
        val read = Session.fromStoredText(session.toStoredText())
        assertEquals("refresh-1", read?.refreshToken)
        assertEquals(session.userId, read?.userId)
        assertEquals(session.obtainedAt, read?.obtainedAt)
        assertNull(Session.fromStoredText("{}"))
        assertNull(Session.fromStoredText("access-1"))
    }

    @Test
    fun `a clock moved back does not keep an old session alive`() {
        val session = backend.session()
        assertTrue(session.isFresh(backend.now))
        assertFalse(session.isFresh(backend.now - Duration.ofHours(3)))
        assertFalse(session.isFresh(backend.now + Duration.ofMinutes(59).plusSeconds(1)))
    }
}
