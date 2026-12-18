package ch.phish.ungoon.state

import ch.phish.ungoon.blocking.api.movedUpTo
import ch.phish.ungoon.core.privacy.UnlockRequestPayload
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.UnlockRequestLimit
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.core.rules.UnlockRequestPolicy
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.data.work.ApprovalResult
import ch.phish.ungoon.data.work.UnlockFollowUp
import java.time.Instant
import java.util.UUID

/** S8: why nothing was sent. */
sealed interface SendProblem {
    /** No module or no partner any more. */
    data object NotAvailable : SendProblem
    data class LimitReached(val limit: UnlockRequestLimit) : SendProblem

    /** Nothing is queued: "Try again" sends once. */
    data object Offline : SendProblem
    data object Failed : SendProblem
}

/** S9-Approved: what came of applying the partner's yes. */
enum class ApplyResult {
    OPENED,

    /** Answered too late to use it. "Ask again". */
    STALE,

    /** The server does not say "approved" (any more). */
    NOT_APPROVED,

    /** No connection to make sure, or the block did not lift. The approval stays for its 10 min: "Try again". */
    TRY_AGAIN,
}

/**
 * S8, S9 (UR-1 … UR-5): my requests to my partner, one per module. Only the module, its level, minutes and a preset
 * reason are sent. A push or an old screen never opens anything: before an approval is applied, the server is asked.
 */
class UnlockRequests internal constructor(
    private val services: Services,
    private val device: DeviceState,
    private val people: PeopleState,
    private val sharing: Sharing,
) {
    private val followUp = UnlockFollowUp(services.partners::unlockRequest)
    private val applying = mutableSetOf<ModuleSlot>()

    fun request(slot: ModuleSlot): OutgoingUnlockRequest? = device.snapshot?.unlockRequests?.get(slot)

    fun slot(id: UUID): ModuleSlot? = device.snapshot?.unlockRequests?.values?.firstOrNull { it.id == id }?.slot

    /** P9: what is still on its way. */
    val open: List<OutgoingUnlockRequest>
        get() = device.snapshot?.unlockRequests.orEmpty().values
            .filter { it.phase(device.now()).isInFlight }.sortedByDescending { it.sentAt }

    val limit: UnlockRequestLimit?
        get() = UnlockRequestPolicy.limit(device.snapshot?.unlockHistory.orEmpty(), device.now())

    suspend fun send(
        slot: ModuleSlot,
        minutes: Int,
        reason: UnlockPresetReason?,
    ): Outcome<OutgoingUnlockRequest, SendProblem> {
        val module = device.snapshot?.module(slot)
        if (module == null || !people.now.hasPartner) return Outcome.Refused(SendProblem.NotAvailable)
        limit?.let { return Outcome.Refused(SendProblem.LimitReached(it)) }
        val payload = UnlockRequestPayload.make(slot, module.level, minutes, reason)
            .getOrElse { return Outcome.Refused(SendProblem.NotAvailable) }
        sharing.gate.clear(setOf(slot.kind)).getOrElse { error ->
            return Outcome.Refused(if (error == PartnerError.Offline) SendProblem.Offline else SendProblem.Failed)
        }
        val request = services.partners.createUnlockRequest(payload).getOrElse { error ->
            return Outcome.Refused(
                when (error) {
                    PartnerError.Offline -> SendProblem.Offline
                    is PartnerError.RateLimited -> SendProblem.LimitReached(
                        UnlockRequestPolicy.limit(
                            device.snapshot?.unlockHistory.orEmpty(), device.now(), error.retryAt,
                        ),
                    )
                    else -> SendProblem.Failed
                },
            )
        }
        val now = device.now()
        device.update {
            it.copy(
                unlockRequests = it.unlockRequests + (slot to request),
                unlockHistory = UnlockRequestPolicy.replacing(it.unlockHistory, request.historyRecord, now),
            )
        }
        return Outcome.Success(request)
    }

    /**
     * S9 in front (every 5 s while waiting), a push, and every return to the app: reads the row and applies an
     * approval at once, so the 10 min are not lost.
     */
    suspend fun check(slot: ModuleSlot): Outcome<UnlockRequestPhase?, PartnerError> {
        val local = request(slot) ?: return Outcome.Success(null)
        if (local.status == UnlockRequestStatus.PENDING) {
            val fresh = followUp.refresh(local).getOrElse { return Outcome.Refused(it) }
            // Withdrawn or replaced meanwhile: an old answer must not win.
            if (request(slot)?.let { it.id == local.id && it.status == UnlockRequestStatus.PENDING } == true) store(fresh)
        }
        if (phase(slot) is UnlockRequestPhase.Approved) apply(slot)
        return Outcome.Success(phase(slot))
    }

    fun phase(slot: ModuleSlot): UnlockRequestPhase? = request(slot)?.phase(device.now())

    /** S9-Approved "Try again". */
    suspend fun apply(slot: ModuleSlot): ApplyResult {
        val request = request(slot) ?: return ApplyResult.NOT_APPROVED
        if (!applying.add(slot)) return ApplyResult.TRY_AGAIN
        return try {
            applyOnce(request)
        } finally {
            applying -= slot
        }
    }

    private suspend fun applyOnce(request: OutgoingUnlockRequest): ApplyResult {
        val snapshot = device.snapshot ?: return ApplyResult.TRY_AGAIN
        val module = snapshot.module(request.slot) ?: return ApplyResult.NOT_APPROVED
        val runtime = snapshot.runtime(request.slot, device.now(), device.calendar())
        return when (val confirmed = followUp.apply(request, module, runtime, device::now)) {
            is ApprovalResult.NotConfirmed -> ApplyResult.TRY_AGAIN
            is ApprovalResult.NotApproved -> {
                store(confirmed.request)
                ApplyResult.NOT_APPROVED
            }
            is ApprovalResult.NotValid -> {
                store(confirmed.request)
                // "In the future" is a few seconds of clock difference: it works a moment later.
                if (phase(request.slot) is UnlockRequestPhase.Approved) ApplyResult.TRY_AGAIN else ApplyResult.STALE
            }
            is ApprovalResult.Opened -> {
                store(confirmed.request.withoutGrant(request))
                lift(confirmed.request)
            }
        }
    }

    /** Works the approval out once more inside the change: the counters may have moved while the server was asked. */
    private suspend fun lift(confirmed: OutgoingUnlockRequest): ApplyResult {
        val slot = confirmed.slot
        val result = device.changeBlocking(isOpen = true) { snapshot, moment ->
            val module = snapshot.module(slot)
            val stored = snapshot.unlockRequests[slot]?.takeIf { it.id == confirmed.id }
            val approval = stored?.pendingGrant
            if (module == null || approval == null) return@changeBlocking null
            val runtime = snapshot.runtimeNow(slot, moment).receiveGrant(approval, module).valueOrNull
                ?.applyGrant(module, moment.now)?.valueOrNull ?: return@changeBlocking null
            val applied = runtime.grant?.let { stored.recordApplied(it).valueOrNull } ?: return@changeBlocking null
            snapshot.withRuntime(slot, runtime).copy(
                unlockRequests = snapshot.unlockRequests + (slot to applied),
                timeReference = snapshot.timeReference.movedUpTo(moment.reading),
            )
        }
        return when (result) {
            EditResult.DONE -> ApplyResult.OPENED
            EditResult.REFUSED -> if (phase(slot) is UnlockRequestPhase.Active) ApplyResult.OPENED else ApplyResult.STALE
            EditResult.NOT_SAVED, EditResult.NOT_LIFTED -> ApplyResult.TRY_AGAIN
        }
    }

    /** Null = withdrawn, or answered just before: look at [phase]. */
    suspend fun withdraw(slot: ModuleSlot): PartnerError? {
        val request = request(slot)?.takeIf { it.status == UnlockRequestStatus.PENDING } ?: return null
        val error = services.partners.withdrawUnlockRequest(request.id).errorOrNull
        if (error == PartnerError.RequestClosed) return check(slot).errorOrNull
        if (error != null) return error
        if (request(slot)?.id == request.id) store(request.ended(UnlockRequestStatus.CANCELLED))
        return null
    }

    /** S9 was closed after the end. */
    suspend fun acknowledge(slot: ModuleSlot) {
        if (phase(slot)?.isFinished != true) return
        device.update { it.copy(unlockRequests = it.unlockRequests - slot) }
    }

    /** A push about a request this phone does not have (state restored, other phone). Null = not for here. */
    suspend fun adopt(id: UUID): Outcome<ModuleSlot?, PartnerError> {
        slot(id)?.let { known ->
            check(known).errorOrNull?.let { return Outcome.Refused(it) }
            return Outcome.Success(known)
        }
        val server = services.partners.unlockRequest(id).getOrElse { return Outcome.Refused(it) }
        val newer = request(server.slot)?.let { it.sentAt > server.sentAt } == true
        if (newer || device.snapshot?.module(server.slot) == null) return Outcome.Success(null)
        // This phone already had it and closed S9 on it: an old push must not apply the same yes a second time. The
        // server keeps no "applied" mark, the history line here does.
        val record = server.historyRecord
        val known = device.snapshot?.unlockHistory.orEmpty()
            .firstOrNull { it.slot == record.slot && it.sentAt == record.sentAt && it.kind == record.kind }
        if (known != null && known.status != UnlockRequestStatus.PENDING) return Outcome.Success(null)
        if (known == null) device.update { it.copy(unlockHistory = it.unlockHistory + record) }
        store(server)
        if (phase(server.slot) is UnlockRequestPhase.Approved) apply(server.slot)
        return Outcome.Success(server.slot)
    }

    internal suspend fun refresh() {
        val stored = device.snapshot?.unlockRequests.orEmpty()
        if (stored.isEmpty()) return
        if (people.now.isKnown && !people.now.hasPartner) {
            cancelPending()
            return
        }
        stored.keys.sorted().forEach { check(it) }
    }

    /** Unpaired: nobody will answer (PA-5). */
    internal suspend fun cancelPending() {
        device.snapshot?.unlockRequests.orEmpty().values
            .filter { it.status == UnlockRequestStatus.PENDING }
            .forEach { store(it.ended(UnlockRequestStatus.CANCELLED)) }
    }

    /** The request and its line in the history (UR-6). */
    private suspend fun store(request: OutgoingUnlockRequest) {
        device.update { it.withRequest(request) }
    }

    private fun DeviceSnapshot.withRequest(request: OutgoingUnlockRequest) = copy(
        unlockRequests = unlockRequests + (request.slot to request),
        unlockHistory = unlockHistory.map {
            val isSame = it.slot == request.slot && it.sentAt == request.sentAt &&
                it.kind == request.historyRecord.kind
            if (isSame) it.copy(status = request.status) else it
        },
    )

    private fun OutgoingUnlockRequest.ended(status: UnlockRequestStatus) =
        updated(serverRow(status, grantedMinutes, respondedAt))

    /** The server's answer as it came, before this phone applied it. */
    private fun OutgoingUnlockRequest.withoutGrant(before: OutgoingUnlockRequest) =
        before.updated(serverRow(status, grantedMinutes, respondedAt))

    private fun OutgoingUnlockRequest.serverRow(
        status: UnlockRequestStatus,
        grantedMinutes: Int?,
        respondedAt: Instant?,
    ) = OutgoingUnlockRequest(id, slot, requestedMinutes, reason, sentAt, expiresAt, status, grantedMinutes, respondedAt)
}
