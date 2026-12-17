package ch.phish.ungoon.data.squad

import ch.phish.ungoon.core.privacy.SquadAction
import ch.phish.ungoon.core.privacy.SquadCheckInPayload
import ch.phish.ungoon.core.privacy.SquadCheerPayload
import ch.phish.ungoon.core.privacy.SquadStatsPayload
import ch.phish.ungoon.core.privacy.WireJson
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.core.rules.map
import ch.phish.ungoon.core.rules.withCode
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.core.squads.SquadRules
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.data.net.HttpAnswer
import ch.phish.ungoon.data.net.SupabaseClient
import ch.phish.ungoon.data.net.TransportError
import ch.phish.ungoon.data.outcome
import ch.phish.ungoon.data.partner.InviteCode
import ch.phish.ungoon.data.wire.AnswerJson
import ch.phish.ungoon.data.wire.ControlBodies
import ch.phish.ungoon.data.wire.InviteRow
import ch.phish.ungoon.data.wire.LookupRow
import ch.phish.ungoon.data.wire.SquadCheckedInRow
import ch.phish.ungoon.data.wire.SquadOverviewRow
import ch.phish.ungoon.data.wire.SquadSharingRow
import kotlinx.serialization.KSerializer
import java.time.Instant
import java.util.UUID

/** [now] is trusted time. */
class LiveSquadService(private val client: SupabaseClient, private val now: () -> Instant) : SquadService {
    override suspend fun overview(): Outcome<SquadOverview?, SquadError> {
        val body = when (val answer = checked(client.rpc("squad_overview", ControlBodies.EMPTY))) {
            is Outcome.Success -> answer.value
            is Outcome.Refused ->
                return if (answer.error == SquadError.NotInSquad) Outcome.Success(null) else answer
        }
        return decode(SquadOverviewRow.serializer(), body).map { it.toOverview() }
    }

    override suspend fun lookUpInvite(code: String): Outcome<InviteLookup, SquadError> = outcome {
        val typed = InviteCode.normalise(code)
        if (!InviteCode.isComplete(typed)) refuse(SquadError.InvalidCode)
        val body = checked(client.function("pairing", ControlBodies.lookUp(typed)), isCode = true).orRefuse()
        val row = decode(LookupRow.serializer(), body).orRefuse()
        when {
            row.kind != "squad" -> InviteLookup.Partner(row.displayName)
            row.status == "in_squad" -> InviteLookup.SquadWhileInSquad(row.displayName)
            else -> InviteLookup.Squad(row.displayName)
        }
    }

    override suspend fun create(): Outcome<Unit, SquadError> = done(ControlBodies.squad(SquadAction.CREATE))

    override suspend fun createInvite(): Outcome<SquadInvite, SquadError> = outcome {
        val body = squad(ControlBodies.squad(SquadAction.INVITE)).orRefuse()
        val row = decode(InviteRow.serializer(), body).orRefuse()
        SquadInvite(row.code, row.expiresAt)
    }

    override suspend fun join(code: String): Outcome<Unit, SquadError> {
        val typed = InviteCode.normalise(code)
        if (!InviteCode.isComplete(typed)) return Outcome.Refused(SquadError.InvalidCode)
        return done(ControlBodies.joinSquad(typed), isCode = true)
    }

    override suspend fun leave(): Outcome<Unit, SquadError> = done(ControlBodies.squad(SquadAction.LEAVE))

    override suspend fun remove(member: UUID): Outcome<Unit, SquadError> =
        done(ControlBodies.squad(SquadAction.REMOVE, member))

    override suspend fun checkIn(payload: SquadCheckInPayload): Outcome<Boolean, SquadError> = outcome {
        val body = squad(WireJson.encode(SquadCheckInPayload.serializer(), payload)).orRefuse()
        decode(SquadCheckedInRow.serializer(), body).orRefuse().moodShared
    }

    override suspend fun setSharing(
        shareStreak: Boolean?,
        shareAnswer: Boolean?,
    ): Outcome<SquadSharing, SquadError> = outcome {
        val body = squad(ControlBodies.squadSharing(shareStreak, shareAnswer)).orRefuse()
        val row = decode(SquadSharingRow.serializer(), body).orRefuse()
        SquadSharing(row.shareStreak, row.shareAnswer)
    }

    override suspend fun cheer(payload: SquadCheerPayload): Outcome<Unit, SquadError> =
        done(WireJson.encode(SquadCheerPayload.serializer(), payload))

    override suspend fun block(member: UUID): Outcome<Unit, SquadError> =
        done(ControlBodies.squad(SquadAction.BLOCK, member))

    override suspend fun unblock(member: UUID): Outcome<Unit, SquadError> =
        done(ControlBodies.squad(SquadAction.UNBLOCK, member))

    override suspend fun publishStats(payload: SquadStatsPayload): Outcome<Unit, SquadError> =
        checked(client.rpc("publish_squad_stats", WireJson.encode(SquadStatsPayload.serializer(), payload))).map { }

    private suspend fun squad(body: String, isCode: Boolean = false): Outcome<String, SquadError> =
        checked(client.function("squad", body), isCode)

    private suspend fun done(body: String, isCode: Boolean = false): Outcome<Unit, SquadError> =
        squad(body, isCode).map { }

    private fun checked(
        answer: Outcome<HttpAnswer, TransportError>,
        isCode: Boolean = false,
    ): Outcome<String, SquadError> {
        val http = answer.getOrElse { return Outcome.Refused(it.toSquadError()) }
        return if (http.isSuccess) Outcome.Success(http.body) else Outcome.Refused(http.toSquadError(now(), isCode))
    }

    private fun <T> decode(serializer: KSerializer<T>, body: String): Outcome<T, SquadError> =
        AnswerJson.decodeOrNull(serializer, body)?.let { Outcome.Success(it) } ?: Outcome.Refused(SquadError.Server)

    override fun toString(): String = "LiveSquadService"
}

private fun roleFromWire(code: String): SquadRole = SquadRole.entries.withCode(code) ?: SquadRole.MEMBER

private fun SquadOverviewRow.toOverview() = SquadOverview(
    phase = SquadPhase.entries.withCode(state) ?: SquadRules.phase(memberCount),
    myRole = roleFromWire(role),
    memberCount = memberCount,
    streakWeeks = streakWeeks,
    bestStreakWeeks = bestStreakWeeks,
    lastCompleteWeek = lastCompleteWeek?.let(LocalDay::fromWire),
    nextOwnerId = nextOwnerId,
    members = members.map {
        SquadMemberSummary(
            id = it.userId,
            displayName = it.displayName,
            role = roleFromWire(it.role),
            isMe = it.isMe,
            checkedIn = it.checkedIn,
            mood = it.mood?.let { code -> SquadWeekMood.entries.withCode(code) },
            overallStreak = it.overallCurrent,
            needsEncouragement = it.needsEncouragement ?: false,
        )
    },
)
