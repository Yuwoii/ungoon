package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.rules.DecisionContext
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.UnlockDecision
import ch.phish.ungoon.core.rules.UnlockEngine
import java.time.Instant

/** What the block screen says below its title (S1 … S3). Stays on the phone. */
sealed interface ShieldSubtitleState {
    /** Nothing special: [ShieldCopyRules.plainSubtitle]. */
    data object Plain : ShieldSubtitleState

    /** "No opens left today", until that day ends. */
    data class CapReached(val until: Instant) : ShieldSubtitleState

    /** "Today's minutes are used", until that day ends. */
    data class AllowanceUsed(val until: Instant) : ShieldSubtitleState

    /** "Locked until 3 Mar, 14:00". */
    data class LockedUntil(val until: Instant) : ShieldSubtitleState

    /** "Request sent at 14:02", until the request expires unanswered (UR-4). */
    data class RequestPending(val sentAt: Instant) : ShieldSubtitleState

    /** The state as it may be shown at [now]: one whose time has passed reads as [Plain]. */
    fun effective(now: Instant): ShieldSubtitleState {
        val end = when (this) {
            Plain -> return this
            is CapReached -> until
            is AllowanceUsed -> until
            is LockedUntil -> until
            is RequestPending -> sentAt + RuleConstants.unlockRequestExpiry
        }
        return if (now >= end) Plain else this
    }

    companion object {
        /** [runtime] should already be rolled over to today; [requestSentAt] = a partner request in flight. */
        fun current(
            module: Module,
            runtime: ModuleRuntime,
            context: DecisionContext,
            requestSentAt: Instant? = null,
        ): ShieldSubtitleState {
            val dayEnd = runtime.dayEndsAt ?: context.calendar.start(runtime.usage.day.next())
            fun locked(until: Instant?) = requestSentAt?.let(::RequestPending) ?: until?.let(::LockedUntil) ?: Plain
            return when (val decision = UnlockEngine.decide(module, runtime, context)) {
                is UnlockDecision.DailyLimitReached -> CapReached(dayEnd)
                is UnlockDecision.LockedRequestPartner -> locked(decision.lockedUntil)
                is UnlockDecision.LockedNoPartner -> locked(decision.lockedUntil)
                is UnlockDecision.Cooldown, is UnlockDecision.ReasonRequired ->
                    if (hasUsedAllowance(module, runtime)) AllowanceUsed(dayEnd) else Plain
                is UnlockDecision.Open, is UnlockDecision.Pause -> Plain
            }
        }

        private fun hasUsedAllowance(module: Module, runtime: ModuleRuntime) = module.level == Level.COMMIT &&
            module.commit.allowanceMinutes > 0 && runtime.allowanceRemainingMinutes(module) == 0
    }
}
