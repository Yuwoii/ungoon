package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import java.time.Instant

/** The protection dot of a module. */
enum class ProtectionStatus {
    PROTECTED,
    NOT_PROTECTED,

    /** On Android: every chosen app was uninstalled. Shown, never an alarm. */
    NEEDS_REPICK,
    NO_TARGETS,
    OFF,
    CHANGE_PENDING,
    NEEDS_ACCESS,
    ;

    /** Failing modules come first on Home. */
    val isFailing: Boolean get() = this == NOT_PROTECTED || this == NEEDS_REPICK
}

/** The last self-check and when it ran. */
data class SelfCheckResult(val at: Instant, val before: SelfCheckReport, val after: SelfCheckReport) {
    /** Modules whose protection was put back (M1-Repaired, T5-Repaired). */
    val repairedSlots: List<ModuleSlot>
        get() {
            val stillBroken = after.discrepancies.mapNotNull { it.slot }.toSet()
            val fixed = before.discrepancies.filter { it.restoresProtection }.mapNotNull { it.slot }.toSet()
            return (fixed - stillBroken).sorted()
        }
}

/** Phone state and self-check report → one dot per module. */
object ProtectionResolver {
    /** [blockableInstalled] = installed apps that may be blocked. A web filter alone never protects on Android. */
    fun status(
        module: Module,
        authorization: BlockingAuthorization,
        report: SelfCheckReport?,
        hasPendingChange: Boolean,
        blockableInstalled: Set<String>,
    ): ProtectionStatus {
        val issues = report?.discrepancies.orEmpty().filter { it.slot == module.id }
        return when {
            authorization != BlockingAuthorization.APPROVED -> ProtectionStatus.NEEDS_ACCESS
            !module.isEnabled -> ProtectionStatus.OFF
            module.targets.packages.isEmpty() -> ProtectionStatus.NO_TARGETS
            module.targets.packages.none { it in blockableInstalled } -> ProtectionStatus.NEEDS_REPICK
            // The report can be older than the installed list; "no apps" was just answered, the rest is a real gap.
            issues.any { it.restoresProtection } -> ProtectionStatus.NOT_PROTECTED
            hasPendingChange -> ProtectionStatus.CHANGE_PENDING
            else -> ProtectionStatus.PROTECTED
        }
    }

    /** M1: failing first, then Lockdown, Commit, Nudge, then off; ties in slot order. */
    fun homeOrder(modules: List<Pair<Module, ProtectionStatus>>): List<Module> = modules
        .sortedWith(compareBy({ (module, status) -> rank(module, status) }, { (module, _) -> module.id }))
        .map { it.first }

    private fun rank(module: Module, status: ProtectionStatus): Int = when {
        status.isFailing -> 0
        !module.isEnabled -> 4
        else -> when (module.level) {
            Level.LOCKDOWN -> 1
            Level.COMMIT -> 2
            Level.NUDGE -> 3
        }
    }
}
