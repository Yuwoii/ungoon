package ch.phish.ungoon.state

import ch.phish.ungoon.core.privacy.WeakeningRequestPayload
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleEditClassifier
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.PartnerRequestKind
import ch.phish.ungoon.core.rules.UnlockRequestLimit
import ch.phish.ungoon.core.rules.UnlockRequestPolicy
import ch.phish.ungoon.core.rules.UnlockRequestRecord
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.WeakeningRequestStatus
import ch.phish.ungoon.data.state.OpenWeakeningRequest

/** The answer to a weakening request as M7 shows it. */
enum class WeakeningAnswer {
    /** No open request (any more), or the module was changed meanwhile: nothing was applied. */
    NONE,
    PENDING,

    /** Approved and done. */
    APPLIED,

    /** Approved, but the phone could not save or apply it. The request is still there: "Try again". */
    NOT_APPLIED,
    DENIED,
    EXPIRED,
}

/** LV-11 "Ask partner": one open request per module. [Modules] applies what was approved. */
class WeakeningRequests internal constructor(
    private val services: Services,
    private val device: DeviceState,
    private val people: PeopleState,
    private val sharing: Sharing,
) {
    /** Set by [Modules]: applies an approved change. */
    internal var apply: suspend (OpenWeakeningRequest) -> EditResult = { EditResult.REFUSED }

    /** M7 for exactly this edit: shows "Sent" again instead of asking twice. */
    fun open(current: Module, proposed: Module, isDelete: Boolean): OpenWeakeningRequest? =
        request(current.id)?.takeIf { it.base == current && it.proposed == proposed && it.isDelete == isDelete }

    fun request(slot: ModuleSlot): OpenWeakeningRequest? = device.snapshot?.weakeningRequests?.get(slot)

    /** S8-LimitReached, as far as this phone knows; the server decides. */
    val limit: UnlockRequestLimit?
        get() = UnlockRequestPolicy.limit(
            device.snapshot?.unlockHistory.orEmpty(), device.now(), PartnerRequestKind.WEAKENING,
        )

    /** Never queued: offline it fails and the person tries again. Only the kind of change is sent. */
    suspend fun ask(
        current: Module,
        proposed: Module,
        isDelete: Boolean = false,
    ): Outcome<OpenWeakeningRequest, PartnerError> {
        limit?.let { return Outcome.Refused(PartnerError.RateLimited(it.retryAt)) }
        val change = if (isDelete) WeakeningReason.DELETE_MODULE else mainChange(current, proposed)
        val payload = WeakeningRequestPayload.make(
            current.id, current.level, change,
            levelTo = proposed.level.takeIf { change == WeakeningReason.LOWER_LEVEL },
        ).getOrElse { return Outcome.Refused(PartnerError.Server) }
        // The overall view has to be written first (PA-8): the error is the one of that write.
        sharing.gate.clear(setOf(current.kind)).getOrElse { return Outcome.Refused(it) }
        val id = services.partners.createWeakeningRequest(payload).getOrElse { error ->
            if (error !is PartnerError.RateLimited) return Outcome.Refused(error)
            val limit = UnlockRequestPolicy.limit(
                device.snapshot?.unlockHistory.orEmpty(), device.now(), error.retryAt, PartnerRequestKind.WEAKENING,
            )
            return Outcome.Refused(PartnerError.RateLimited(limit.retryAt))
        }
        close(current.id)
        val now = device.now()
        val open = OpenWeakeningRequest(id, current, proposed, isDelete, now)
        val record = UnlockRequestRecord(current.id, requestedMinutes = 0, sentAt = now, kind = PartnerRequestKind.WEAKENING)
        device.update {
            it.copy(
                weakeningRequests = it.weakeningRequests + (current.id to open),
                unlockHistory = UnlockRequestPolicy.replacing(it.unlockHistory, record, now),
            )
        }
        return Outcome.Success(open)
    }

    /** "Check for an answer", a push, and every return to the app. A push alone changes nothing. */
    suspend fun check(slot: ModuleSlot): Outcome<WeakeningAnswer, PartnerError> {
        val open = request(slot) ?: return Outcome.Success(WeakeningAnswer.NONE)
        when (open.state) {
            OpenWeakeningRequest.State.DENIED -> return Outcome.Success(WeakeningAnswer.DENIED)
            OpenWeakeningRequest.State.EXPIRED -> return Outcome.Success(WeakeningAnswer.EXPIRED)
            OpenWeakeningRequest.State.PENDING -> Unit
        }
        val status = services.partners.weakeningRequestStatus(open.id).getOrElse { error ->
            if (error != PartnerError.RequestClosed) return Outcome.Refused(error)
            WeakeningRequestStatus.EXPIRED
        }
        // Closed, replaced or unpaired while the server was asked.
        if (request(slot)?.id != open.id) return Outcome.Success(WeakeningAnswer.NONE)
        return Outcome.Success(
            when (status) {
                WeakeningRequestStatus.PENDING -> WeakeningAnswer.PENDING
                WeakeningRequestStatus.APPROVED -> when (apply(open)) {
                    EditResult.DONE, EditResult.NOT_LIFTED -> WeakeningAnswer.APPLIED
                    EditResult.REFUSED -> WeakeningAnswer.NONE
                    EditResult.NOT_SAVED -> WeakeningAnswer.NOT_APPLIED
                }
                WeakeningRequestStatus.DENIED -> {
                    setState(open, OpenWeakeningRequest.State.DENIED)
                    WeakeningAnswer.DENIED
                }
                WeakeningRequestStatus.EXPIRED, WeakeningRequestStatus.WITHDRAWN -> {
                    setState(open, OpenWeakeningRequest.State.EXPIRED)
                    WeakeningAnswer.EXPIRED
                }
            },
        )
    }

    /** "Withdraw". An edit of the module and "Wait 24 hours instead" end the request in the same save ([Modules]). */
    suspend fun close(slot: ModuleSlot) {
        val open = request(slot) ?: return
        device.update { it.copy(weakeningRequests = it.weakeningRequests - slot) }
        withdraw(open)
    }

    /** It is gone here. Without an answer it runs out on the server by itself; this phone no longer follows it. */
    internal suspend fun withdraw(open: OpenWeakeningRequest?) {
        if (open?.state == OpenWeakeningRequest.State.PENDING) services.partners.withdrawWeakeningRequest(open.id)
    }

    /** M7-Denied or M7-Expired was seen. */
    suspend fun acknowledge(slot: ModuleSlot) {
        if (request(slot)?.state.let { it == null || it == OpenWeakeningRequest.State.PENDING }) return
        device.update { it.copy(weakeningRequests = it.weakeningRequests - slot) }
    }

    internal suspend fun refresh() {
        val open = device.snapshot?.weakeningRequests.orEmpty()
        if (open.isEmpty()) return
        if (people.now.isKnown && !people.now.hasPartner) {
            forget()
            return
        }
        open.keys.sorted().forEach { check(it) }
    }

    /** The module changed under it: an approval is never applied over newer settings. */
    internal suspend fun forgetOne(open: OpenWeakeningRequest) {
        device.update {
            if (it.weakeningRequests[open.slot]?.id == open.id) {
                it.copy(weakeningRequests = it.weakeningRequests - open.slot)
            } else {
                it
            }
        }
    }

    /** Unpaired: nobody will answer. */
    internal suspend fun forget() {
        device.update { it.copy(weakeningRequests = emptyMap()) }
    }

    private suspend fun setState(open: OpenWeakeningRequest, state: OpenWeakeningRequest.State) {
        device.update {
            if (it.weakeningRequests[open.slot]?.id != open.id) return@update it
            it.copy(weakeningRequests = it.weakeningRequests + (open.slot to open.copy(state = state)))
        }
    }

    private fun mainChange(current: Module, proposed: Module): WeakeningReason =
        ModuleEditClassifier.classify(current, proposed).weakenings.firstOrNull()
            ?: if (proposed.level < current.level) WeakeningReason.LOWER_LEVEL else WeakeningReason.REMOVE_TARGETS
}
