package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable
import java.time.Instant
import java.util.UUID

/**
 * UR-1 … UR-5 (S9): the user's own unlock request as this phone follows it: the server's row, plus the approval once
 * it was applied here. One per module. It never names an app or a site (brief D7).
 */
@Serializable
@ConsistentCopyVisibility
data class OutgoingUnlockRequest private constructor(
    @Serializable(with = UuidSerializer::class) val id: UUID,
    val slot: ModuleSlot,
    val requestedMinutes: Int,
    @Serializable(with = UnlockPresetReasonSerializer::class) val reason: UnlockPresetReason? = null,
    @Serializable(with = InstantSerializer::class) val sentAt: Instant,
    /** UR-4: 30 min after [sentAt], as the server set it. */
    @Serializable(with = InstantSerializer::class) val expiresAt: Instant,
    val status: UnlockRequestStatus = UnlockRequestStatus.PENDING,
    /** "Approve for…" (UR-2); null = as asked. */
    val grantedMinutes: Int? = null,
    /** When the partner answered (the approval time of UR-3). */
    @Serializable(with = InstantSerializer::class) val respondedAt: Instant? = null,
    /** UR-3: the approval as applied on this phone. The server never knows about it. */
    val grant: UnlockGrant? = null,
) {
    constructor(
        id: UUID,
        slot: ModuleSlot,
        requestedMinutes: Int,
        reason: UnlockPresetReason?,
        sentAt: Instant,
        expiresAt: Instant? = null,
        status: UnlockRequestStatus = UnlockRequestStatus.PENDING,
        grantedMinutes: Int? = null,
        respondedAt: Instant? = null,
    ) : this(
        id, slot, requestedMinutes, reason, sentAt, expiresAt ?: (sentAt + RuleConstants.unlockRequestExpiry),
        status, grantedMinutes, respondedAt, grant = null,
    )

    val approvedMinutes: Int get() = grantedMinutes ?: requestedMinutes

    /**
     * UR-3: the approval waiting to be applied; null when there is none, it was applied, or its length is not allowed.
     * Without an answer time the send time counts, so the 10 min to apply it can only get shorter.
     */
    val pendingGrant: UnlockGrant?
        get() {
            if (status != UnlockRequestStatus.APPROVED || grant != null) return null
            return UnlockGrant.make(slot, respondedAt ?: sentAt, approvedMinutes).valueOrNull
        }

    /** The UR-6 history entry. */
    val historyRecord: UnlockRequestRecord get() = UnlockRequestRecord(slot, requestedMinutes, sentAt, status)

    /**
     * Takes over the server's newer row. Another id is ignored, and so is an old answer after the approval was
     * applied.
     */
    fun updated(server: OutgoingUnlockRequest): OutgoingUnlockRequest {
        if (server.id != id || grant != null) return this
        return copy(
            status = server.status,
            grantedMinutes = server.grantedMinutes,
            respondedAt = server.respondedAt,
        )
    }

    /** UR-3: keeps the approval this phone applied. */
    fun recordApplied(applied: UnlockGrant): RuleOutcome<OutgoingUnlockRequest> = when {
        applied.slot != slot -> refuse(RuleError.GrantForOtherModule)
        applied.appliedAt == null || status != UnlockRequestStatus.APPROVED ->
            refuse(RuleError.ApprovalExpiredUnused)
        else -> Outcome.Success(copy(grant = applied))
    }

    /** S9: what to show at trusted time [now]. */
    fun phase(now: Instant): UnlockRequestPhase {
        val end = grant?.endsAt
        if (grant != null && end != null) {
            return if (grant.isActive(now)) {
                UnlockRequestPhase.Active(end, grant.minutes)
            } else {
                UnlockRequestPhase.Ended(end)
            }
        }
        return when (status) {
            // The server expires it after 30 min; the phone does not wait for that to say "No answer".
            UnlockRequestStatus.PENDING ->
                if (now >= expiresAt) UnlockRequestPhase.NoAnswer else UnlockRequestPhase.Waiting(expiresAt)
            UnlockRequestStatus.APPROVED -> approvedPhase(now)
            UnlockRequestStatus.DENIED -> UnlockRequestPhase.Denied
            UnlockRequestStatus.EXPIRED -> UnlockRequestPhase.NoAnswer
            UnlockRequestStatus.CANCELLED -> UnlockRequestPhase.Withdrawn
        }
    }

    private fun approvedPhase(now: Instant): UnlockRequestPhase {
        val pending = pendingGrant
        val state = pending?.state(now)
        return if (state is UnlockGrant.State.AwaitingApply) {
            UnlockRequestPhase.Approved(pending.minutes, state.applyBy)
        } else {
            UnlockRequestPhase.ApprovalStale(respondedAt ?: sentAt)
        }
    }
}

/** S9 · Unlock status. [stateId] is the wireframe name, for tests and previews. */
sealed interface UnlockRequestPhase {
    val stateId: String

    data class Waiting(val expiresAt: Instant) : UnlockRequestPhase {
        override val stateId get() = "S9-Waiting"
    }

    /** The partner said yes; this phone has to apply it by [applyBy] (UR-3). */
    data class Approved(val minutes: Int, val applyBy: Instant) : UnlockRequestPhase {
        override val stateId get() = "S9-Approved"
    }

    data class Active(val until: Instant, val minutes: Int) : UnlockRequestPhase {
        override val stateId get() = "S9-Active"
    }

    /** Blocked again since [at]. */
    data class Ended(val at: Instant) : UnlockRequestPhase {
        override val stateId get() = "S9-Ended"
    }

    data object Denied : UnlockRequestPhase {
        override val stateId get() = "S9-Denied"
    }

    /** UR-4, UR-5: 30 min without an answer. Nothing opened. */
    data object NoAnswer : UnlockRequestPhase {
        override val stateId get() = "S9-NoAnswer"
    }

    /** Approved at [approvedAt] but not applied within 10 min (UR-3). */
    data class ApprovalStale(val approvedAt: Instant) : UnlockRequestPhase {
        override val stateId get() = "S9-ApprovalStale"
    }

    /** Taken back by the user, or cancelled by a newer request or by unpairing. */
    data object Withdrawn : UnlockRequestPhase {
        override val stateId get() = "S9-Withdrawn"
    }

    /** Still on its way: the block screen says "Request sent at …" and a new one would replace it. */
    val isInFlight: Boolean get() = this is Waiting || this is Approved

    /** Nothing more will happen; the user only has to see it. */
    val isFinished: Boolean get() = !isInFlight && this !is Active
}
