package ch.phish.ungoon.blocking.api

import ch.phish.ungoon.core.blocking.AppSessions
import ch.phish.ungoon.core.blocking.BlockPolicy
import ch.phish.ungoon.core.blocking.SessionKind
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.blocking.SystemFacts
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Schedule
import ch.phish.ungoon.core.rules.TimeReference
import ch.phish.ungoon.core.rules.UnlockGrant
import ch.phish.ungoon.core.rules.lenientList
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import java.time.Instant

/** One switched-on module as the engine needs it. No label, no counts. */
@Serializable
data class PlannedModule(
    val slot: ModuleSlot,
    val level: Level,
    /** Chosen apps, installed or not. Never leaves the phone. */
    val packages: Set<String>,
    val schedule: Schedule = Schedule.Always,
) {
    internal fun strictestWith(other: PlannedModule) = PlannedModule(
        slot = slot,
        level = maxOf(level, other.level),
        packages = packages + other.packages,
        schedule = if (schedule == other.schedule) schedule else Schedule.Always,
    )

    override fun toString(): String = "PlannedModule(slot=$slot, level=$level, packages=${packages.size})"
}

/** An app to cover and the strictest module that blocks it. */
data class BlockedApp(val pkg: String, val slot: ModuleSlot, val level: Level) {
    override fun toString(): String = "BlockedApp(slot=$slot, level=$level)"
}

/**
 * Everything the engine needs to block **without the app**: derived from the snapshot with [of], never edited by a
 * screen. Whether an app is blocked follows from this alone; what the block screen offers (opens left, waits) does
 * not, the app works that out from the snapshot (`AppAccessRules.access`).
 */
@Serializable
data class BlockingPlan(
    @Serializable(with = PlannedModuleListSerializer::class) val modules: List<PlannedModule> = emptyList(),
    /** Opens of single apps, and partner approvals as `PARTNER_GRANT` entries without a target. */
    val sessions: AppSessions = AppSessions(),
    /** For trusted time without the app, also after a reboot. See [movedUpTo]. */
    val time: TimeReference = TimeReference(),
) {
    /** The app's blocking module, or null when it may be used. [now] = `time.trustedNow(reading)`. */
    fun blocking(pkg: String, now: Instant, calendar: LocalCalendar, systemFacts: SystemFacts): BlockedApp? {
        if (BlockPolicy.isNeverBlocked(pkg, systemFacts)) return null
        return modules
            .filter { pkg in it.packages && it.schedule.isActive(now, calendar) && !isLifted(it, pkg, now) }
            .maxWithOrNull(compareBy<PlannedModule> { it.level }.thenByDescending { it.slot })
            ?.let { BlockedApp(pkg, it.slot, it.level) }
    }

    /** `LoopInput.blocked`. */
    fun blockedApps(now: Instant, calendar: LocalCalendar, systemFacts: SystemFacts): Set<String> =
        modules.flatMapTo(mutableSetOf()) { it.packages }
            .filterTo(mutableSetOf()) { blocking(it, now, calendar, systemFacts) != null }

    /** The `applied` side of `ShieldSelfCheck.check`, while the service runs. Without modules the partner lifted. */
    fun held(
        now: Instant,
        calendar: LocalCalendar,
        blockableInstalled: Set<String>,
    ): Map<ModuleSlot, Set<String>> =
        modules.filter { it.schedule.isActive(now, calendar) && !isLiftedByPartner(it.slot, now) }
            .associate { it.slot to (it.packages intersect blockableInstalled) }

    /** With this open, or null when it opens nothing here: unknown module or app, over already, or Lockdown. */
    fun opening(request: SessionRequest, now: Instant): BlockingPlan? {
        val module = modules.firstOrNull { it.slot == request.slot } ?: return null
        val fits = request.kind == SessionKind.PARTNER_GRANT ||
            module.level != Level.LOCKDOWN && request.target in module.packages
        return if (fits && !request.isExpired(now)) copy(sessions = sessions.adding(request)) else null
    }

    /** Without one open; [target] null = the partner's approval. */
    fun closing(slot: ModuleSlot, target: String?): BlockingPlan =
        copy(sessions = AppSessions(sessions.entries.filterNot { it.slot == slot && it.target == target }))

    /**
     * Blocks everything that this **or** [other] blocks, and opens only what both open. The step in between when a
     * change both tightens and loosens (see [change]).
     */
    fun strictestWith(other: BlockingPlan): BlockingPlan = BlockingPlan(
        modules = (modules + other.modules).groupBy { it.slot }.toSortedMap().values
            .map { it.reduce(PlannedModule::strictestWith) },
        sessions = AppSessions(
            sessions.entries.mapNotNull { mine ->
                other.sessions.entries.filter { it.slot == mine.slot && it.target == mine.target }
                    .minByOrNull { it.until }
                    ?.let { if (it.until < mine.until) it else mine }
            },
        ),
        time = if (time.anchor == null) other.time else time,
    )

    /** The same modules and opens, whatever their order and whatever [time] says. */
    fun blocksLike(other: BlockingPlan): Boolean =
        modules.toSet() == other.modules.toSet() && sessions.entries.toSet() == other.sessions.entries.toSet()

    private fun isLiftedByPartner(slot: ModuleSlot, now: Instant) = sessions.entries
        .any { it.slot == slot && it.kind == SessionKind.PARTNER_GRANT && !it.isExpired(now) }

    private fun isLifted(module: PlannedModule, pkg: String, now: Instant) = isLiftedByPartner(module.slot, now) ||
        // Same as `UnlockEngine`: an open from a weaker level never opens Lockdown.
        module.level != Level.LOCKDOWN && sessions.isOpen(module.slot, pkg, now)

    override fun toString(): String = "BlockingPlan(modules=$modules, sessions=${sessions.entries.size})"

    companion object {
        /**
         * The plan the snapshot asks for at [now] (trusted time). The only way the app makes one.
         *
         * A partner's approval comes from `ModuleRuntime.grant`, an open of one app from [sessions] **and**
         * `ModuleRuntime.sessionUntil`: like in `AppAccessRules`, both must say so, and the earlier end counts.
         */
        fun of(
            modules: List<Module>,
            runtimes: Map<ModuleSlot, ModuleRuntime>,
            sessions: AppSessions,
            time: TimeReference,
            now: Instant,
        ): BlockingPlan {
            val active = modules.filter { it.isEnabled }
            val plan = BlockingPlan(
                modules = active.map { PlannedModule(it.id, it.level, it.targets.packages, it.schedule) }
                    .sortedBy { it.slot },
                time = time,
            )
            val opens = sessions.entries.filter { it.kind != SessionKind.PARTNER_GRANT }.mapNotNull { open ->
                runtimes[open.slot]?.sessionUntil?.let { open.copy(until = minOf(open.until, it)) }
            }
            val grants = active.mapNotNull { module ->
                (runtimes[module.id]?.grant?.state(now) as? UnlockGrant.State.Active)
                    ?.let { SessionRequest(module.id, until = it.until, kind = SessionKind.PARTNER_GRANT) }
            }
            return (opens + grants).fold(plan) { result, open -> result.opening(open, now) ?: result }
        }
    }
}

internal object PlannedModuleListSerializer :
    KSerializer<List<PlannedModule>> by lenientList(PlannedModule.serializer())

/**
 * The same trusted time, anchored at this moment. **Use it in every write that starts an open**, in the snapshot and
 * in the plan.
 *
 * After a reboot trusted time goes on from the last anchor, and within one boot `observe` never moves that anchor. For
 * a lock this only makes it longer. An open would last longer too: with an anchor three days old, a 10-minute open
 * would run for three more days after a restart. Anchored at its start, it gets at most its own length again.
 */
fun TimeReference.movedUpTo(reading: ClockReading): TimeReference {
    val uptime = reading.uptime ?: return this
    val isServerTime = observe(reading).anchor?.isServerTime == true
    return TimeReference(TimeReference.Anchor(trustedNow(reading), uptime, reading.bootId, isServerTime))
}
