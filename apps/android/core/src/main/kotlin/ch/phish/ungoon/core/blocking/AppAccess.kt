package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.rules.DecisionContext
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.ModuleState
import ch.phish.ungoon.core.rules.OpenReason
import ch.phish.ungoon.core.rules.UnlockDecision
import ch.phish.ungoon.core.rules.UnlockEngine
import java.time.Instant

/** May this app be used now? */
sealed interface AppAccess {
    /** In no active module, or never blocked. */
    data object NotBlocked : AppAccess

    /** Lifted in every module that holds it, until the first of them ends. */
    data class Open(val until: Instant) : AppAccess

    sealed interface Blocked : AppAccess {
        /** The module that decides what the block screen shows. */
        val slot: ModuleSlot
    }

    /** The block screen with the module's own gate. */
    data class Gate(override val slot: ModuleSlot, val decision: UnlockDecision) : Blocked

    /**
     * Another app of the same module is open until [until]; this one can be opened too, until the same end and at no
     * cost (X1-Shield-OpenToo).
     */
    data class OpenToo(override val slot: ModuleSlot, val until: Instant) : Blocked
}

/**
 * The Android opens rules (map-ios 7.4). `UnlockEngine` decides per module; here the target counts too:
 * - an open lifts one app, not the module; a partner's approval lifts the module;
 * - an app in two modules shows the strictest one, and an open in one module does not lift the other;
 * - ends are compared with trusted time (`context.now`).
 */
object AppAccessRules {
    fun access(
        pkg: String,
        states: List<ModuleState>,
        sessions: AppSessions,
        context: DecisionContext,
        systemFacts: SystemFacts,
    ): AppAccess {
        if (BlockPolicy.isNeverBlocked(pkg, systemFacts)) return AppAccess.NotBlocked
        val verdicts = states.filter { pkg in it.module.targets.packages }
            .map { Verdict(it, verdict(pkg, it, sessions, context)) }
        val strictest = verdicts.filter { it.access is AppAccess.Blocked }.maxWithOrNull(strictness)
        if (strictest != null) return strictest.access
        return verdicts.mapNotNull { it.access as? AppAccess.Open }.minByOrNull { it.until } ?: AppAccess.NotBlocked
    }

    /** Every app to block right now: what the `visibility` package watches for. */
    fun blockedApps(
        states: List<ModuleState>,
        sessions: AppSessions,
        context: DecisionContext,
        systemFacts: SystemFacts,
    ): Set<String> = states.flatMapTo(mutableSetOf()) { it.module.targets.packages }
        .filterTo(mutableSetOf()) { access(it, states, sessions, context, systemFacts) is AppAccess.Blocked }

    /** "Open … too": the session to store, or null when the module has no open running. */
    fun openToo(pkg: String, state: ModuleState, now: Instant): SessionRequest? {
        val kind = when (state.module.level) {
            Level.NUDGE -> SessionKind.NUDGE
            Level.COMMIT -> SessionKind.COMMIT
            Level.LOCKDOWN -> return null
        }
        val until = state.runtime.sessionUntil?.takeIf { now < it } ?: return null
        if (pkg !in state.module.targets.packages) return null
        return SessionRequest(state.module.id, pkg, until, kind)
    }

    private class Verdict(val state: ModuleState, val access: AppAccess)

    private val strictness = compareBy<Verdict> { it.state.module.level }
        .thenBy { (it.access as? AppAccess.Gate)?.decision?.restrictiveness ?: 0 }
        .thenByDescending { it.state.module.id }

    private fun verdict(
        pkg: String,
        state: ModuleState,
        sessions: AppSessions,
        context: DecisionContext,
    ): AppAccess {
        val slot = state.module.id
        val decision = UnlockEngine.decide(state.module, state.runtime, context)
        if (decision !is UnlockDecision.Open) return AppAccess.Gate(slot, decision)
        val moduleEnd = decision.until ?: return AppAccess.NotBlocked
        if (decision.reason == OpenReason.PARTNER_GRANT) return AppAccess.Open(moduleEnd)
        // A session: only the apps it was opened for. Never longer than the module's own end.
        val end = sessions.endOf(slot, pkg, context.now) ?: return AppAccess.OpenToo(slot, moduleEnd)
        return AppAccess.Open(minOf(end, moduleEnd))
    }
}
