package ch.phish.ungoon.data.partner

import ch.phish.ungoon.data.Fixture
import ch.phish.ungoon.data.net.HttpAnswer
import ch.phish.ungoon.data.net.TransportError
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Duration
import java.time.Instant

/** Every row of the table in map-ios 4.5. */
class PartnerErrorMappingTest {
    private val now = Fixture.now

    private fun map(status: Int, body: String, context: CallContext = CallContext.GENERAL) =
        HttpAnswer(status, body).toPartnerError(now, context, "Robin")

    private fun limited(wait: Duration) = PartnerError.RateLimited(now + wait)

    @Test
    fun `by status`() {
        assertEquals(PartnerError.NotSignedIn, map(401, ""))
        assertEquals(PartnerError.NotSignedIn, map(403, """{"error":"unverified_account"}"""))
        assertEquals(PartnerError.RequestClosed, map(410, """{"error":"expired"}"""))
        listOf(302, 402, 405, 500, 502, 503).forEach { assertEquals(PartnerError.Server, map(it, "<html>")) }
    }

    @Test
    fun `not found depends on the call`() {
        val expected = mapOf(
            CallContext.GENERAL to PartnerError.NotFound,
            CallContext.INVITE_CODE to PartnerError.InvalidCode,
            CallContext.ANSWER to PartnerError.RequestClosed,
            CallContext.RESPOND_BACK to PartnerError.RequestClosed,
            CallContext.REQUEST_BACK to PartnerError.NotFound,
            CallContext.SOS to PartnerError.NotFound,
        )
        assertEquals(CallContext.entries.toSet(), expected.keys)
        expected.forEach { (context, error) -> assertEquals(error, map(404, """{"error":"not_found"}""", context)) }
    }

    @Test
    fun conflicts() {
        val expected = mapOf(
            "self_pairing" to PartnerError.OwnInvite,
            "inviter_has_partner" to PartnerError.AlreadyPaired("Robin"),
            "partner_limit" to PartnerError.PartnerCap,
            "not_pending" to PartnerError.RequestClosed,
            "profile_required" to PartnerError.NotSignedIn,
            "already_mutual" to PartnerError.AlreadyMutual,
            "already_has_partner" to PartnerError.Server,
            "no_partner" to PartnerError.Server,
        )
        expected.forEach { (code, error) -> assertEquals(code, error, map(409, """{"error":"$code"}""")) }
        val taken = """{"error":"already_has_partner"}"""
        assertEquals(PartnerError.OwnPartnerExists, map(409, taken, CallContext.REQUEST_BACK))
        assertEquals(PartnerError.AlreadyPaired("Robin"), map(409, taken, CallContext.RESPOND_BACK))
        assertEquals(PartnerError.Server, map(409, "no JSON"))
    }

    @Test
    fun `rate limits`() {
        val told = """{"error":"rate_limited","retry_at":"2026-12-10T10:20:00+00:00"}"""
        assertEquals(PartnerError.RateLimited(Instant.parse("2026-12-10T10:20:00Z")), map(429, told))
        assertEquals(limited(Duration.ofHours(24)), map(429, """{"error":"daily_limit"}"""))
        assertEquals(limited(Duration.ofMinutes(10)), map(429, """{"error":"too_soon"}"""))
        val plain = """{"error":"rate_limited","retry_at":null}"""
        assertEquals(limited(Duration.ofHours(1)), map(429, plain))
        assertEquals(limited(Duration.ofMinutes(10)), map(429, plain, CallContext.SOS))
        assertEquals(limited(Duration.ofHours(1)), map(429, ""))
    }

    @Test
    fun `database codes`() {
        val expected = mapOf(
            "UG_NOT_FOUND" to PartnerError.NotFound,
            "UG_NAME_NOT_ALLOWED" to PartnerError.NameNotAllowed,
            "UG_NOT_PENDING" to PartnerError.RequestClosed,
            "UG_AUTH_REQUIRED" to PartnerError.NotSignedIn,
            "UG_PROFILE_REQUIRED" to PartnerError.NotSignedIn,
            "UG_INVALID_INPUT" to PartnerError.Server,
            "UG_NO_PARTNER" to PartnerError.Server,
        )
        expected.forEach { (code, error) ->
            assertEquals(code, error, map(400, """{"code":"P0001","details":null,"message":"$code"}"""))
        }
    }

    @Test
    fun `without an answer`() {
        assertEquals(PartnerError.Offline, TransportError.OFFLINE.toPartnerError())
        assertEquals(PartnerError.NotSignedIn, TransportError.NOT_SIGNED_IN.toPartnerError())
        assertEquals(PartnerError.Server, TransportError.FAILED.toPartnerError())
        assertEquals(PartnerError.Server, TransportError.SESSION_UNREADABLE.toPartnerError())
    }
}
