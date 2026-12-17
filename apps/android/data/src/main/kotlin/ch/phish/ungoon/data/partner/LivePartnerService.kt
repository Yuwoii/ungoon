package ch.phish.ungoon.data.partner

import ch.phish.ungoon.core.privacy.HeartbeatPayload
import ch.phish.ungoon.core.privacy.ModuleStatePayload
import ch.phish.ungoon.core.privacy.StreakCountSnapshot
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.privacy.UnlockRequestPayload
import ch.phish.ungoon.core.privacy.WeakeningRequestPayload
import ch.phish.ungoon.core.privacy.WireJson
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.UnlockCounts
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.OutcomeScope
import ch.phish.ungoon.data.account.isDisplayName
import ch.phish.ungoon.data.net.AuthUser
import ch.phish.ungoon.data.net.SupabaseClient
import ch.phish.ungoon.data.outcome
import ch.phish.ungoon.data.wire.AcceptedRow
import ch.phish.ungoon.data.wire.AnswerJson
import ch.phish.ungoon.data.wire.ControlBodies
import ch.phish.ungoon.data.wire.CountRow
import ch.phish.ungoon.data.wire.IdRow
import ch.phish.ungoon.data.wire.InviteRow
import ch.phish.ungoon.data.wire.LookupRow
import ch.phish.ungoon.data.wire.ModuleRow
import ch.phish.ungoon.data.wire.NoticeRow
import ch.phish.ungoon.data.wire.OverviewRow
import ch.phish.ungoon.data.wire.PartnerBackCreatedRow
import ch.phish.ungoon.data.wire.PartnerBackRow
import ch.phish.ungoon.data.wire.PartnershipRow
import ch.phish.ungoon.data.wire.ProfileRow
import ch.phish.ungoon.data.wire.RequestCreatedRow
import ch.phish.ungoon.data.wire.RequestRow
import ch.phish.ungoon.data.wire.StatusRow
import ch.phish.ungoon.data.wire.TamperRow
import ch.phish.ungoon.data.wire.WithdrawnRow
import kotlinx.serialization.json.JsonArray
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * The real backend (`api/openapi.yaml`). [now] is trusted time. [inviteLinkHost] is the host of the invite link; the
 * code is valid with or without it.
 */
class LivePartnerService(
    client: SupabaseClient,
    private val inviteLinkHost: String,
    private val now: () -> Instant,
) : PartnerService {
    private val calls = PartnerCalls(client, now)
    private val memory = PerSignIn(::Memory)

    /** Only for this run of the app, and only for the person signed in. */
    private class Memory {
        /** The server keeps the hash alone, so an older open invite cannot be shown again. */
        @Volatile
        var lastInvite: Invite? = null
        val inviterNames = ConcurrentHashMap<String, String>()
        val askerNames = ConcurrentHashMap<UUID, String>()
    }

    // Pairing

    override suspend fun myPartner(): Outcome<MyPartner, PartnerError> = outcome {
        val me = user()
        val rows = calls.decodeList(
            PartnershipRow.serializer(),
            calls.read(
                "partnerships",
                "select" to "id,requester_id,partner_id,status,mutual,created_at,accepted_at,invite_expires_at",
                "requester_id" to "eq.${me.userId}",
                "status" to "in.(pending,active)",
                "order" to "created_at.desc",
            ).orRefuse(),
        ).orRefuse()
        val active = rows.firstOrNull { it.status == "active" && it.partnerId != null }
        val invite = memory.of(me).lastInvite?.takeIf { it.expiresAt > now() }
        when {
            active?.partnerId != null -> MyPartner.Paired(
                displayName = nameOf(active.partnerId),
                since = active.acceptedAt ?: active.createdAt,
                isMutual = active.mutual,
            )
            // PA-7: a pending row WITH a partner is my partner-back request, not an invite.
            invite != null && rows.any { it.status == "pending" && it.partnerId == null } ->
                MyPartner.InviteOpen(invite)
            else -> MyPartner.None
        }
    }

    override suspend fun friends(): Outcome<List<FriendSummary>, PartnerError> = outcome {
        user()
        friendRows().map { it.toSummary(moduleRows(it.userId), tamperRows(it.userId)) }
    }

    override suspend fun createInvite(): Outcome<Invite, PartnerError> = outcome {
        val me = user()
        val row = calls.decode(
            InviteRow.serializer(), calls.function("pairing", ControlBodies.createInvite()).orRefuse(),
        ).orRefuse()
        Invite(row.code, "https://$inviteLinkHost/i/${row.code}", row.expiresAt)
            .also { memory.of(me).lastInvite = it }
    }

    override suspend fun cancelInvite(): Outcome<Unit, PartnerError> = outcome {
        val me = user()
        endMine(me, "pending")
        memory.of(me).lastInvite = null
    }

    override suspend fun lookUpInvite(code: String): Outcome<String, PartnerError> = outcome { lookUp(code) }

    override suspend fun acceptInvite(code: String): Outcome<FriendSummary, PartnerError> = outcome {
        val me = user()
        val names = memory.of(me).inviterNames
        val typed = InviteCode.normalise(code)
        val name = names[typed] ?: lookUp(typed)
        val accepted = calls.decode(
            AcceptedRow.serializer(),
            calls.function("pairing", ControlBodies.accept(typed), CallContext.INVITE_CODE, name).orRefuse(),
        ).orRefuse()
        names.remove(typed)
        // The pairing stands now; a failure from here on must not look like a failed accept.
        val row = outcome { friendRows() }.valueOrNull?.firstOrNull { it.partnershipId == accepted.partnershipId }
        row?.toSummary(emptyList(), emptyList())
            ?: FriendSummary(accepted.partnershipId, name, accepted.mutual, modulesOn = 0, openAlerts = 0)
    }

    override suspend fun unpair(): Outcome<Unit, PartnerError> = outcome { endMine(user(), "active") }

    override suspend fun stopSupporting(friend: UUID): Outcome<Unit, PartnerError> = outcome {
        user()
        // Not there any more: ended by them, or by an earlier try.
        friendRows().firstOrNull { it.userId == friend }?.let { endPairing(it.partnershipId) }
    }

    override suspend fun notices(): Outcome<List<PartnerNotice>, PartnerError> = outcome {
        user()
        calls.decodeList(NoticeRow.serializer(), calls.rpc("list_partner_notices", ControlBodies.EMPTY).orRefuse())
            .orRefuse()
            // A kind this build does not know would show the wrong sentence.
            .filter { it.kind == "partner_unpaired" }
            .map {
                if (!isDisplayName(it.counterpartName)) refuse(PartnerError.Server)
                PartnerNotice(it.id, it.counterpartName, it.occurredAt)
            }
            .sortedWith(PartnerNotice.newestFirst)
    }

    override suspend fun dismissNotice(id: UUID): Outcome<Unit, PartnerError> =
        rpcDone("dismiss_partner_notice", ControlBodies.notice(id))

    // Partner-back and the Requests list

    override suspend fun pendingPartnerBack(): Outcome<List<PartnerBackRequest>, PartnerError> = outcome {
        val askers = memory.of(user()).askerNames
        calls.decodeList(PartnerBackRow.serializer(), calls.rpc("pending_partner_back", ControlBodies.EMPTY).orRefuse())
            .orRefuse()
            .map {
                val direction = when (it.direction) {
                    "incoming" -> PartnerBackRequest.Direction.INCOMING
                    "outgoing" -> PartnerBackRequest.Direction.OUTGOING
                    else -> refuse(PartnerError.Server)
                }
                if (direction == PartnerBackRequest.Direction.INCOMING) askers[it.requestId] = it.displayName
                PartnerBackRequest(it.requestId, direction, it.displayName, it.createdAt, it.expiresAt)
            }
    }

    override suspend fun requestPartnerBack(friend: UUID): Outcome<PartnerBackRequest, PartnerError> = outcome {
        user()
        val row = friendRow(friend)
        val created = calls.decode(
            PartnerBackCreatedRow.serializer(),
            calls.function("pairing", ControlBodies.requestBack(row.partnershipId), CallContext.REQUEST_BACK)
                .orRefuse(),
        ).orRefuse()
        PartnerBackRequest(
            created.requestId, PartnerBackRequest.Direction.OUTGOING, row.displayName, now(), created.expiresAt,
        )
    }

    override suspend fun respondPartnerBack(id: UUID, accept: Boolean): Outcome<Unit, PartnerError> = outcome {
        val askers = memory.of(user()).askerNames
        calls.function(
            "pairing", ControlBodies.respondBack(id, accept), CallContext.RESPOND_BACK, askers[id].orEmpty(),
        ).orRefuse()
        askers.remove(id)
    }

    override suspend fun cancelPartnerBack(id: UUID): Outcome<Unit, PartnerError> =
        functionDone("pairing", ControlBodies.cancelBack(id), CallContext.RESPOND_BACK)

    override suspend fun incomingRequests(): Outcome<List<PartnerRequest>, PartnerError> = outcome {
        user()
        val friends = friendRows().associateBy { it.userId }
        if (friends.isEmpty()) return@outcome emptyList()
        openRequests().mapNotNull { row -> friends[row.requesterId]?.let(row::toPartnerRequest) }
    }

    // As somebody's partner

    override suspend fun overview(friend: UUID): Outcome<FriendOverview, PartnerError> = outcome {
        user()
        val row = friendRow(friend)
        val modules = moduleRows(friend)
        val month = calls.decodeList(
            CountRow.serializer(), calls.rpc("unlock_request_counts", ControlBodies.user(friend)).orRefuse(),
        ).orRefuse().filter { it.windowDays == COUNT_WINDOW_DAYS }
        FriendOverview(
            friend = row.toSummary(modules, tamperRows(friend)),
            lastCheckIn = row.lastCheckInAt,
            thresholdHours = row.thresholdHours,
            sharing = row.toSharing(modules),
            openRequest = openRequests().firstOrNull { it.requesterId == friend }?.toPartnerRequest(row),
            counts30Days = UnlockCounts(
                requests = month.sumOf { it.requested },
                approvals = month.sumOf { it.approved },
                denials = month.sumOf { it.denied },
            ),
            hardMoments30Days = row.sosCount ?: 0,
        )
    }

    override suspend fun answer(request: UUID, answer: RequestAnswer): Outcome<Unit, PartnerError> {
        val body = when (answer) {
            is RequestAnswer.Approve -> ControlBodies.approve(request, answer.minutes)
            RequestAnswer.Deny -> ControlBodies.deny(request)
        }
        return functionDone("unlock-respond", body, CallContext.ANSWER)
    }

    override suspend fun alerts(friend: UUID): Outcome<List<PartnerAlert>, PartnerError> = outcome {
        user()
        alertsOf(friendRow(friend), tamperRows(friend))
    }

    // My own requests

    override suspend fun createUnlockRequest(
        payload: UnlockRequestPayload,
    ): Outcome<OutgoingUnlockRequest, PartnerError> = outcome {
        newRequest(WireJson.encode(UnlockRequestPayload.serializer(), payload)).toOutgoing()
            ?: refuse(PartnerError.Server)
    }

    override suspend fun unlockRequest(id: UUID): Outcome<OutgoingUnlockRequest, PartnerError> = outcome {
        val row = calls.decodeList(
            RequestRow.serializer(), calls.read("unlock_requests", "select" to "*", "id" to "eq.$id").orRefuse(),
        ).orRefuse().firstOrNull() ?: refuse(PartnerError.NotFound)
        row.toOutgoing() ?: refuse(PartnerError.Server)
    }

    override suspend fun withdrawUnlockRequest(id: UUID): Outcome<Unit, PartnerError> = withdraw(id)

    override suspend fun createWeakeningRequest(payload: WeakeningRequestPayload): Outcome<UUID, PartnerError> =
        outcome { newRequest(WireJson.encode(WeakeningRequestPayload.serializer(), payload)).id }

    override suspend fun weakeningRequestStatus(id: UUID): Outcome<WeakeningRequestStatus, PartnerError> = outcome {
        val row = calls.decodeList(
            StatusRow.serializer(),
            calls.read("unlock_requests", "select" to "id,status", "id" to "eq.$id").orRefuse(),
        ).orRefuse().firstOrNull() ?: refuse(PartnerError.RequestClosed)
        when (row.status) {
            "pending" -> WeakeningRequestStatus.PENDING
            "approved" -> WeakeningRequestStatus.APPROVED
            "denied" -> WeakeningRequestStatus.DENIED
            "cancelled" -> WeakeningRequestStatus.WITHDRAWN
            else -> WeakeningRequestStatus.EXPIRED
        }
    }

    override suspend fun withdrawWeakeningRequest(id: UUID): Outcome<Unit, PartnerError> = withdraw(id)

    override suspend fun sendHardMoment(): Outcome<Unit, PartnerError> =
        functionDone("sos", ControlBodies.EMPTY, CallContext.SOS)

    // What this phone reports

    override suspend fun sendHeartbeat(payload: HeartbeatPayload): Outcome<Unit, PartnerError> =
        functionDone("heartbeat", WireJson.encode(HeartbeatPayload.serializer(), payload))

    override suspend fun reportTamper(event: TamperEventPayload): Outcome<Unit, PartnerError> =
        functionDone("tamper-report", WireJson.encode(TamperEventPayload.serializer(), event))

    override suspend fun hasTamperReport(event: TamperEventPayload): Outcome<Boolean, PartnerError> = outcome {
        // As it was sent: whole seconds.
        val sent = tamperReport(WireJson.encode(TamperEventPayload.serializer(), event))
        val rows = calls.decode(
            JsonArray.serializer(),
            calls.read(
                "tamper_events", "select" to TAMPER_REPORT_COLUMNS, "kind" to "eq.${event.kind.code}",
                "detected_at" to "eq.${event.detectedAt.truncatedTo(ChronoUnit.SECONDS)}",
            ).orRefuse(),
        ).orRefuse()
        // Two modules can be weakened in the same second, so the rest has to match too.
        rows.any { tamperReport(it.toString()) == sent }
    }

    private fun tamperReport(json: String): TamperEventPayload? =
        AnswerJson.decodeOrNull(TamperEventPayload.serializer(), json)

    override suspend fun publishModuleStates(states: List<ModuleStatePayload>): Outcome<Unit, PartnerError> =
        rpcDone("publish_module_states", ControlBodies.modules(states))

    override suspend fun publishStreakCounts(snapshot: StreakCountSnapshot): Outcome<Unit, PartnerError> = outcome {
        // Out of range: the server would refuse the whole call.
        val counts = snapshot.payloads(user().userId).getOrElse { refuse(PartnerError.Server) }
        calls.rpc("publish_streak_counts", ControlBodies.counts(counts)).orRefuse()
    }

    // Parts of the calls above

    private suspend fun OutcomeScope<PartnerError>.user(): AuthUser = calls.user().orRefuse()

    private suspend fun OutcomeScope<PartnerError>.lookUp(code: String): String {
        val typed = InviteCode.normalise(code)
        if (!InviteCode.isComplete(typed)) refuse(PartnerError.InvalidCode)
        val memory = memory.of(user())
        val isMine = memory.lastInvite?.let { it.code == typed && it.expiresAt > now() } ?: false
        if (isMine) refuse(PartnerError.OwnInvite)
        val found = calls.decode(
            LookupRow.serializer(),
            calls.function("pairing", ControlBodies.lookUp(typed), CallContext.INVITE_CODE).orRefuse(),
        ).orRefuse()
        // A squad code: the screen asks SquadService.lookUpInvite first, which knows both.
        if (found.kind == "squad") refuse(PartnerError.Server)
        memory.inviterNames[typed] = found.displayName
        return when (found.status) {
            "ok" -> found.displayName
            "self_pairing" -> refuse(PartnerError.OwnInvite)
            "inviter_has_partner" -> refuse(PartnerError.AlreadyPaired(found.displayName))
            "partner_limit" -> refuse(PartnerError.PartnerCap)
            else -> refuse(PartnerError.Server)
        }
    }

    private suspend fun OutcomeScope<PartnerError>.endMine(me: AuthUser, status: String) {
        val mine = calls.decodeList(
            IdRow.serializer(),
            calls.read(
                "partnerships",
                "select" to "id", "requester_id" to "eq.${me.userId}", "status" to "eq.$status",
            ).orRefuse(),
        ).orRefuse()
        mine.forEach { endPairing(it.id) }
    }

    private suspend fun OutcomeScope<PartnerError>.endPairing(id: UUID) {
        calls.function("pairing", ControlBodies.endPairing(id)).orRefuse()
    }

    /** The server shows my own profile and those of active partners only. */
    private suspend fun OutcomeScope<PartnerError>.nameOf(person: UUID): String = calls.decodeList(
        ProfileRow.serializer(),
        calls.read("profiles", "select" to "id,display_name", "id" to "in.($person)").orRefuse(),
    ).orRefuse().firstOrNull { it.id == person }?.displayName.orEmpty()

    private suspend fun OutcomeScope<PartnerError>.friendRows(): List<OverviewRow> =
        calls.decodeList(OverviewRow.serializer(), calls.rpc("partner_overview", ControlBodies.EMPTY).orRefuse())
            .orRefuse()

    private suspend fun OutcomeScope<PartnerError>.friendRow(friend: UUID): OverviewRow =
        friendRows().firstOrNull { it.userId == friend } ?: refuse(PartnerError.NotFound)

    private suspend fun OutcomeScope<PartnerError>.moduleRows(friend: UUID): List<ModuleRow> =
        calls.decodeList(ModuleRow.serializer(), calls.rpc("partner_modules", ControlBodies.user(friend)).orRefuse())
            .orRefuse()

    private suspend fun OutcomeScope<PartnerError>.tamperRows(friend: UUID): List<TamperRow> = calls.decodeList(
        TamperRow.serializer(),
        calls.rpc("partner_tamper_events", ControlBodies.user(friend, TAMPER_ROWS)).orRefuse(),
    ).orRefuse()

    /** Never from the table: this RPC leaves the module out when the friend does not share kinds (PA-8). */
    private suspend fun OutcomeScope<PartnerError>.openRequests(): List<RequestRow> {
        val time = now()
        return calls.decodeList(
            RequestRow.serializer(), calls.rpc("partner_requests", ControlBodies.EMPTY).orRefuse(),
        ).orRefuse().filter { it.status == "pending" && it.expiresAt > time }
    }

    private suspend fun OutcomeScope<PartnerError>.newRequest(body: String): RequestRow =
        calls.decode(RequestCreatedRow.serializer(), calls.function("unlock-request", body).orRefuse())
            .orRefuse().request

    private suspend fun withdraw(id: UUID): Outcome<Unit, PartnerError> = outcome {
        val row = calls.decode(
            WithdrawnRow.serializer(), calls.rpc("withdraw_request", ControlBodies.withdraw(id)).orRefuse(),
        ).orRefuse()
        if (!row.ok || row.id != id || row.status != "cancelled") refuse(PartnerError.Server)
    }

    private suspend fun rpcDone(name: String, body: String): Outcome<Unit, PartnerError> = outcome {
        calls.rpc(name, body).orRefuse()
    }

    private suspend fun functionDone(
        name: String,
        body: String,
        context: CallContext = CallContext.GENERAL,
    ): Outcome<Unit, PartnerError> = outcome { calls.function(name, body, context).orRefuse() }

    override fun toString(): String = "LivePartnerService"

    private companion object {
        const val TAMPER_ROWS = 50

        /** The fields of a report, as `TamperEventPayload` names them. */
        const val TAMPER_REPORT_COLUMNS = "kind,detected_at,module_kind,module_slot,weaken_change,level_from," +
            "level_to,effective_at,mismatch_count"
        const val COUNT_WINDOW_DAYS = 30
    }
}
