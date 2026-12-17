package ch.phish.ungoon.data.squad

import ch.phish.ungoon.core.privacy.SquadCheckInPayload
import ch.phish.ungoon.core.privacy.SquadCheerPayload
import ch.phish.ungoon.core.privacy.SquadStatsPayload
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.data.FUNCTIONS
import ch.phish.ungoon.data.Fixture
import ch.phish.ungoon.data.RPC
import ch.phish.ungoon.data.TestBackend
import ch.phish.ungoon.data.net.HttpAnswer
import ch.phish.ungoon.data.net.TransportError
import ch.phish.ungoon.data.success
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Duration
import java.time.Instant

class LiveSquadServiceTest {
    @get:Rule
    val backend = TestBackend()

    private val service by lazy { LiveSquadService(backend.client()) { backend.now } }
    private val squad = "$FUNCTIONS/squad"
    private val lookup = "$FUNCTIONS/pairing"
    private val overview = "$RPC/squad_overview"

    private fun member(id: Any, name: String, more: String) = """{"user_id":"$id","display_name":"$name",$more}"""

    @Test
    fun `my squad as the server shows it`() = runBlocking {
        val me = member(
            Fixture.me, "Sam",
            """"role":"owner","is_me":true,"checked_in":true,"mood":"mixed","overall_current":12,
               "needs_encouragement":false""",
        )
        val other = member(
            Fixture.friend, "Robin",
            """"role":"member","is_me":false,"checked_in":true,"mood":"something_new","overall_current":null,
               "needs_encouragement":true""",
        )
        backend.on(
            overview, 200,
            """{"state":"active","role":"owner","member_count":3,"streak_weeks":4,"best_streak_weeks":6,
                "last_complete_week":"2026-11-30","next_owner_id":"${Fixture.friend}","members":[$other,$me]}""",
        )
        val found = service.overview().success()!!
        assertEquals("{}", backend.calls.single().body)
        assertEquals(SquadPhase.ACTIVE to SquadRole.OWNER, found.phase to found.myRole)
        assertEquals(listOf(3, 4, 6), listOf(found.memberCount, found.streakWeeks, found.bestStreakWeeks))
        assertEquals(LocalDay(2026, 11, 30), found.lastCompleteWeek)
        assertEquals("Sam" to "Robin", found.ownerName to found.nextOwnerName)
        assertEquals(SquadWeekMood.MIXED, found.me?.mood)
        assertEquals(12, found.me?.overallStreak)
        assertNull(found.members.first().mood)
        assertTrue(found.members.first().needsEncouragement)
    }

    @Test
    fun `in no squad is an answer, not an error`() = runBlocking {
        backend.on(overview, 400, """{"message":"UG_NOT_FOUND"}""")
        backend.on(overview, 500)
        assertNull(service.overview().success())
        assertEquals(Outcome.Refused(SquadError.Server), service.overview())
    }

    @Test
    fun `where a code leads`() = runBlocking {
        backend.onFixture(lookup, "lookup")
        val row = """{"kind":"squad","status":"ok","display_name":"Jo"}"""
        backend.on(lookup, 200, row)
        backend.on(lookup, 200, row.replace("\"ok\"", "\"in_squad\""))
        backend.on(lookup, 404, """{"error":"invalid_code"}""")
        assertEquals(InviteLookup.Partner("Alex"), service.lookUpInvite("k7p2-xq9m").success())
        assertEquals(InviteLookup.Squad("Jo"), service.lookUpInvite("K7P2XQ9M").success())
        assertEquals(InviteLookup.SquadWhileInSquad("Jo"), service.lookUpInvite("K7P2XQ9M").success())
        assertEquals(Outcome.Refused(SquadError.InvalidCode), service.lookUpInvite("K7P2XQ9M"))
        assertEquals(Outcome.Refused(SquadError.InvalidCode), service.lookUpInvite("K7P2"))
        assertEquals(4, backend.calls.size)
        assertEquals("""{"action":"lookup","code":"K7P2XQ9M"}""", backend.calls.first().body)
    }

    @Test
    fun `every action sends its word and nothing else`() = runBlocking {
        backend.on(squad, 200, "{}")
        service.create().success()
        service.join("k7p2-xq9m").success()
        service.leave().success()
        service.remove(Fixture.friend).success()
        service.block(Fixture.friend).success()
        service.unblock(Fixture.friend).success()
        service.cheer(SquadCheerPayload.make(Fixture.friend, Fixture.me).success()).success()
        assertEquals(
            listOf(
                """{"action":"create"}""",
                """{"action":"join","code":"K7P2XQ9M"}""",
                """{"action":"leave"}""",
                """{"action":"remove","user_id":"${Fixture.friend}"}""",
                """{"action":"block","user_id":"${Fixture.friend}"}""",
                """{"action":"unblock","user_id":"${Fixture.friend}"}""",
                """{"action":"cheer","user_id":"${Fixture.friend}"}""",
            ),
            backend.calls.map { it.body },
        )
        assertEquals(Outcome.Refused(SquadError.InvalidCode), service.join("K7"))
    }

    @Test
    fun `invite, check-in, sharing and stats`() = runBlocking {
        backend.onFixture(squad, "invite", 201)
        backend.on(squad, 200, """{"ok":true,"week_start":"2026-12-07","mood_shared":true}""")
        backend.on(squad, 200, """{"share_streak":true,"share_struggling_signal":false}""")
        backend.on("$RPC/publish_squad_stats", 204)
        val invite = service.createInvite().success()
        assertEquals("Q4ZK-8M2T" to Instant.parse("2026-12-11T09:00:00.5Z"), invite.displayCode to invite.expiresAt)
        val week = LocalDay(2026, 12, 7)
        val payload = SquadCheckInPayload.make(week, SquadWeekMood.GOOD, backend.now).success()
        assertTrue(service.checkIn(payload).success())
        assertEquals(SquadSharing(true, false), service.setSharing(shareStreak = true, shareAnswer = null).success())
        service.publishStats(SquadStatsPayload.make(StreakSummary(3, 8), LocalDay(2026, 12, 9)).success()).success()
        assertEquals(
            listOf(
                """{"action":"invite"}""",
                """{"action":"checkin","mood":"good","week_start":"2026-12-07"}""",
                """{"action":"set_sharing","share_streak":true}""",
                """{"p_as_of":"2026-12-09","p_best":8,"p_current":3}""",
            ),
            backend.calls.map { it.body },
        )
    }

    // Every row of the table in map-ios 4.5

    private fun map(status: Int, body: String, isCode: Boolean = false) =
        HttpAnswer(status, body).toSquadError(backend.now, isCode)

    @Test
    fun `errors by status and code`() {
        assertEquals(SquadError.NotSignedIn, map(401, ""))
        assertEquals(SquadError.NotSignedIn, map(403, """{"error":"unverified_account"}"""))
        assertEquals(SquadError.NotInSquad, map(404, """{"error":"not_found"}"""))
        assertEquals(SquadError.InvalidCode, map(404, """{"error":"invalid_code"}"""))
        assertEquals(SquadError.InvalidCode, map(404, "", isCode = true))
        val conflicts = mapOf(
            "already_in_squad" to SquadError.AlreadyInSquad, "in_squad" to SquadError.AlreadyInSquad,
            "squad_full" to SquadError.SquadFull, "invite_limit" to SquadError.InviteLimit,
            "profile_required" to SquadError.NotSignedIn, "other" to SquadError.Server,
        )
        conflicts.forEach { (code, error) -> assertEquals(error, map(409, """{"error":"$code"}""")) }
        assertEquals(SquadError.CheerLimit, map(429, """{"error":"daily_limit"}"""))
        val retryAt = Instant.parse("2026-12-10T09:20:00Z")
        assertEquals(
            SquadError.RateLimited(retryAt), map(429, """{"error":"rate_limited","retry_at":"$retryAt"}"""),
        )
        assertEquals(
            SquadError.RateLimited(backend.now + Duration.ofHours(1)), map(429, """{"error":"rate_limited"}"""),
        )
        assertEquals(SquadError.InvalidWeek, map(400, """{"error":"invalid_week"}"""))
        val database = mapOf(
            "UG_INVALID_WEEK" to SquadError.InvalidWeek, "UG_NOT_FOUND" to SquadError.NotInSquad,
            "UG_AUTH_REQUIRED" to SquadError.NotSignedIn, "UG_PROFILE_REQUIRED" to SquadError.NotSignedIn,
            "UG_INVALID_INPUT" to SquadError.Server,
        )
        database.forEach { (code, error) -> assertEquals(error, map(400, """{"message":"$code"}""")) }
        assertEquals(SquadError.Server, map(500, ""))
    }

    @Test
    fun `errors without an answer`() {
        assertEquals(SquadError.Offline, TransportError.OFFLINE.toSquadError())
        assertEquals(SquadError.NotSignedIn, TransportError.NOT_SIGNED_IN.toSquadError())
        assertEquals(SquadError.Server, TransportError.FAILED.toSquadError())
        assertEquals(SquadError.Server, TransportError.SESSION_UNREADABLE.toSquadError())
    }
}
