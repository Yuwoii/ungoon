package ch.phish.ungoon.data.partner

import ch.phish.ungoon.core.privacy.HeartbeatPayload
import ch.phish.ungoon.core.privacy.ModuleStatePayload
import ch.phish.ungoon.core.privacy.StreakCountSnapshot
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.privacy.UnlockRequestPayload
import ch.phish.ungoon.core.privacy.WeakeningRequestPayload
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.Outcome
import java.util.UUID

/**
 * All about partners that goes over the network. Every argument that leaves the phone is a payload of `:core`, an
 * id, an invite code or a switch; there is no method that takes free text, an app or a site (brief D7).
 */
interface PartnerService {
    // Pairing (P1, P3, P4, P8)

    suspend fun myPartner(): Outcome<MyPartner, PartnerError>

    suspend fun friends(): Outcome<List<FriendSummary>, PartnerError>

    /** P3. A new code ends the one before. The server keeps only its hash, so it is shown until the app restarts. */
    suspend fun createInvite(): Outcome<Invite, PartnerError>

    suspend fun cancelInvite(): Outcome<Unit, PartnerError>

    /** P4: the inviter's name. */
    suspend fun lookUpInvite(code: String): Outcome<String, PartnerError>

    suspend fun acceptInvite(code: String): Outcome<FriendSummary, PartnerError>

    /** PA-5: at once, at any level. The server tells the other person. */
    suspend fun unpair(): Outcome<Unit, PartnerError>

    /** PA-5 from the other side. My own partner stays. */
    suspend fun stopSupporting(friend: UUID): Outcome<Unit, PartnerError>

    /** Mine and not dismissed, newest first. */
    suspend fun notices(): Outcome<List<PartnerNotice>, PartnerError>

    suspend fun dismissNotice(id: UUID): Outcome<Unit, PartnerError>

    // Partner-back (PA-7) and the Requests list (UR-7)

    suspend fun pendingPartnerBack(): Outcome<List<PartnerBackRequest>, PartnerError>

    suspend fun requestPartnerBack(friend: UUID): Outcome<PartnerBackRequest, PartnerError>

    suspend fun respondPartnerBack(id: UUID, accept: Boolean): Outcome<Unit, PartnerError>

    suspend fun cancelPartnerBack(id: UUID): Outcome<Unit, PartnerError>

    suspend fun incomingRequests(): Outcome<List<PartnerRequest>, PartnerError>

    // As somebody's partner (P5, P6, P7)

    suspend fun overview(friend: UUID): Outcome<FriendOverview, PartnerError>

    suspend fun answer(request: UUID, answer: RequestAnswer): Outcome<Unit, PartnerError>

    suspend fun alerts(friend: UUID): Outcome<List<PartnerAlert>, PartnerError>

    // My own requests (S8, S9, M7). Offline they fail; they are never kept to be sent later.

    suspend fun createUnlockRequest(payload: UnlockRequestPayload): Outcome<OutgoingUnlockRequest, PartnerError>

    /** UR-3: the row from the server; a push alone never opens anything. */
    suspend fun unlockRequest(id: UUID): Outcome<OutgoingUnlockRequest, PartnerError>

    suspend fun withdrawUnlockRequest(id: UUID): Outcome<Unit, PartnerError>

    suspend fun createWeakeningRequest(payload: WeakeningRequestPayload): Outcome<UUID, PartnerError>

    suspend fun weakeningRequestStatus(id: UUID): Outcome<WeakeningRequestStatus, PartnerError>

    suspend fun withdrawWeakeningRequest(id: UUID): Outcome<Unit, PartnerError>

    /** X5: who and when only (SO-4). */
    suspend fun sendHardMoment(): Outcome<Unit, PartnerError>

    // What this phone reports (TA-1, TA-2, PA-4, ST-3)

    suspend fun sendHeartbeat(payload: HeartbeatPayload): Outcome<Unit, PartnerError>

    suspend fun reportTamper(event: TamperEventPayload): Outcome<Unit, PartnerError>

    /** Does the server have this report? Asked before one is sent again whose answer never came. */
    suspend fun hasTamperReport(event: TamperEventPayload): Outcome<Boolean, PartnerError>

    /** Replaces the whole set; an empty list deletes it. */
    suspend fun publishModuleStates(states: List<ModuleStatePayload>): Outcome<Unit, PartnerError>

    /** Replaces the whole set. Refused without a partner of my own. */
    suspend fun publishStreakCounts(snapshot: StreakCountSnapshot): Outcome<Unit, PartnerError>
}
