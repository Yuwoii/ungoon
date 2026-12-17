package ch.phish.ungoon.data.partner

import ch.phish.ungoon.core.privacy.HeartbeatPayload
import ch.phish.ungoon.core.privacy.LevelCounts
import ch.phish.ungoon.core.privacy.LevelDrop
import ch.phish.ungoon.core.privacy.ModuleStatePayload
import ch.phish.ungoon.core.privacy.StreakCountPayload
import ch.phish.ungoon.core.privacy.StreakCountSnapshot
import ch.phish.ungoon.core.privacy.TamperEventKind
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.privacy.UnlockRequestPayload
import ch.phish.ungoon.core.privacy.WeakeningRequestPayload
import ch.phish.ungoon.core.privacy.WireAuthStatus
import ch.phish.ungoon.core.privacy.WireJson
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.UnlockCounts
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.data.FUNCTIONS
import ch.phish.ungoon.data.Fixture
import ch.phish.ungoon.data.GET
import ch.phish.ungoon.data.RPC
import ch.phish.ungoon.data.TestBackend
import ch.phish.ungoon.data.net.Timeouts
import ch.phish.ungoon.data.state.DeviceStateStore
import ch.phish.ungoon.data.success
import ch.phish.ungoon.data.work.TamperQueue
import kotlinx.coroutines.runBlocking
import mockwebserver3.MockResponse
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.time.Duration
import java.time.Instant
import java.util.UUID
import java.util.concurrent.TimeUnit

class LivePartnerServiceTest {
    @get:Rule
    val backend = TestBackend()

    @get:Rule
    val folder = TemporaryFolder()

    private val service by lazy { LivePartnerService(backend.client(), "example.org") { backend.now } }
    private val pairing = "$FUNCTIONS/pairing"
    private val requestId = UUID.fromString("c3000000-0000-4000-8000-000000000002")

    private fun at(text: String): Instant = Instant.parse(text)

    private fun refused(error: PartnerError) = Outcome.Refused(error)

    private fun friendWith(view: String) =
        backend.on("$RPC/partner_overview", 200, Fixture.read("overview").replace("per_module", view))

    private fun openRequests() = Fixture.read("unlock-pending").replace("08:30:00", "09:30:00")

    // Pairing

    @Test
    fun `my partner comes with the name and the start`() = runBlocking {
        backend.onFixture("$GET/partnerships", "partnerships-active")
        backend.onFixture("$GET/profiles", "partner-profile")
        assertEquals(
            MyPartner.Paired("Alex", at("2026-12-08T10:05:00Z"), isMutual = true), service.myPartner().success(),
        )
        val query = backend.calls("$GET/partnerships").single().query
        assertEquals("eq.${Fixture.me}", query["requester_id"])
        assertEquals("in.(pending,active)", query["status"])
        assertEquals("in.(9c8b7a65-4321-4fed-8cba-0987654321fe)", backend.calls("$GET/profiles").single().query["id"])
    }

    @Test
    fun `an open invite is shown only while its code is known and valid`() = runBlocking {
        val row = """[{"id":"${Fixture.pairing}","requester_id":"${Fixture.me}","partner_id":null,
            "status":"pending","mutual":false,"created_at":"2026-12-10T09:00:00+00:00"}]"""
        backend.on("$GET/partnerships", 200, row)
        assertEquals(MyPartner.None, service.myPartner().success())
        backend.onFixture(pairing, "invite", 201)
        val invite = service.createInvite().success()
        assertEquals(Invite("Q4ZK8M2T", "https://example.org/i/Q4ZK8M2T", at("2026-12-11T09:00:00.5Z")), invite)
        assertEquals("Q4ZK-8M2T", invite.displayCode)
        assertEquals("""{"action":"create_invite"}""", backend.calls(pairing).single().body)
        assertEquals(MyPartner.InviteOpen(invite), service.myPartner().success())
        backend.now += Duration.ofHours(25)
        backend.on("POST /auth/v1/token", 200, TestBackend.tokens(2))
        assertEquals(MyPartner.None, service.myPartner().success())
    }

    @Test
    fun `my open partner-back request is no invite`() = runBlocking {
        backend.onFixture(pairing, "invite", 201)
        service.createInvite().success()
        val row = Fixture.read("partnerships-active").replace("\"active\"", "\"pending\"")
        backend.on("$GET/partnerships", 200, row)
        assertEquals(MyPartner.None, service.myPartner().success())
    }

    @Test
    fun `cancelling an invite ends my pending rows only`() = runBlocking {
        backend.on("$GET/partnerships", 200, """[{"id":"${Fixture.pairing}"}]""")
        backend.on(pairing, 200, """{"ok":true}""")
        service.cancelInvite().success()
        assertEquals("eq.pending", backend.calls("$GET/partnerships").single().query["status"])
        assertEquals(
            """{"action":"end","partnership_id":"${Fixture.pairing}"}""", backend.calls(pairing).single().body,
        )
        service.unpair().success()
        assertEquals("eq.active", backend.calls("$GET/partnerships").last().query["status"])
        assertEquals("eq.${Fixture.me}", backend.calls("$GET/partnerships").last().query["requester_id"])
    }

    @Test
    fun `looking up a code gives the name`() = runBlocking {
        assertEquals(refused(PartnerError.InvalidCode), service.lookUpInvite("K7P2"))
        assertTrue(backend.calls.isEmpty())
        backend.onFixture(pairing, "lookup")
        assertEquals("Alex", service.lookUpInvite("k7p2-xq9m").success())
        assertEquals("""{"action":"lookup","code":"K7P2XQ9M"}""", backend.calls.single().body)
    }

    @Test
    fun `where a code leads`() = runBlocking {
        val states = mapOf(
            "self_pairing" to PartnerError.OwnInvite,
            "inviter_has_partner" to PartnerError.AlreadyPaired("Alex"),
            "partner_limit" to PartnerError.PartnerCap,
            "something_new" to PartnerError.Server,
        )
        for ((status, error) in states) {
            backend.reset()
            backend.on(pairing, 200, Fixture.read("lookup").replace("\"ok\"", "\"$status\""))
            assertEquals(refused(error), service.lookUpInvite("K7P2XQ9M"))
        }
        backend.reset()
        backend.on(pairing, 404, """{"error":"invalid_code"}""")
        assertEquals(refused(PartnerError.InvalidCode), service.lookUpInvite("K7P2XQ9M"))
    }

    @Test
    fun `my own code is known without asking`() = runBlocking {
        backend.onFixture(pairing, "invite", 201)
        service.createInvite().success()
        assertEquals(refused(PartnerError.OwnInvite), service.lookUpInvite("Q4ZK-8M2T"))
        assertEquals(1, backend.calls.size)
    }

    @Test
    fun `accepting gives the friend`() = runBlocking {
        backend.onFixture(pairing, "lookup")
        backend.onFixture(pairing, "accepted")
        backend.onFixture("$RPC/partner_overview", "overview")
        val friend = service.acceptInvite("K7P2XQ9M").success()
        assertEquals(FriendSummary(Fixture.friend, "Robin", isMutual = false, modulesOn = 0, openAlerts = 0), friend)
        assertEquals(listOf("lookup", "accept"), backend.calls(pairing).map { it.body.split('"')[3] })
    }

    @Test
    fun `an accepted invite counts although the list cannot be read afterwards`() = runBlocking {
        backend.onFixture(pairing, "lookup")
        backend.onFixture(pairing, "accepted")
        backend.on("$RPC/partner_overview", 500)
        service.lookUpInvite("K7P2XQ9M").success()
        val friend = service.acceptInvite("K7P2XQ9M").success()
        assertEquals("Alex", friend.displayName)
        assertEquals(Fixture.pairing, friend.id)
        // The name was known from the lookup.
        assertEquals(2, backend.calls(pairing).size)
    }

    @Test
    fun `accepting a code whose owner found a partner names them`() = runBlocking {
        backend.onFixture(pairing, "lookup")
        backend.on(pairing, 409, """{"error":"inviter_has_partner"}""")
        assertEquals(refused(PartnerError.AlreadyPaired("Alex")), service.acceptInvite("K7P2XQ9M"))
    }

    @Test
    fun `ending my support ends that pairing only`() = runBlocking {
        backend.onFixture("$RPC/partner_overview", "overview")
        backend.on(pairing, 200, """{"ok":true}""")
        service.stopSupporting(UUID.randomUUID()).success()
        assertTrue(backend.calls(pairing).isEmpty())
        service.stopSupporting(Fixture.friend).success()
        assertEquals(
            """{"action":"end","partnership_id":"${Fixture.pairing}"}""", backend.calls(pairing).single().body,
        )
    }

    @Test
    fun `notices come newest first and unknown kinds are left out`() = runBlocking {
        val route = "$RPC/list_partner_notices"
        backend.onFixture(route, "notices")
        backend.on(route, 200, Fixture.read("notices").replaceFirst("partner_unpaired", "partner_moved"))
        backend.on(route, 200, Fixture.read("notices").replace("Kim", "Kim\\nX"))
        val notices = service.notices().success()
        assertEquals(listOf("Kim", "Alex"), notices.map { it.counterpartName })
        assertEquals(at("2026-12-06T09:15:00.123456Z"), notices.last().occurredAt)
        assertEquals(listOf("Kim"), service.notices().success().map { it.counterpartName })
        assertEquals(refused(PartnerError.Server), service.notices())
    }

    @Test
    fun `dismissing a notice`() = runBlocking {
        val route = "$RPC/dismiss_partner_notice"
        backend.on(route, 204)
        backend.on(route, 400, """{"message":"UG_NOT_FOUND"}""")
        service.dismissNotice(requestId).success()
        assertEquals("""{"p_id":"$requestId"}""", backend.calls.single().body)
        assertEquals(refused(PartnerError.NotFound), service.dismissNotice(requestId))
    }

    // Partner-back

    @Test
    fun `partner-back, from both sides`() = runBlocking {
        val incoming = UUID.randomUUID()
        val rows = """[{"request_id":"$incoming","direction":"incoming","display_name":"Robin",
            "created_at":"2026-12-10T08:00:00+00:00","expires_at":"2026-12-17T08:00:00+00:00"}]"""
        backend.on("$RPC/pending_partner_back", 200, rows)
        backend.onFixture("$RPC/partner_overview", "overview")
        backend.on(
            pairing, 201, """{"request_id":"$requestId","created":true,"expires_at":"2026-12-17T09:00:00+00:00"}""",
        )
        backend.on(pairing, 409, """{"error":"already_has_partner"}""")
        backend.on(pairing, 200, """{"ok":true}""")
        assertEquals(PartnerBackRequest.Direction.INCOMING, service.pendingPartnerBack().success().single().direction)
        val asked = service.requestPartnerBack(Fixture.friend).success()
        assertEquals("Robin" to requestId, asked.displayName to asked.id)
        assertEquals(refused(PartnerError.AlreadyPaired("Robin")), service.respondPartnerBack(incoming, accept = true))
        service.respondPartnerBack(incoming, accept = false).success()
        service.cancelPartnerBack(requestId).success()
        assertEquals(
            listOf(
                """{"action":"request_back","partnership_id":"${Fixture.pairing}"}""",
                """{"accept":true,"action":"respond_back","request_id":"$incoming"}""",
                """{"accept":false,"action":"respond_back","request_id":"$incoming"}""",
                """{"action":"cancel_back","request_id":"$requestId"}""",
            ),
            backend.calls(pairing).map { it.body },
        )
        assertEquals(refused(PartnerError.NotFound), service.requestPartnerBack(UUID.randomUUID()))
    }

    // As somebody's partner

    @Test
    fun `friends with counts and open alerts`() = runBlocking {
        backend.onFixture("$RPC/partner_overview", "overview")
        backend.onFixture("$RPC/partner_modules", "modules")
        backend.onFixture("$RPC/partner_tamper_events", "tamper")
        assertEquals(
            listOf(FriendSummary(Fixture.friend, "Robin", isMutual = false, modulesOn = 2, openAlerts = 1)),
            service.friends().success(),
        )
        assertEquals("""{"p_user":"${Fixture.friend}"}""", backend.calls("$RPC/partner_modules").single().body)
        assertEquals(
            """{"p_limit":50,"p_user":"${Fixture.friend}"}""",
            backend.calls("$RPC/partner_tamper_events").single().body,
        )
    }

    private fun scriptOverview() {
        backend.onFixture("$RPC/partner_modules", "modules")
        backend.onFixture("$RPC/partner_tamper_events", "tamper")
        backend.onFixture("$RPC/unlock_request_counts", "counts")
        backend.on("$RPC/partner_requests", 200, openRequests())
    }

    @Test
    fun `the overview of a friend who shares kinds`() = runBlocking {
        scriptOverview()
        friendWith("per_module")
        val overview = service.overview(Fixture.friend).success()
        assertEquals(at("2026-12-10T07:30:00.25Z"), overview.lastCheckIn)
        assertEquals(36, overview.thresholdHours)
        assertEquals(UnlockCounts(requests = 6, approvals = 3, denials = 2), overview.counts30Days)
        assertEquals(2, overview.hardMoments30Days)
        assertTrue(overview.hasModulesOn)
        val modules = (overview.sharing as FriendSharing.PerModule).modules
        // The fourth row is a deleted module: only its streak is left.
        assertEquals(listOf(ModuleSlot.GAMBLING, ModuleSlot.CUSTOM_2, ModuleSlot.SOCIAL), modules.map { it.slot })
        assertEquals(
            FriendModule(
                ModuleSlot.GAMBLING, true, Level.LOCKDOWN, at("2026-12-20T00:00:00Z"), StreakSummary(4, 9),
            ),
            modules.first(),
        )
        val request = overview.openRequest
        assertEquals(ModuleSlot.GAMBLING, request?.slot)
        assertEquals(PartnerRequestDetail.Unlock(15, UnlockPresetReason.TALKING_TO_SOMEONE), request?.detail)
        assertTrue("never the table (PA-8)", backend.calls("$GET/unlock_requests").isEmpty())
        assertEquals(refused(PartnerError.NotFound), service.overview(UUID.randomUUID()))
    }

    @Test
    fun `a friend who does not share kinds shows none, whatever else arrives`() = runBlocking {
        for (view in listOf("overall", "something_new")) {
            backend.reset()
            scriptOverview()
            friendWith(view)
            val overview = service.overview(Fixture.friend).success()
            assertEquals(FriendSharing.OverallOnly(isProtected = true, modulesOn = 1, bestStreak = 9), overview.sharing)
            assertNull(overview.openRequest?.slot)
            val kinds = service.alerts(Fixture.friend).success().map { it.kind }
            assertTrue(PartnerAlertKind.WeakenedUndisclosed in kinds)
            assertTrue(PartnerAlertKind.WeakeningStartedUndisclosed(at("2026-12-09T12:00:00Z")) in kinds)
            assertTrue(kinds.none { it is PartnerAlertKind.Weakened || it is PartnerAlertKind.WebBlockerOff })
        }
    }

    @Test
    fun `the Requests list leaves out what nobody can answer any more`() = runBlocking {
        backend.onFixture("$RPC/partner_overview", "overview")
        backend.onFixture("$RPC/partner_requests", "unlock-pending")
        backend.on("$RPC/partner_requests", 200, openRequests())
        assertTrue(service.incomingRequests().success().isEmpty())
        assertEquals("Robin", service.incomingRequests().success().single().requesterName)
    }

    @Test
    fun `a weakening is described by its kind`() = runBlocking {
        friendWith("per_module")
        val weakening = openRequests().replace("\"unlock\"", "\"weakening\"")
        backend.on(
            "$RPC/partner_requests", 200,
            weakening.replace("\"weaken_change\": null, \"level_to\": null",
                "\"weaken_change\": \"lower_level\", \"level_to\": \"commit\""),
        )
        backend.on("$RPC/partner_requests", 200, weakening.replace("\"gambling\"", "null"))
        assertEquals(
            PartnerRequestDetail.Weakening(WeakeningReason.LOWER_LEVEL, Level.LOCKDOWN, Level.COMMIT),
            service.incomingRequests().success().single().detail,
        )
        val undisclosed = service.incomingRequests().success().single()
        assertEquals(PartnerRequestDetail.Weakening(null, null, null), undisclosed.detail)
        assertNull(undisclosed.slot)
    }

    @Test
    fun `answering a request`() = runBlocking {
        val route = "$FUNCTIONS/unlock-respond"
        backend.on(route, 200, "{}")
        service.answer(requestId, RequestAnswer.Approve(30)).success()
        service.answer(requestId, RequestAnswer.Approve()).success()
        service.answer(requestId, RequestAnswer.Deny).success()
        assertEquals(
            listOf(
                """{"decision":"approve","granted_minutes":30,"request_id":"$requestId"}""",
                """{"decision":"approve","request_id":"$requestId"}""",
                """{"decision":"deny","request_id":"$requestId"}""",
            ),
            backend.calls.map { it.body },
        )
        for ((status, code) in listOf(404 to "not_found", 409 to "not_pending", 410 to "expired")) {
            backend.reset()
            backend.on(route, status, """{"error":"$code"}""")
            assertEquals(refused(PartnerError.RequestClosed), service.answer(requestId, RequestAnswer.Deny))
        }
    }

    @Test
    fun `alerts with the ends of their episodes, newest first`() = runBlocking {
        backend.onFixture("$RPC/partner_overview", "overview")
        backend.onFixture("$RPC/partner_tamper_events", "tamper")
        val alerts = service.alerts(Fixture.friend).success()
        assertEquals(
            listOf(
                PartnerAlertKind.HardMoment,
                PartnerAlertKind.Revoked,
                PartnerAlertKind.BackOnline,
                PartnerAlertKind.Silent(36),
                PartnerAlertKind.Weakened(ModuleSlot.GAMBLING, Level.LOCKDOWN, Level.COMMIT),
                PartnerAlertKind.WeakeningStartedChange(
                    ModuleSlot.CUSTOM_2, WeakeningReason.REMOVE_TARGETS, at("2026-12-09T12:00:00Z"),
                ),
                PartnerAlertKind.Restored,
                PartnerAlertKind.WebBlockerOff,
            ),
            alerts.map { it.kind },
        )
        assertEquals(alerts.size, alerts.map { it.id }.toSet().size)
        assertEquals(alerts, service.alerts(Fixture.friend).success())
    }

    @Test
    fun `an id made from another one is the iPhone's`() {
        val id = UUID.fromString("a1000000-0000-4000-8000-000000000002")
        assertEquals(UUID.fromString("a0000000-0000-4000-8000-000000000003"), derivedId(id, 0x01))
    }

    // My own requests

    private val unlock = UnlockRequestPayload
        .make(ModuleSlot.CUSTOM_2, Level.LOCKDOWN, 15, UnlockPresetReason.TALKING_TO_SOMEONE).success()

    @Test
    fun `an unlock request is the payload and comes back as the server's row`() = runBlocking {
        backend.onFixture("$FUNCTIONS/unlock-request", "unlock-created", 201)
        val request = service.createUnlockRequest(unlock).success()
        assertEquals(WireJson.encode(UnlockRequestPayload.serializer(), unlock), backend.calls.single().body)
        assertEquals(requestId, request.id)
        assertEquals(ModuleSlot.CUSTOM_2, request.slot)
        assertEquals(UnlockRequestStatus.PENDING, request.status)
        assertEquals(at("2026-12-10T09:30:00Z"), request.expiresAt)
    }

    @Test
    fun `an unlock request made offline fails and is never sent later`() = runBlocking {
        val client = backend.client(baseUrl = "http://127.0.0.1:1/")
        val offline = LivePartnerService(client, "example.org") { backend.now }
        assertEquals(refused(PartnerError.Offline), offline.createUnlockRequest(unlock))
        assertTrue(backend.calls.isEmpty())
    }

    @Test
    fun `the status of my request is read from the server`() = runBlocking {
        val route = "$GET/unlock_requests"
        backend.onFixture(route, "unlock-approved")
        backend.on(route, 200, "[]")
        val request = service.unlockRequest(requestId).success()
        assertEquals(UnlockRequestStatus.APPROVED, request.status)
        assertEquals(30, request.approvedMinutes)
        assertEquals(at("2026-12-10T09:04:00Z"), request.respondedAt)
        assertEquals(mapOf("select" to "*", "id" to "eq.$requestId"), backend.calls.single().query)
        assertEquals(refused(PartnerError.NotFound), service.unlockRequest(requestId))
    }

    @Test
    fun `withdrawing needs the server's word for this very request`() = runBlocking {
        val route = "$RPC/withdraw_request"
        backend.on(route, 200, """{"ok":true,"id":"$requestId","request_kind":"unlock","status":"cancelled"}""")
        backend.on(route, 200, """{"ok":true,"id":"${UUID.randomUUID()}","status":"cancelled"}""")
        backend.on(route, 400, """{"message":"UG_NOT_PENDING"}""")
        service.withdrawUnlockRequest(requestId).success()
        assertEquals("""{"p_request_id":"$requestId"}""", backend.calls.single().body)
        assertEquals(refused(PartnerError.Server), service.withdrawUnlockRequest(requestId))
        assertEquals(refused(PartnerError.RequestClosed), service.withdrawWeakeningRequest(requestId))
    }

    @Test
    fun `a weakening request and its status`() = runBlocking {
        backend.onFixture("$FUNCTIONS/unlock-request", "weakening-created", 201)
        val payload = WeakeningRequestPayload
            .make(ModuleSlot.GAMBLING, Level.LOCKDOWN, WeakeningReason.LOWER_LEVEL, Level.COMMIT).success()
        val id = service.createWeakeningRequest(payload).success()
        assertEquals(UUID.fromString("c3000000-0000-4000-8000-000000000003"), id)
        assertEquals(WireJson.encode(WeakeningRequestPayload.serializer(), payload), backend.calls.single().body)
        val states = mapOf(
            "pending" to WeakeningRequestStatus.PENDING, "approved" to WeakeningRequestStatus.APPROVED,
            "denied" to WeakeningRequestStatus.DENIED, "cancelled" to WeakeningRequestStatus.WITHDRAWN,
            "expired" to WeakeningRequestStatus.EXPIRED, "something_new" to WeakeningRequestStatus.EXPIRED,
        )
        for ((status, expected) in states) {
            backend.reset()
            backend.on("$GET/unlock_requests", 200, """[{"id":"$id","status":"$status"}]""")
            assertEquals(expected, service.weakeningRequestStatus(id).success())
        }
        backend.reset()
        backend.on("$GET/unlock_requests", 200, "[]")
        assertEquals(refused(PartnerError.RequestClosed), service.weakeningRequestStatus(id))
    }

    @Test
    fun `a hard moment carries nothing at all`() = runBlocking {
        backend.on("$FUNCTIONS/sos", 201, "{}")
        backend.on("$FUNCTIONS/sos", 429, """{"error":"rate_limited"}""")
        service.sendHardMoment().success()
        assertEquals("{}", backend.calls.single().body)
        val retryAt = backend.now + Duration.ofMinutes(10)
        assertEquals(refused(PartnerError.RateLimited(retryAt)), service.sendHardMoment())
    }

    // Reports: byte for byte what `:core` makes

    @Test
    fun `heartbeat and tamper report`() = runBlocking {
        backend.on("$FUNCTIONS/heartbeat", 200, "{}")
        backend.on("$FUNCTIONS/tamper-report", 201, "{}")
        val heartbeat = HeartbeatPayload
            .make(Fixture.friend, backend.now, WireAuthStatus.APPROVED, 3, 3, LevelCounts(1, 1, 1), "0.1").success()
        service.sendHeartbeat(heartbeat).success()
        val event = TamperEventPayload.authRevoked(backend.now)
        service.reportTamper(event).success()
        assertEquals(
            listOf(
                WireJson.encode(HeartbeatPayload.serializer(), heartbeat),
                """{"detected_at":"2026-12-10T09:00:00Z","kind":"auth_revoked"}""",
            ),
            backend.calls.map { it.body },
        )
        assertTrue(backend.calls.first().body.contains(""""platform":"android""""))
    }

    @Test
    fun `a report is found again by everything it says`() = runBlocking {
        fun row(slot: Int) = """{"kind":"module_weakened","detected_at":"2026-12-10T09:00:00+00:00",
            "module_kind":"custom","module_slot":$slot,"weaken_change":"lower_level","level_from":"lockdown",
            "level_to":"commit","effective_at":null,"mismatch_count":null}"""
        val event = TamperEventPayload.weakening(
            TamperEventKind.MODULE_WEAKENED, WeakeningReason.LOWER_LEVEL, ModuleSlot.CUSTOM_2,
            backend.now.plusMillis(345), LevelDrop(Level.LOCKDOWN, Level.COMMIT),
        ).success()
        backend.on("$GET/tamper_events", 200, "[]")
        backend.on("$GET/tamper_events", 200, "[${row(1)}]")
        backend.on("$GET/tamper_events", 200, "[${row(1)},${row(2)}]")
        assertEquals(listOf(false, false, true), List(3) { service.hasTamperReport(event).success() })
        val query = backend.calls.last().query
        assertEquals("eq.module_weakened", query["kind"])
        assertEquals("as it was sent", "eq.2026-12-10T09:00:00Z", query["detected_at"])
    }

    @Test
    fun `a report the server got but did not answer is sent once`() = runBlocking {
        val store = DeviceStateStore(folder.root.toPath().resolve("state.json"))
        val hasty = LivePartnerService(
            backend.client(timeouts = Timeouts(read = Duration.ofMillis(300))), "example.org", { backend.now },
        )
        val queue = TamperQueue(store, { true }, hasty::reportTamper, hasty::hasTamperReport)
        val event = TamperEventPayload.authRevoked(backend.now)
        backend.on("$FUNCTIONS/tamper-report") {
            MockResponse.Builder().headersDelay(1, TimeUnit.SECONDS).code(201).body("{}").build()
        }
        backend.on("$GET/tamper_events", 200, "[${WireJson.encode(TamperEventPayload.serializer(), event)}]")
        queue.report(event, hasPartner = true, backend.now)
        assertEquals(1, store.snapshot?.tamperQueue?.size)
        repeat(3) { queue.flush(hasPartner = true, backend.now) }
        assertEquals(1, backend.calls("$FUNCTIONS/tamper-report").size)
        assertEquals(0, store.snapshot?.tamperQueue?.size)
    }

    @Test
    fun `module states and streaks replace the whole set`() = runBlocking {
        backend.on("$RPC/publish_module_states", 204)
        backend.on("$RPC/publish_streak_counts", 204)
        val states = ModuleStatePayload.list(listOf(Module(ModuleSlot.SOCIAL)), backend.now)
        service.publishModuleStates(states).success()
        val state = WireJson.encode(ModuleStatePayload.serializer(), states.single())
        assertEquals("""{"p_modules":[$state]}""", backend.calls.single().body)
        assertTrue(state.contains(""""lock_until":null"""))
        service.publishModuleStates(emptyList()).success()
        assertEquals("""{"p_modules":[]}""", backend.calls.last().body)

        val day = LocalDay(2026, 12, 9)
        val entry = StreakCountSnapshot.Entry(ModuleSlot.SOCIAL, StreakSummary(2, 5), day)
        service.publishStreakCounts(StreakCountSnapshot.of(listOf(entry))).success()
        val count = StreakCountPayload.make(Fixture.me, ModuleSlot.SOCIAL, StreakSummary(2, 5), day).success()
        assertEquals(
            """{"p_counts":[${WireJson.encode(StreakCountPayload.serializer(), count)}]}""", backend.calls.last().body,
        )
        val wrong = StreakCountSnapshot.of(listOf(entry.copy(summary = StreakSummary(9, 1))))
        assertEquals(refused(PartnerError.Server), service.publishStreakCounts(wrong))
    }

    @Test
    fun `an answer that is not what was agreed is a server error`() = runBlocking {
        backend.on("$RPC/partner_overview", 200, """[{"user_id":"x"}]""")
        assertEquals(refused(PartnerError.Server), service.friends())
    }
}
