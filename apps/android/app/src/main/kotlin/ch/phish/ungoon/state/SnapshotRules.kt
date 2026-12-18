package ch.phish.ungoon.state

import ch.phish.ungoon.core.blocking.AppSessions
import ch.phish.ungoon.core.privacy.StreakCountSnapshot
import ch.phish.ungoon.core.rules.DecisionContext
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.ModuleState
import ch.phish.ungoon.core.rules.StreakCalculator
import ch.phish.ungoon.core.rules.StreakDay
import ch.phish.ungoon.core.rules.StreakHistoryBuilder
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.UnlockDecision
import ch.phish.ungoon.core.rules.UnlockEngine
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.data.state.PrivateJournal
import java.time.Instant

// What follows from the stored state without any service: pure functions, so screens, the block screen and the state
// layer read the same numbers.

fun DeviceSnapshot.module(slot: ModuleSlot): Module? = modules.firstOrNull { it.id == slot }

/** Today's counters, rolled over to today even if nothing was written since midnight. */
fun DeviceSnapshot.runtime(slot: ModuleSlot, now: Instant, calendar: LocalCalendar): ModuleRuntime {
    val module = module(slot) ?: Module(slot)
    return runtimes[slot]?.rollOver(module, now, calendar)?.runtime ?: ModuleRuntime(module, now, calendar)
}

fun DeviceSnapshot.moduleStates(now: Instant, calendar: LocalCalendar): List<ModuleState> =
    modules.map { ModuleState(it, runtime(it.id, now, calendar)) }

/** What the gate of a module asks for now (X1, S6, S10). */
fun DeviceSnapshot.decision(slot: ModuleSlot, context: DecisionContext): UnlockDecision? = module(slot)
    ?.let { UnlockEngine.decide(it, runtime(slot, context.now, context.calendar), context) }

/** ST-1: the same numbers on Home, in M10 and at the partner's. */
fun DeviceSnapshot.streak(slot: ModuleSlot): StreakSummary =
    StreakCalculator.summary(streakDays[slot].orEmpty(), streakBaselines[slot] ?: StreakSummary())

val DeviceSnapshot.moduleKinds: Set<ModuleKind> get() = modules.map { it.kind }.toSet()

/** The next free custom slot, or null when all three are in use (MO-4). */
val DeviceSnapshot.nextCustomSlot: ModuleSlot?
    get() = ModuleSlot.customSlots.firstOrNull { slot -> module(slot) == null }

/** ST-3: what a partner (per module) and a squad (overall) get. */
internal fun DeviceSnapshot.streakCounts(now: Instant, calendar: LocalCalendar): StreakCountSnapshot =
    StreakCountSnapshot.of(
        modules.map { module ->
            val openDay = runtime(module.id, now, calendar).usage.day
            val closed = streakDays[module.id].orEmpty()
            StreakCountSnapshot.Entry(
                module.id, streak(module.id), StreakCountSnapshot.asOfDay(closed, openDay),
            )
        },
    )

/** SC-4, ST-6: closes the days that ended and forgets opens that are over. */
internal fun DeviceSnapshot.rolledOver(moment: Moment): DeviceSnapshot {
    val days = streakDays.toMutableMap()
    val baselines = streakBaselines.toMutableMap()
    val rolled = runtimes.mapValues { (slot, runtime) ->
        val (next, closed) = runtime.rollOver(module(slot) ?: Module(slot), moment.now, moment.calendar)
        if (closed.isNotEmpty()) {
            val all = days[slot].orEmpty() + closed.map(::StreakDay)
            val trimmed = StreakHistoryBuilder.trim(all, baselines[slot] ?: StreakSummary(), next.usage.day)
            days[slot] = trimmed.kept
            if (trimmed.baseline == StreakSummary()) baselines -= slot else baselines[slot] = trimmed.baseline
        }
        next
    }
    return copy(
        runtimes = rolled, streakDays = days, streakBaselines = baselines,
        sessions = sessions.withoutExpired(moment.now),
    )
}

internal fun DeviceSnapshot.withRuntime(slot: ModuleSlot, runtime: ModuleRuntime): DeviceSnapshot =
    copy(runtimes = runtimes + (slot to runtime))

internal fun DeviceSnapshot.withModule(module: Module): DeviceSnapshot =
    copy(modules = (modules.filterNot { it.id == module.id } + module).sortedBy { it.id })

/** MO-5: nothing about the module stays, not even a note. Whatever is added here needs its way back in `undone`. */
internal fun DeviceSnapshot.without(slot: ModuleSlot): DeviceSnapshot = copy(
    modules = modules.filterNot { it.id == slot },
    runtimes = runtimes - slot,
    sessions = AppSessions(sessions.entries.filterNot { it.slot == slot }),
    pending = pending.moduleEdited(slot),
    streakDays = streakDays - slot,
    streakBaselines = streakBaselines - slot,
    awaitingAccessSlots = awaitingAccessSlots - slot,
    weakeningRequests = weakeningRequests - slot,
    journal = journal.copy(
        moduleWhy = journal.moduleWhy - slot,
        whyMedia = journal.whyMedia.filterNot { it.scope.slot == slot },
        commitReasons = journal.commitReasons.filterNot { it.slot == slot },
        commitReasonDrafts = journal.commitReasonDrafts - slot,
    ),
)

/** The notes of [slots] as they are in [earlier], after a delete that could not be saved. */
internal fun PrivateJournal.withNotesOf(slots: Set<ModuleSlot>, earlier: PrivateJournal): PrivateJournal = copy(
    moduleWhy = earlier.moduleWhy.filterKeys { it in slots } + moduleWhy,
    whyMedia = earlier.whyMedia.mapNotNull { old ->
        whyMedia.firstOrNull { it.id == old.id } ?: old.takeIf { it.scope.slot in slots }
    } + whyMedia.filter { new -> earlier.whyMedia.none { it.id == new.id } },
    commitReasons = (earlier.commitReasons.filter { it.slot in slots } + commitReasons).sortedBy { it.at },
    commitReasonDrafts = earlier.commitReasonDrafts.filterKeys { it in slots } + commitReasonDrafts,
)
