package ch.phish.ungoon.core.rules

import java.time.Instant

/** Why a target is not blocked. */
enum class OpenReason {
    /** Module off or outside its schedule (SC-1). */
    NOT_SHIELDED,

    /** LV-2: after "Open anyway". */
    NUDGE_SESSION,

    /** LV-4, LV-6. */
    COMMIT_SESSION,

    /** UR-3. */
    PARTNER_GRANT,
}

/** What the block screen shows for a target right now (LV-2 … LV-7, UR-1). */
sealed interface UnlockDecision {
    /** Higher = stricter; picks the winner when an app is in two modules (MO-6). */
    val restrictiveness: Int

    /** UR-1: the block screen offers "Ask partner". */
    val canRequestPartner: Boolean

    val isShielded: Boolean get() = this !is Open

    /** Not blocked; [until] = when the block returns (null = not planned). */
    data class Open(val until: Instant?, val reason: OpenReason) : UnlockDecision {
        override val restrictiveness get() = 0
        override val canRequestPartner get() = false
    }

    /** LV-2: a pause, then "Close" or "Open anyway". */
    data class Pause(val seconds: Int, val opensRemaining: Int) : UnlockDecision {
        override val restrictiveness get() = 1
        override val canRequestPartner get() = false
    }

    /** LV-5: the wait is over; type a reason. */
    data class ReasonRequired(
        val minimumCharacters: Int,
        val allowanceRemainingMinutes: Int,
        override val canRequestPartner: Boolean,
    ) : UnlockDecision {
        override val restrictiveness get() = 2
    }

    /** LV-4: a wait, running or not started yet. No allowance left = the open is a 5 min extension (LV-6). */
    data class Cooldown(
        val remainingSeconds: Int,
        val step: Int,
        val allowanceRemainingMinutes: Int,
        override val canRequestPartner: Boolean,
    ) : UnlockDecision {
        override val restrictiveness get() = 3
    }

    /** LV-3: all opens used; only "Close" and perhaps "Ask partner". */
    data class DailyLimitReached(override val canRequestPartner: Boolean) : UnlockDecision {
        override val restrictiveness get() = 4
    }

    /** LV-7: only the partner can open it; [lockedUntil] = end of an active lock period (LV-8). */
    data class LockedRequestPartner(val lockedUntil: Instant?) : UnlockDecision {
        override val restrictiveness get() = 5
        override val canRequestPartner get() = true
    }

    /** LV-7, LV-12: no partner; only the end of the lock period opens it. */
    data class LockedNoPartner(val lockedUntil: Instant?) : UnlockDecision {
        override val restrictiveness get() = 6
        override val canRequestPartner get() = false
    }
}

/** [now] must be the trusted time (SC-6). */
data class DecisionContext(val now: Instant, val calendar: LocalCalendar, val hasPartner: Boolean)

/** One module with its counters, for a target that is in several modules. */
data class ModuleState(val module: Module, val runtime: ModuleRuntime)

/** The winning module for a target and what it shows. */
data class SlotDecision(val slot: ModuleSlot, val decision: UnlockDecision)

/** Decides what a blocked target shows. Same input, same answer. */
object UnlockEngine {
    /** LV-2 … LV-7, UR-3. [runtime] should already be rolled over to today. */
    fun decide(module: Module, runtime: ModuleRuntime, context: DecisionContext): UnlockDecision {
        val now = context.now
        if (!module.isActive(now, context.calendar)) return UnlockDecision.Open(null, OpenReason.NOT_SHIELDED)
        // An applied approval opens every level, also Lockdown inside a lock period (brief D5).
        (runtime.grant?.state(now) as? UnlockGrant.State.Active)?.let {
            return UnlockDecision.Open(it.until, OpenReason.PARTNER_GRANT)
        }
        val session = runtime.sessionUntil?.takeIf { now < it }
        return when (module.level) {
            Level.NUDGE -> session?.let { UnlockDecision.Open(it, OpenReason.NUDGE_SESSION) }
                ?: nudge(module, runtime, context)
            Level.COMMIT -> session?.let { UnlockDecision.Open(it, OpenReason.COMMIT_SESSION) }
                ?: commit(module, runtime, context)
            // A session from a weaker level earlier today never opens Lockdown (LV-9: strengthening is immediate).
            Level.LOCKDOWN -> lockdown(module, context)
        }
    }

    /**
     * MO-6: an app in several modules gets the strictest level; on a tie the stricter decision, then slot order.
     * Null for an empty list.
     */
    fun decide(overlapping: List<ModuleState>, context: DecisionContext): SlotDecision? {
        val decided = overlapping.map { (module, runtime) -> module to decide(module, runtime, context) }
        val shielding = decided.filter { (_, decision) -> decision.isShielded }
        return shielding.ifEmpty { decided }
            .maxWithOrNull(
                compareBy<Pair<Module, UnlockDecision>> { (module, _) -> module.level }
                    .thenBy { (_, decision) -> decision.restrictiveness }
                    .thenByDescending { (module, _) -> module.id },
            )
            ?.let { (module, decision) -> SlotDecision(module.id, decision) }
    }

    /**
     * The top card of "Get help" opened from a block screen. Without a module the target matched none; without a
     * [runtime] there are no counts yet today.
     */
    fun topCard(module: Module?, runtime: ModuleRuntime?, context: DecisionContext): ShieldTopCard {
        if (module == null) return ShieldTopCard.Generic
        val state = runtime ?: ModuleRuntime(module, context.now, context.calendar)
        return ShieldTopCard.of(decide(module, state, context))
    }

    private fun nudge(module: Module, runtime: ModuleRuntime, context: DecisionContext): UnlockDecision {
        val remaining = module.nudge.openCap - runtime.usage.nudgeOpens
        return if (remaining > 0) {
            UnlockDecision.Pause(module.nudge.pauseSeconds, remaining)
        } else {
            UnlockDecision.DailyLimitReached(context.hasPartner)
        }
    }

    private fun commit(module: Module, runtime: ModuleRuntime, context: DecisionContext): UnlockDecision {
        val allowanceLeft = runtime.allowanceRemainingMinutes(module)
        // UR-1: "Ask partner" is offered once the allowance is used.
        val canAsk = context.hasPartner && allowanceLeft == 0
        val step = runtime.usage.commitOpens
        val run = runtime.currentRun
        val left = run?.remainingSeconds(context.now) ?: CommitCooldown.cooldown(step, module.commit)
        return if (run != null && left == 0) {
            UnlockDecision.ReasonRequired(RuleConstants.COMMIT_REASON_MINIMUM_CHARACTERS, allowanceLeft, canAsk)
        } else {
            UnlockDecision.Cooldown(left, step, allowanceLeft, canAsk)
        }
    }

    private fun lockdown(module: Module, context: DecisionContext): UnlockDecision {
        val until = module.lockPeriod?.end?.takeIf { module.hasActiveLockPeriod(context.now) }
        return if (context.hasPartner) {
            UnlockDecision.LockedRequestPartner(until)
        } else {
            UnlockDecision.LockedNoPartner(until)
        }
    }
}
