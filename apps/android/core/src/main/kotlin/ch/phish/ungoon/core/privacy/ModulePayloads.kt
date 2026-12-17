package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.RuleOutcome
import ch.phish.ungoon.core.rules.StreakDay
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.UuidSerializer
import ch.phish.ungoon.core.rules.getOrElse
import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant
import java.util.UUID

/** ST-3: one module's streak, an element of `publish_streak_counts`. */
@OptIn(ExperimentalSerializationApi::class)
@Serializable
@ConsistentCopyVisibility
data class StreakCountPayload private constructor(
    /** The signed-in account. */
    @SerialName("user_id") @Serializable(with = UuidSerializer::class) val userId: UUID,
    @SerialName("module_kind") val moduleKind: ModuleKind,
    @SerialName("module_slot") @EncodeDefault val moduleSlot: Int = 0,
    @SerialName("current_streak") val currentStreak: Int,
    @SerialName("best_streak") val bestStreak: Int,
    @SerialName("as_of_date") @Serializable(with = WireDaySerializer::class) val asOfDate: LocalDay,
) {
    init {
        requireSlot(moduleKind, moduleSlot)
        require(isValid(StreakSummary(currentStreak, bestStreak))) { "invalid streak" }
    }

    val module: WireModule get() = WireModule(moduleKind, moduleSlot)

    companion object {
        private val streakRange = 0..36_600

        fun make(
            userId: UUID,
            slot: ModuleSlot,
            summary: StreakSummary,
            day: LocalDay,
        ): RuleOutcome<StreakCountPayload> {
            if (!isValid(summary)) return Outcome.Refused(RuleError.InvalidStreakCount)
            val module = WireModule(slot)
            return Outcome.Success(
                StreakCountPayload(userId, module.kind, module.number, summary.current, summary.best, day),
            )
        }

        internal fun isValid(summary: StreakSummary): Boolean =
            summary.current in streakRange && summary.best in streakRange && summary.best >= summary.current
    }
}

/**
 * ST-3: what is published after a day closes: current and best streak per module and the last closed day. Never the
 * days themselves, opens, reasons or minutes. One entry per slot in slot order, so two snapshots of the same state are
 * equal and an unchanged one need not be sent.
 */
@ConsistentCopyVisibility
data class StreakCountSnapshot private constructor(val entries: List<Entry>) {
    /** [day] = the last closed day the numbers include. */
    data class Entry(val slot: ModuleSlot, val summary: StreakSummary, val day: LocalDay)

    /** Refused when a number is out of range: the server would refuse the whole call. */
    fun payloads(userId: UUID): RuleOutcome<List<StreakCountPayload>> = Outcome.Success(
        entries.map { entry ->
            StreakCountPayload.make(userId, entry.slot, entry.summary, entry.day)
                .getOrElse { return Outcome.Refused(it) }
        },
    )

    companion object {
        /** Of two entries for one slot the first one counts. */
        fun of(entries: List<Entry>): StreakCountSnapshot =
            StreakCountSnapshot(entries.distinctBy { it.slot }.sortedBy { it.slot })

        /** The last closed day, or the day before the open one for a module without any. */
        fun asOfDay(closed: List<StreakDay>, openDay: LocalDay): LocalDay =
            closed.maxOfOrNull { it.day } ?: openDay.previous()
    }
}

/**
 * PA-4, ST-4: one element of `publish_module_states`: on or off, the level, and the end of an ACTIVE lock period.
 * Never the apps, the schedule, the sites or the label.
 */
@OptIn(ExperimentalSerializationApi::class)
@Serializable
@ConsistentCopyVisibility
data class ModuleStatePayload private constructor(
    @SerialName("module_kind") val moduleKind: ModuleKind,
    @SerialName("module_slot") @EncodeDefault val moduleSlot: Int = 0,
    val enabled: Boolean,
    @Serializable(with = WireLevelSerializer::class) val level: Level,
    /** Sent as null without an active lock period, never left out. */
    @SerialName("lock_until") @EncodeDefault @Serializable(with = WireInstantSerializer::class)
    val lockUntil: Instant? = null,
) {
    init {
        requireSlot(moduleKind, moduleSlot)
    }

    val module: WireModule get() = WireModule(moduleKind, moduleSlot)

    companion object {
        /** [now] = trusted time. */
        fun of(module: Module, now: Instant): ModuleStatePayload {
            val wire = WireModule(module.id)
            val lockUntil = module.lockPeriod?.end?.takeIf { module.hasActiveLockPeriod(now) }
            return ModuleStatePayload(wire.kind, wire.number, module.isEnabled, module.level, lockUntil)
        }

        /** The whole list, one element per slot in slot order. */
        fun list(modules: List<Module>, now: Instant): List<ModuleStatePayload> =
            modules.distinctBy { it.id }.sortedBy { it.id }.map { of(it, now) }
    }
}
