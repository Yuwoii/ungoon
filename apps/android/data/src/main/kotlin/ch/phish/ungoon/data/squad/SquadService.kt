package ch.phish.ungoon.data.squad

import ch.phish.ungoon.core.privacy.SquadCheckInPayload
import ch.phish.ungoon.core.privacy.SquadCheerPayload
import ch.phish.ungoon.core.privacy.SquadStatsPayload
import ch.phish.ungoon.core.rules.Outcome
import java.util.UUID

/**
 * Squads (`docs` 11 Squads). What leaves the phone is an invite code, a member's account id, a switch or a payload of
 * `:core`; never a module, a name or a time of day (brief D7).
 */
interface SquadService {
    /** K1. Null = in no squad. */
    suspend fun overview(): Outcome<SquadOverview?, SquadError>

    /** P4: for any code, a partner's too. */
    suspend fun lookUpInvite(code: String): Outcome<InviteLookup, SquadError>

    suspend fun create(): Outcome<Unit, SquadError>

    suspend fun createInvite(): Outcome<SquadInvite, SquadError>

    suspend fun join(code: String): Outcome<Unit, SquadError>

    /** SQ-10: nobody is told. */
    suspend fun leave(): Outcome<Unit, SquadError>

    /** SQ-11: only the owner. */
    suspend fun remove(member: UUID): Outcome<Unit, SquadError>

    /** K4. True when the server kept the mood too (only if I share it, D5). */
    suspend fun checkIn(payload: SquadCheckInPayload): Outcome<Boolean, SquadError>

    /** Null = leave as it is; both null only reads. */
    suspend fun setSharing(shareStreak: Boolean?, shareAnswer: Boolean?): Outcome<SquadSharing, SquadError>

    suspend fun cheer(payload: SquadCheerPayload): Outcome<Unit, SquadError>

    suspend fun block(member: UUID): Outcome<Unit, SquadError>

    suspend fun unblock(member: UUID): Outcome<Unit, SquadError>

    /** SQ-16: the overall streak, after a day closes. */
    suspend fun publishStats(payload: SquadStatsPayload): Outcome<Unit, SquadError>
}
