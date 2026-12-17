package ch.phish.ungoon.data

import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.DeviceClock
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.net.BackendConfig
import ch.phish.ungoon.data.net.InMemorySessionStore
import ch.phish.ungoon.data.net.ServerTimeSample
import ch.phish.ungoon.data.net.Session
import ch.phish.ungoon.data.net.SessionStore
import ch.phish.ungoon.data.net.SupabaseClient
import ch.phish.ungoon.data.net.Timeouts
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import mockwebserver3.Dispatcher
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.rules.ExternalResource
import java.io.File
import java.time.Duration
import java.time.Instant
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CopyOnWriteArraySet

/** One request as the server saw it. */
class Call(val route: String, val query: Map<String, String?>, val body: String, val headers: Map<String, String>) {
    val keys: Set<String> get() = if (body.isEmpty()) emptySet() else keysIn(Json.parseToJsonElement(body))

    private fun keysIn(json: JsonElement): Set<String> = when (json) {
        is JsonObject -> json.keys + json.values.flatMap(::keysIn)
        is JsonArray -> json.flatMap(::keysIn).toSet()
        else -> emptySet()
    }
}

/** A real HTTP server on this computer with scripted answers. Of several answers for a route the last one repeats. */
class TestBackend : ExternalResource() {
    val server = MockWebServer()
    val calls = CopyOnWriteArrayList<Call>()
    private val routesCalled = CopyOnWriteArraySet<String>()
    val serverTimes = CopyOnWriteArrayList<ServerTimeSample>()
    var now: Instant = Fixture.now
    private val answers = mutableMapOf<String, ArrayDeque<(Call) -> MockResponse>>()

    val clock = DeviceClock { ClockReading(now, Duration.ofHours(5), "boot-1") }

    override fun before() {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val url = request.url
                val call = Call(
                    "${request.method} ${url.encodedPath}",
                    url.queryParameterNames.associateWith { url.queryParameter(it) },
                    request.body?.utf8().orEmpty(),
                    request.headers.associate { it.first.lowercase() to it.second },
                )
                calls += call
                routesCalled += call.route
                val answer = synchronized(answers) {
                    answers[call.route]?.let { if (it.size > 1) it.removeFirst() else it.first() }
                } ?: return answer(599, "no answer scripted for ${call.route}")
                return answer(call)
            }
        }
        server.start()
    }

    override fun after() {
        server.close()
        // Whatever a test called has to exist at the backend, with this method.
        val unknown = routesCalled.filterNot { it.contains("/auth/v1/") || it.endsWith("/ping") || isInContract(it) }
        assertEquals("not in api/openapi.yaml", emptyList<String>(), unknown)
    }

    private fun isInContract(route: String): Boolean {
        val (method, path) = route.split(" ")
        val operations = Fixture.contract.substringAfter("\n  $path:\n", "").split(Regex("""\n  (?=\S)"""), 2).first()
        return Regex("""^    ${method.lowercase()}:""", RegexOption.MULTILINE).containsMatchIn(operations)
    }

    fun on(route: String, response: (Call) -> MockResponse) = synchronized(answers) {
        answers.getOrPut(route) { ArrayDeque() }.addLast(response)
    }

    fun on(route: String, status: Int, body: String = "") = on(route) { answer(status, body) }

    fun onFixture(route: String, name: String, status: Int = 200) = on(route, status, Fixture.read(name))

    /** Forgets the script and what was recorded. */
    fun reset() = synchronized(answers) {
        answers.clear()
        calls.clear()
    }

    fun calls(route: String): List<Call> = calls.filter { it.route == route }

    val url: String get() = server.url("/").toString()

    fun client(
        sessions: SessionStore = InMemorySessionStore(session()),
        timeouts: Timeouts = Timeouts(),
        baseUrl: String = url,
    ) = SupabaseClient(BackendConfig(baseUrl, PUBLISHABLE_KEY), sessions, clock, { serverTimes += it }, timeouts)

    fun session(access: String = "access-1", refresh: String = "refresh-1", age: Duration = Duration.ZERO) =
        Session(access, refresh, Fixture.me, now - age, 3600, setOf("google"))

    companion object {
        const val PUBLISHABLE_KEY = "test-publishable-key"

        fun answer(status: Int, body: String = ""): MockResponse =
            MockResponse.Builder().code(status).body(body).build()

        fun tokens(number: Int, user: UUID = Fixture.me, provider: String = "google"): String =
            """{"access_token":"access-$number","token_type":"bearer","expires_in":3600,"expires_at":1,
               "refresh_token":"refresh-$number","user":{"id":"$user","identities":[{"provider":"$provider"}]}}"""
    }
}

object Fixture {
    val now: Instant = Instant.parse("2026-12-10T09:00:00Z")
    val me: UUID = UUID.fromString("5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11")
    val friend: UUID = UUID.fromString("2f3e4d5c-6b7a-4980-a1b2-c3d4e5f60718")
    val pairing: UUID = UUID.fromString("3b2a1c0d-9e8f-4a7b-8c6d-5e4f3a2b1c0d")

    private val repo = File(System.getProperty("ungoon.repo"))
    private val folder = repo.resolve("apps/ios/AppTests/Fixtures/live")
    val names: Set<String> get() = folder.listFiles().orEmpty().map { it.nameWithoutExtension }.toSet()
    val contract: String by lazy { repo.resolve("api/openapi.yaml").readText() }

    /** The answer as the iPhone tests recorded it. */
    fun read(name: String): String = folder.resolve("$name.json").readText()
}

fun <T> Outcome<T, *>.success(): T {
    assertTrue("expected success, got $this", this is Outcome.Success)
    return (this as Outcome.Success).value
}

const val FUNCTIONS = "POST /functions/v1"
const val RPC = "POST /rest/v1/rpc"
const val GET = "GET /rest/v1"
const val TOKEN = "POST /auth/v1/token"
const val LOGOUT = "POST /auth/v1/logout"
