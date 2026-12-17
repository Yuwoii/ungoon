package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import java.time.Instant

/** What a module should block now: its chosen apps that are installed and may be blocked. */
data class ExpectedShield(val slot: ModuleSlot, val apps: Set<String>) {
    override fun toString(): String = "ExpectedShield(slot=$slot, apps=${apps.size})"
}

/** One difference between what should be blocked and what the engine holds (TA-5). Counts only. */
sealed interface ShieldDiscrepancy {
    val slot: ModuleSlot? get() = null

    /** Applying the expected state again can fix it; otherwise the user has to act. */
    val isRepairable: Boolean get() = false

    /** Fixing it puts protection **back** ("… was missing and is back on"). */
    val restoresProtection: Boolean get() = false

    data class AuthorizationNotApproved(val authorization: BlockingAuthorization) : ShieldDiscrepancy

    data class Missing(override val slot: ModuleSlot) : ShieldDiscrepancy {
        override val isRepairable get() = true
        override val restoresProtection get() = true
    }

    /** Held but no longer wanted. Taking it away is no repair the user should read about. */
    data class Unexpected(override val slot: ModuleSlot) : ShieldDiscrepancy {
        override val isRepairable get() = true
    }

    data class TargetMismatch(override val slot: ModuleSlot, val expected: Int, val applied: Int) : ShieldDiscrepancy {
        override val isRepairable get() = true
        override val restoresProtection get() = true
    }

    /** No chosen app is installed: the module protects nothing (map-ios conflict 13). */
    data class NoInstalledApps(override val slot: ModuleSlot) : ShieldDiscrepancy
}

/** Result of a self-check. Only the counts may be shared (heartbeat TA-2). */
data class SelfCheckReport(
    val discrepancies: List<ShieldDiscrepancy>,
    /** Modules that should block now. */
    val expectedShieldCount: Int = 0,
    /** Those of them that really do. */
    val appliedShieldCount: Int = 0,
) {
    val isHealthy: Boolean get() = discrepancies.isEmpty()
    val needsRepair: Boolean get() = discrepancies.any { it.isRepairable }
}

/** What the engine has to do to get back to the expected state. */
sealed interface ShieldRepair {
    data class Apply(val shield: ExpectedShield) : ShieldRepair
    data class Clear(val slot: ModuleSlot) : ShieldRepair
}

/**
 * TA-5 on Android. Differences from iPhone:
 * - a target counts only while it is installed and may be blocked; the web filter counts for nothing, because Android
 *   v1 cannot block sites;
 * - a running open lifts one app and the engine keeps holding the module, so only a partner's approval takes a module
 *   out of the check.
 */
object ShieldSelfCheck {
    /** Enabled, inside the schedule and not lifted by the partner. Modules without an installed app are kept, empty. */
    fun expectedShields(
        modules: List<Module>,
        runtimes: Map<ModuleSlot, ModuleRuntime>,
        blockableInstalled: Set<String>,
        now: Instant,
        calendar: LocalCalendar,
    ): Map<ModuleSlot, ExpectedShield> = modules
        .filter { it.isActive(now, calendar) && !isLifted(it.id, runtimes, now) }
        .associate { it.id to ExpectedShield(it.id, it.targets.packages intersect blockableInstalled) }

    /** Modules a partner's approval lifts right now: leave them out of `applied` too. */
    fun liftedSlots(runtimes: Map<ModuleSlot, ModuleRuntime>, now: Instant): Set<ModuleSlot> =
        runtimes.keys.filterTo(mutableSetOf()) { isLifted(it, runtimes, now) }

    /**
     * [applied] = the apps the engine holds per module; **empty when its service does not run**, whatever is stored.
     * [lifted] = [liftedSlots].
     */
    fun check(
        expected: Map<ModuleSlot, ExpectedShield>,
        applied: Map<ModuleSlot, Set<String>>,
        authorization: BlockingAuthorization,
        lifted: Set<ModuleSlot> = emptySet(),
    ): SelfCheckReport {
        val issues = buildList {
            if (authorization != BlockingAuthorization.APPROVED) {
                add(ShieldDiscrepancy.AuthorizationNotApproved(authorization))
            }
            expected.toSortedMap().forEach { (slot, want) -> issue(slot, want.apps, applied[slot])?.let(::add) }
            (applied.keys - expected.keys - lifted).sorted().forEach { add(ShieldDiscrepancy.Unexpected(it)) }
        }
        return SelfCheckReport(
            discrepancies = issues,
            expectedShieldCount = expected.size,
            appliedShieldCount = expected.count { (slot, want) -> issue(slot, want.apps, applied[slot]) == null },
        )
    }

    /** Nothing to do without permission: applying would only look like protection. */
    fun repairs(report: SelfCheckReport, expected: Map<ModuleSlot, ExpectedShield>): List<ShieldRepair> {
        if (report.discrepancies.any { it is ShieldDiscrepancy.AuthorizationNotApproved }) return emptyList()
        return report.discrepancies.mapNotNull { issue ->
            when (issue) {
                is ShieldDiscrepancy.Missing -> expected[issue.slot]?.let(ShieldRepair::Apply)
                is ShieldDiscrepancy.TargetMismatch -> expected[issue.slot]?.let(ShieldRepair::Apply)
                is ShieldDiscrepancy.Unexpected -> ShieldRepair.Clear(issue.slot)
                is ShieldDiscrepancy.AuthorizationNotApproved, is ShieldDiscrepancy.NoInstalledApps -> null
            }
        }
    }

    private fun issue(slot: ModuleSlot, want: Set<String>, have: Set<String>?): ShieldDiscrepancy? = when {
        want.isEmpty() -> ShieldDiscrepancy.NoInstalledApps(slot)
        have == null -> ShieldDiscrepancy.Missing(slot)
        have != want -> ShieldDiscrepancy.TargetMismatch(slot, want.size, have.size)
        else -> null
    }

    private fun isLifted(slot: ModuleSlot, runtimes: Map<ModuleSlot, ModuleRuntime>, now: Instant) =
        runtimes[slot]?.grant?.isActive(now) == true
}
