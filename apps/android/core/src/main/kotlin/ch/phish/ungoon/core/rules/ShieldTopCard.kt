package ch.phish.ungoon.core.rules

import java.time.Instant

/**
 * The top card of **X1 · Get help** when it was opened from a block screen. [stateId] is the wireframe name, for tests
 * and previews.
 */
sealed interface ShieldTopCard {
    val stateId: String

    /** The card offers a way to open the target from here (S10 or S6). */
    val canOpen: Boolean get() = this is Nudge || this is Commit

    /** "Open … after a pause · N opens left today". */
    data class Nudge(val pauseSeconds: Int, val opensRemaining: Int) : ShieldTopCard {
        override val stateId get() = "X1-Shield-Nudge"
    }

    /** "No opens left today. It resets at midnight." */
    data object CapReached : ShieldTopCard {
        override val stateId get() = "X1-Shield-CapReached"
    }

    /** "Wait …, then write one sentence." No wait left = S6 asks for the reason; no allowance left = 5 min only. */
    data class Commit(val waitSeconds: Int, val allowanceRemainingMinutes: Int) : ShieldTopCard {
        override val stateId get() = "X1-Shield-Commit"
    }

    /** "Ask … to open it". */
    data class LockdownPaired(val lockedUntil: Instant?) : ShieldTopCard {
        override val stateId get() = "X1-Shield-Lockdown-Paired"
    }

    /** No partner and no lock period: only lowering the level (24 h) helps. */
    data object LockdownSolo : ShieldTopCard {
        override val stateId get() = "X1-Shield-Lockdown-Solo"
    }

    /** No partner, locked until a fixed time. */
    data class LockActive(val until: Instant) : ShieldTopCard {
        override val stateId get() = "X1-Shield-LockActive"
    }

    /** "… is open until 14:13"; null = not blocked right now. */
    data class Open(val until: Instant?) : ShieldTopCard {
        override val stateId get() = "X1-Shield-Open"
    }

    /** It is not known which module blocked. */
    data object Generic : ShieldTopCard {
        override val stateId get() = "X1-Shield-Generic"
    }

    companion object {
        fun of(decision: UnlockDecision?): ShieldTopCard = when (decision) {
            null -> Generic
            is UnlockDecision.Open -> Open(decision.until)
            is UnlockDecision.Pause -> Nudge(decision.seconds, decision.opensRemaining)
            is UnlockDecision.DailyLimitReached -> CapReached
            is UnlockDecision.Cooldown -> Commit(decision.remainingSeconds, decision.allowanceRemainingMinutes)
            is UnlockDecision.ReasonRequired -> Commit(0, decision.allowanceRemainingMinutes)
            is UnlockDecision.LockedRequestPartner -> LockdownPaired(decision.lockedUntil)
            is UnlockDecision.LockedNoPartner -> decision.lockedUntil?.let(::LockActive) ?: LockdownSolo
        }
    }
}
