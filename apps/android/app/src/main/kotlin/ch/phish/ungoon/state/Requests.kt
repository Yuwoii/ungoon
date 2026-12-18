package ch.phish.ungoon.state

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.partner.FriendOverview
import ch.phish.ungoon.data.partner.FriendSummary
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerAlert
import ch.phish.ungoon.data.partner.PartnerBackRequest
import ch.phish.ungoon.data.partner.PartnerBackRequest.Direction
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerRequest
import ch.phish.ungoon.data.partner.RequestAnswer
import ch.phish.ungoon.data.state.OpenWeakeningRequest
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import java.util.UUID

/** P9. In memory only. A failed read keeps the lists and sets [error] (P9-Offline). */
data class RequestLists(
    /** Friends ask me. */
    val incoming: List<PartnerRequest> = emptyList(),
    val partnerBack: List<PartnerBackRequest> = emptyList(),
    val error: PartnerError? = null,
    /** P1-AskedBack: how my last "be my partner too" ended without a yes. */
    val backEnded: BackEnded? = null,
) {
    data class BackEnded(val name: String, val isExpired: Boolean) {
        override fun toString(): String = "BackEnded(isExpired=$isExpired)"
    }

    val incomingBack: List<PartnerBackRequest> get() = partnerBack.filter { it.direction == Direction.INCOMING }
    val outgoingBack: PartnerBackRequest? get() = partnerBack.firstOrNull { it.direction == Direction.OUTGOING }

    /** The badge of the Partner tab: what **I** have to answer. */
    val toAnswer: Int get() = incoming.size + incomingBack.size

    override fun toString(): String = "RequestLists(incoming=${incoming.size}, back=${partnerBack.size})"
}

/** P5, P6, P7, P9 and partner-back (PA-7, UR-7): what friends ask me, and what I see of them. */
class Requests internal constructor(
    private val services: Services,
    private val device: DeviceState,
    private val people: PeopleState,
    private val modules: Modules,
    private val unlocks: UnlockRequests,
    private val partners: Partners,
) {
    private val mutable = MutableStateFlow(RequestLists())
    val state: StateFlow<RequestLists> = mutable.asStateFlow()

    /** P9 "Mine". */
    val myUnlocks: List<OutgoingUnlockRequest> get() = unlocks.open
    val myWeakenings: List<OpenWeakeningRequest>
        get() = device.snapshot?.weakeningRequests.orEmpty().values
            .filter { it.state == OpenWeakeningRequest.State.PENDING }.sortedByDescending { it.sentAt }

    /** P1 shows the row whenever a request can exist. */
    val isShown: Boolean get() = people.now.isSignedIn && (people.now.hasPartner || people.now.friends.isNotEmpty())

    suspend fun refresh() {
        if (!isShown) {
            clear()
            return
        }
        val asked = state.value.outgoingBack
        val back = services.partners.pendingPartnerBack().getOrElse { return failed(it) }
        val incoming = if (people.now.friends.isEmpty()) {
            emptyList()
        } else {
            services.partners.incomingRequests().getOrElse { return failed(it) }
        }
        mutable.update { it.copy(incoming = incoming, partnerBack = back, error = null) }
        if (asked != null && state.value.outgoingBack == null) noteBackEnded(asked)
    }

    private fun failed(error: PartnerError) = mutable.update { it.copy(error = error) }

    /** The server does not say declined or expired, so the time decides. Mutual now = accepted, nothing to say. */
    private fun noteBackEnded(asked: PartnerBackRequest) {
        val friend = people.now.friends.firstOrNull { it.displayName == asked.displayName } ?: return
        if (friend.isMutual) return
        val ended = RequestLists.BackEnded(asked.displayName, isExpired = device.now() >= asked.expiresAt)
        mutable.update { it.copy(backEnded = ended) }
    }

    fun backEndedSeen() = mutable.update { it.copy(backEnded = null) }

    internal fun clear() = mutable.update { RequestLists() }

    // PA-7

    fun offersPartnerBack(friend: FriendSummary): Boolean = people.now.isKnown && !friend.isMutual &&
        people.now.partner == MyPartner.None && state.value.outgoingBack == null

    suspend fun askPartnerBack(friend: UUID): Outcome<PartnerBackRequest, PartnerError> =
        services.partners.requestPartnerBack(friend).alsoDone { request ->
            mutable.update { now ->
                val others = now.partnerBack.filterNot { it.id == request.id || it.direction == Direction.OUTGOING }
                now.copy(partnerBack = listOf(request) + others, backEnded = null)
            }
        }

    suspend fun cancelPartnerBack(): Outcome<Unit, PartnerError> {
        val request = state.value.outgoingBack ?: return Outcome.ok
        val error = services.partners.cancelPartnerBack(request.id).errorOrNull
        // Already gone there: gone here too.
        if (error != null && error != PartnerError.RequestClosed && error != PartnerError.NotFound) {
            return Outcome.Refused(error)
        }
        dropBack(request.id)
        return Outcome.ok
    }

    suspend fun answerPartnerBack(id: UUID, accept: Boolean): Outcome<Unit, PartnerError> {
        val name = state.value.partnerBack.firstOrNull { it.id == id }?.displayName.orEmpty()
        services.partners.respondPartnerBack(id, accept).errorOrNull?.let { error ->
            if (error == PartnerError.RequestClosed) dropBack(id)
            val named = if (error is PartnerError.AlreadyPaired && error.name.isNullOrEmpty()) {
                PartnerError.AlreadyPaired(name)
            } else {
                error
            }
            return Outcome.Refused(named)
        }
        dropBack(id)
        if (accept) partners.refresh()
        return Outcome.ok
    }

    private fun dropBack(id: UUID) =
        mutable.update { now -> now.copy(partnerBack = now.partnerBack.filterNot { it.id == id }) }

    // P5, P6, P7

    suspend fun overview(friend: UUID): Outcome<FriendOverview, PartnerError> = services.partners.overview(friend)

    suspend fun alerts(friend: UUID): Outcome<List<PartnerAlert>, PartnerError> = services.partners.alerts(friend)

    suspend fun answer(request: UUID, answer: RequestAnswer): Outcome<Unit, PartnerError> {
        val outcome = services.partners.answer(request, answer)
        val error = outcome.errorOrNull
        if (error == null || error == PartnerError.RequestClosed) {
            mutable.update { now -> now.copy(incoming = now.incoming.filterNot { it.id == request }) }
        }
        return outcome
    }

    /** P6 after a push. Null: answered, expired or withdrawn meanwhile, or no connection. */
    suspend fun find(request: UUID): PartnerRequest? {
        state.value.incoming.firstOrNull { it.id == request }?.let { return it }
        refresh()
        return state.value.incoming.firstOrNull { it.id == request }
    }
}
