package ch.phish.ungoon.data.fake

import ch.phish.ungoon.core.privacy.HeartbeatPayload
import ch.phish.ungoon.core.privacy.ModuleStatePayload
import ch.phish.ungoon.core.privacy.StreakCountSnapshot
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.privacy.UnlockRequestPayload
import ch.phish.ungoon.core.privacy.WeakeningRequestPayload
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.UnlockCounts
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.data.OutcomeScope
import ch.phish.ungoon.data.outcome
import ch.phish.ungoon.data.partner.FriendOverview
import ch.phish.ungoon.data.partner.FriendSharing
import ch.phish.ungoon.data.partner.FriendSummary
import ch.phish.ungoon.data.partner.Invite
import ch.phish.ungoon.data.partner.InviteCode
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerAlert
import ch.phish.ungoon.data.partner.PartnerBackRequest
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerNotice
import ch.phish.ungoon.data.partner.PartnerRequest
import ch.phish.ungoon.data.partner.PartnerService
import ch.phish.ungoon.data.partner.RequestAnswer
import ch.phish.ungoon.data.partner.RetryWindows
import ch.phish.ungoon.data.partner.WeakeningRequestStatus
import java.time.Duration
import java.time.Instant
import java.util.UUID

/**
 * For previews and tests: the partner side in memory, with the server's limits where a screen shows them. State is set
 * directly; everything that would be sent is recorded. Not for calls from several threads.
 */
class FakePartnerService(var now: () -> Instant = Instant::now) : PartnerService {
    // Script
    var isSignedIn = true
    var isOffline = false

    /** The next call fails with this, once. */
    var nextError: PartnerError? = null
    var partner: MyPartner = MyPartner.None
    var friendList: List<FriendSummary> = emptyList()
    val overviews = mutableMapOf<UUID, FriendOverview>()
    val alertFeed = mutableMapOf<UUID, List<PartnerAlert>>()
    val requestsToMe = mutableListOf<PartnerRequest>()
    var noticeList: List<PartnerNotice> = emptyList()
    val backRequests = mutableListOf<PartnerBackRequest>()

    /** Codes of other people → their name. */
    val knownInvites = mutableMapOf("K7P2XQ9M" to "Alex")

    // What was sent
    val heartbeats = mutableListOf<HeartbeatPayload>()
    val tamperEvents = mutableListOf<TamperEventPayload>()

    /** A report arrives, but the phone never hears so. */
    var losesTamperAnswers = false

    /** Something else that happens while a report or a check-in is on its way. Once. */
    var duringReport: (suspend () -> Unit)? = null
    var duringHeartbeat: (suspend () -> Unit)? = null

    /** Runs at each read of an own unlock request, before the answer: the time the call takes on a real network. */
    var duringUnlockRead: (suspend () -> Unit)? = null
    val unlockPayloads = mutableListOf<UnlockRequestPayload>()
    val weakeningPayloads = mutableListOf<WeakeningRequestPayload>()
    val moduleStates = mutableListOf<List<ModuleStatePayload>>()
    val streakCounts = mutableListOf<StreakCountSnapshot>()
    val hardMoments = mutableListOf<Instant>()
    val answers = mutableMapOf<UUID, RequestAnswer>()

    private val myRequests = mutableMapOf<UUID, OutgoingUnlockRequest>()
    private val weakenings = mutableMapOf<UUID, WeakeningRequestStatus>()

    // Pairing

    override suspend fun myPartner(): Outcome<MyPartner, PartnerError> = call {
        val current = partner
        if (current is MyPartner.InviteOpen && current.invite.expiresAt <= now()) partner = MyPartner.None
        partner
    }

    override suspend fun friends(): Outcome<List<FriendSummary>, PartnerError> = call { friendList }

    override suspend fun createInvite(): Outcome<Invite, PartnerError> = call {
        if (partner is MyPartner.Paired) refuse(PartnerError.Server)
        Invite(MY_CODE, "https://example.invalid/i/$MY_CODE", now() + Duration.ofHours(24))
            .also { partner = MyPartner.InviteOpen(it) }
    }

    override suspend fun cancelInvite(): Outcome<Unit, PartnerError> = call {
        if (partner is MyPartner.InviteOpen) partner = MyPartner.None
    }

    /** Somebody takes my invite. */
    fun acceptMyInvite(name: String) {
        partner = MyPartner.Paired(name, now(), isMutual = false)
    }

    override suspend fun lookUpInvite(code: String): Outcome<String, PartnerError> = call { nameFor(code) }

    override suspend fun acceptInvite(code: String): Outcome<FriendSummary, PartnerError> = call {
        val name = nameFor(code)
        if (friendList.size >= MAX_FRIENDS) refuse(PartnerError.PartnerCap)
        knownInvites -= InviteCode.normalise(code)
        FriendSummary(UUID.randomUUID(), name, isMutual = false, modulesOn = 0, openAlerts = 0)
            .also { friendList = friendList + it }
    }

    private fun OutcomeScope<PartnerError>.nameFor(code: String): String {
        val typed = InviteCode.normalise(code)
        if ((partner as? MyPartner.InviteOpen)?.invite?.code == typed) refuse(PartnerError.OwnInvite)
        return knownInvites[typed] ?: refuse(PartnerError.InvalidCode)
    }

    override suspend fun unpair(): Outcome<Unit, PartnerError> = call {
        if (partner is MyPartner.Paired) {
            partner = MyPartner.None
            closePending()
        }
    }

    /** My partner ends it: I get the notice (PA-5). */
    fun partnerLeaves() {
        val paired = partner as? MyPartner.Paired ?: return
        partner = MyPartner.None
        closePending()
        noticeList = noticeList + PartnerNotice(UUID.randomUUID(), paired.displayName, now())
    }

    private fun closePending() {
        myRequests.replaceAll { _, request ->
            if (request.status == UnlockRequestStatus.PENDING) {
                request.answered(UnlockRequestStatus.CANCELLED)
            } else {
                request
            }
        }
        weakenings.replaceAll { _, status ->
            if (status == WeakeningRequestStatus.PENDING) WeakeningRequestStatus.WITHDRAWN else status
        }
    }

    override suspend fun stopSupporting(friend: UUID): Outcome<Unit, PartnerError> = call {
        friendList = friendList.filterNot { it.id == friend }
    }

    override suspend fun notices(): Outcome<List<PartnerNotice>, PartnerError> =
        call { noticeList.sortedWith(PartnerNotice.newestFirst) }

    override suspend fun dismissNotice(id: UUID): Outcome<Unit, PartnerError> = call {
        if (noticeList.none { it.id == id }) refuse(PartnerError.NotFound)
        noticeList = noticeList.filterNot { it.id == id }
    }

    // Partner-back and the Requests list

    override suspend fun pendingPartnerBack(): Outcome<List<PartnerBackRequest>, PartnerError> =
        call { backRequests.toList() }

    override suspend fun requestPartnerBack(friend: UUID): Outcome<PartnerBackRequest, PartnerError> = call {
        val person = friendList.firstOrNull { it.id == friend } ?: refuse(PartnerError.NotFound)
        if (person.isMutual) refuse(PartnerError.AlreadyMutual)
        if (partner is MyPartner.Paired) refuse(PartnerError.OwnPartnerExists)
        PartnerBackRequest(
            UUID.randomUUID(), PartnerBackRequest.Direction.OUTGOING, person.displayName, now(),
            now() + Duration.ofDays(7),
        ).also { backRequests += it }
    }

    override suspend fun respondPartnerBack(id: UUID, accept: Boolean): Outcome<Unit, PartnerError> =
        call { closeBack(id) }

    override suspend fun cancelPartnerBack(id: UUID): Outcome<Unit, PartnerError> = call { closeBack(id) }

    private fun OutcomeScope<PartnerError>.closeBack(id: UUID) {
        if (!backRequests.removeAll { it.id == id }) refuse(PartnerError.RequestClosed)
    }

    override suspend fun incomingRequests(): Outcome<List<PartnerRequest>, PartnerError> =
        call { requestsToMe.filter { it.expiresAt > now() } }

    // As somebody's partner

    override suspend fun overview(friend: UUID): Outcome<FriendOverview, PartnerError> = call {
        val person = friendList.firstOrNull { it.id == friend } ?: refuse(PartnerError.NotFound)
        overviews[friend] ?: FriendOverview(
            person, lastCheckIn = null, thresholdHours = 36,
            sharing = FriendSharing.OverallOnly(isProtected = false, modulesOn = person.modulesOn, bestStreak = 0),
            openRequest = null, counts30Days = UnlockCounts(), hardMoments30Days = 0,
        )
    }

    override suspend fun answer(request: UUID, answer: RequestAnswer): Outcome<Unit, PartnerError> = call {
        if (!requestsToMe.removeAll { it.id == request }) refuse(PartnerError.RequestClosed)
        answers[request] = answer
    }

    override suspend fun alerts(friend: UUID): Outcome<List<PartnerAlert>, PartnerError> = call {
        if (friendList.none { it.id == friend }) refuse(PartnerError.NotFound)
        alertFeed[friend].orEmpty()
    }

    // My own requests

    override suspend fun createUnlockRequest(
        payload: UnlockRequestPayload,
    ): Outcome<OutgoingUnlockRequest, PartnerError> = call {
        if (partner !is MyPartner.Paired) refuse(PartnerError.Server)
        myRequests.values.maxOfOrNull { it.sentAt }?.let {
            val next = it + RetryWindows.tooSoon
            if (now() < next) refuse(PartnerError.RateLimited(next))
        }
        unlockPayloads += payload
        OutgoingUnlockRequest(
            UUID.randomUUID(), payload.module.slot ?: refuse(PartnerError.Server), payload.requestedMinutes,
            payload.reasonCode, now(),
        ).also { myRequests[it.id] = it }
    }

    /** My partner answers; [minutes] null = as asked. */
    fun answerMine(id: UUID, isApproved: Boolean, minutes: Int? = null) {
        val status = if (isApproved) UnlockRequestStatus.APPROVED else UnlockRequestStatus.DENIED
        myRequests.computeIfPresent(id) { _, request -> request.answered(status, minutes) }
    }

    private fun OutgoingUnlockRequest.answered(status: UnlockRequestStatus, minutes: Int? = null) =
        OutgoingUnlockRequest(id, slot, requestedMinutes, reason, sentAt, expiresAt, status, minutes, now())

    override suspend fun unlockRequest(id: UUID): Outcome<OutgoingUnlockRequest, PartnerError> {
        duringUnlockRead?.invoke()
        return call { myRequests[id] ?: refuse(PartnerError.NotFound) }
    }

    override suspend fun withdrawUnlockRequest(id: UUID): Outcome<Unit, PartnerError> = call {
        val request = myRequests[id] ?: refuse(PartnerError.NotFound)
        if (request.status != UnlockRequestStatus.PENDING) refuse(PartnerError.RequestClosed)
        myRequests[id] = request.answered(UnlockRequestStatus.CANCELLED)
    }

    override suspend fun createWeakeningRequest(payload: WeakeningRequestPayload): Outcome<UUID, PartnerError> =
        call {
            weakeningPayloads += payload
            UUID.randomUUID().also { weakenings[it] = WeakeningRequestStatus.PENDING }
        }

    fun answerWeakening(id: UUID, status: WeakeningRequestStatus) {
        weakenings.computeIfPresent(id) { _, _ -> status }
    }

    override suspend fun weakeningRequestStatus(id: UUID): Outcome<WeakeningRequestStatus, PartnerError> =
        call { weakenings[id] ?: refuse(PartnerError.RequestClosed) }

    override suspend fun withdrawWeakeningRequest(id: UUID): Outcome<Unit, PartnerError> = call {
        if (weakenings[id] != WeakeningRequestStatus.PENDING) refuse(PartnerError.RequestClosed)
        weakenings[id] = WeakeningRequestStatus.WITHDRAWN
    }

    override suspend fun sendHardMoment(): Outcome<Unit, PartnerError> = call {
        hardMoments.lastOrNull()?.let {
            val next = it + RetryWindows.tooSoon
            if (now() < next) refuse(PartnerError.RateLimited(next))
        }
        hardMoments += now()
    }

    // What this phone reports

    override suspend fun sendHeartbeat(payload: HeartbeatPayload): Outcome<Unit, PartnerError> =
        call { heartbeats += payload }.also {
            val meanwhile = duringHeartbeat
            duringHeartbeat = null
            meanwhile?.invoke()
        }

    override suspend fun reportTamper(event: TamperEventPayload): Outcome<Unit, PartnerError> =
        call {
            tamperEvents += event
            if (losesTamperAnswers) refuse(PartnerError.Offline)
        }.also {
            val meanwhile = duringReport
            duringReport = null
            meanwhile?.invoke()
        }

    override suspend fun hasTamperReport(event: TamperEventPayload): Outcome<Boolean, PartnerError> =
        call { event in tamperEvents }

    override suspend fun publishModuleStates(states: List<ModuleStatePayload>): Outcome<Unit, PartnerError> =
        call { moduleStates += states }

    override suspend fun publishStreakCounts(snapshot: StreakCountSnapshot): Outcome<Unit, PartnerError> =
        call { streakCounts += snapshot }

    private inline fun <T> call(work: OutcomeScope<PartnerError>.() -> T): Outcome<T, PartnerError> = outcome {
        nextError?.let {
            nextError = null
            refuse(it)
        }
        if (isOffline) refuse(PartnerError.Offline)
        if (!isSignedIn) refuse(PartnerError.NotSignedIn)
        work()
    }

    private companion object {
        const val MY_CODE = "Q4ZK8M2T"
        const val MAX_FRIENDS = 5
    }
}
