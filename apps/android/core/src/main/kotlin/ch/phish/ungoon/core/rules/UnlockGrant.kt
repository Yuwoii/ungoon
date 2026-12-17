package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable
import java.time.Duration
import java.time.Instant

/**
 * UR-3: a partner's approval, limited in time.
 *
 * - It has to be applied within 10 min of [approvedAt], otherwise it expires unused.
 * - An approval more than 2 min ahead of trusted time (wrong clock, old or forged value) is refused.
 * - Once applied, the module is open from [appliedAt] for [minutes], then blocked again.
 * - It opens a Lockdown module even during a lock period (brief D5) and never changes the module's settings.
 *
 * Stored state with a length nobody can ask for fails to decode (`IllegalArgumentException`).
 */
@Serializable
@ConsistentCopyVisibility
data class UnlockGrant private constructor(
    val slot: ModuleSlot,
    @Serializable(with = InstantSerializer::class) val approvedAt: Instant,
    val minutes: Int,
    @Serializable(with = InstantSerializer::class) val appliedAt: Instant? = null,
) {
    sealed interface State {
        data class AwaitingApply(val applyBy: Instant) : State
        data class Active(val until: Instant) : State
        data object ExpiredUnused : State
        data object Ended : State
    }

    init {
        require(minutes in RuleConstants.unlockDurationsMinutes) { "invalid unlock duration (UR-1)" }
    }

    val applyBy: Instant get() = approvedAt + RuleConstants.unlockApprovalApplyWindow

    /** When an applied approval ends; null before it is applied. */
    val endsAt: Instant? get() = appliedAt?.plus(Duration.ofMinutes(minutes.toLong()))

    fun state(now: Instant): State {
        val end = endsAt
        return when {
            appliedAt == null || end == null ->
                if (now <= applyBy) State.AwaitingApply(applyBy) else State.ExpiredUnused
            now >= appliedAt && now < end -> State.Active(end)
            else -> State.Ended
        }
    }

    fun isActive(now: Instant): Boolean = state(now) is State.Active

    /** UR-3: opens now ([now] = trusted time). */
    fun apply(now: Instant): RuleOutcome<UnlockGrant> = when {
        appliedAt != null -> refuse(RuleError.ApprovalAlreadyApplied)
        Duration.between(now, approvedAt) > RuleConstants.unlockApprovalMaxSkew ->
            refuse(RuleError.ApprovalTimeInFuture)
        now > applyBy -> refuse(RuleError.ApprovalExpiredUnused)
        else -> Outcome.Success(copy(appliedAt = now))
    }

    companion object {
        fun make(slot: ModuleSlot, approvedAt: Instant, minutes: Int): RuleOutcome<UnlockGrant> =
            if (minutes in RuleConstants.unlockDurationsMinutes) {
                Outcome.Success(UnlockGrant(slot, approvedAt, minutes))
            } else {
                refuse(RuleError.InvalidUnlockDuration)
            }
    }
}
