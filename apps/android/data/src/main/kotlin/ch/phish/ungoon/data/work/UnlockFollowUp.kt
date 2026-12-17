package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.state.closed
import java.time.Duration
import java.time.Instant
import java.util.UUID

/** What came of applying an approval. */
sealed interface ApprovalResult {
    /** Store both, then open the module. */
    data class Opened(val request: OutgoingUnlockRequest, val runtime: ModuleRuntime) : ApprovalResult

    /** The server does not say "approved" (any more). Store [request]. */
    data class NotApproved(val request: OutgoingUnlockRequest) : ApprovalResult

    /** Approved, but too late or not valid yet. */
    data class NotValid(val request: OutgoingUnlockRequest, val error: RuleError) : ApprovalResult

    /** The server could not be asked: nothing opens. */
    data class NotConfirmed(val error: PartnerError) : ApprovalResult
}

/**
 * UR-3: a push or an old screen never opens anything. Before an approval is applied, the request is read from the
 * server once more, and the approval is taken from that row.
 */
class UnlockFollowUp(private val read: suspend (UUID) -> Outcome<OutgoingUnlockRequest, PartnerError>) {
    /** The request as the server has it now. Gone there = nobody will answer it. */
    suspend fun refresh(request: OutgoingUnlockRequest): Outcome<OutgoingUnlockRequest, PartnerError> =
        when (val row = read(request.id)) {
            is Outcome.Success -> Outcome.Success(request.updated(row.value))
            is Outcome.Refused -> when (row.error) {
                PartnerError.NotFound, PartnerError.RequestClosed ->
                    Outcome.Success(request.closed(UnlockRequestStatus.EXPIRED))
                else -> row
            }
        }

    /** [now]: trusted time, asked after the server has answered. */
    suspend fun apply(
        request: OutgoingUnlockRequest,
        module: Module,
        runtime: ModuleRuntime,
        now: () -> Instant,
    ): ApprovalResult {
        val confirmed = refresh(request).getOrElse { return ApprovalResult.NotConfirmed(it) }
        val approval = confirmed.pendingGrant ?: return ApprovalResult.NotApproved(confirmed)
        val opened = runtime.receiveGrant(approval, module)
            .getOrElse { return ApprovalResult.NotValid(confirmed, it) }
            .applyGrant(module, now())
            .getOrElse { return ApprovalResult.NotValid(confirmed, it) }
        val grant = opened.grant ?: return ApprovalResult.NotApproved(confirmed)
        val recorded = confirmed.recordApplied(grant).getOrElse { return ApprovalResult.NotValid(confirmed, it) }
        return ApprovalResult.Opened(recorded, opened)
    }

    companion object {
        /** S9 in front: how often the server is asked, without a push. */
        val pollEvery: Duration = Duration.ofSeconds(5)

        fun shouldPoll(request: OutgoingUnlockRequest, now: Instant): Boolean =
            request.phase(now) is UnlockRequestPhase.Waiting
    }
}
