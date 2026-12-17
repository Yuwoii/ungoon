package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.done
import org.junit.Assert.assertEquals
import org.junit.Test

/** ST-1 … ST-6 streaks. Twin of Swift `UnlockRequestAndStreakTests` / `StreakTests`. */
class StreakTest {
    private val today = day(2026, 12, 3)

    private fun outcome(level: Level, edit: DayUsage.() -> DayUsage = { this }) =
        StreakRules.outcome(DayUsage(today, level, wasEnabled = true).edit())

    private fun days(outcomes: List<DayOutcome>) =
        outcomes.mapIndexed { index, outcome -> StreakDay(day(2026, 11, 1).adding(days = index), outcome) }

    @Test
    fun nudgeRules() {
        assertEquals(DayOutcome.CLEAN, outcome(Level.NUDGE) { copy(nudgeOpens = 9) })
        assertEquals(DayOutcome.BROKEN, outcome(Level.NUDGE) { copy(nudgeCapReached = true) })
    }

    @Test
    fun commitRules() {
        assertEquals(DayOutcome.CLEAN, outcome(Level.COMMIT) { copy(commitOpens = 5) })
        assertEquals(DayOutcome.BROKEN, outcome(Level.COMMIT) { copy(commitExtensions = 1) })
    }

    @Test
    fun lockdownRules() {
        assertEquals(DayOutcome.CLEAN, outcome(Level.LOCKDOWN))
        assertEquals(DayOutcome.ASSISTED, outcome(Level.LOCKDOWN) { copy(approvedUnlocks = 2) })
        assertEquals(DayOutcome.BROKEN, outcome(Level.LOCKDOWN) { copy(lockdownBypasses = 1) })
    }

    /** Opened twice at Nudge in the morning, then strengthened to Lockdown: the Lockdown rule, so broken. */
    @Test
    fun strictestLevelOfTheDayDecides() {
        assertEquals(
            DayOutcome.BROKEN,
            outcome(Level.NUDGE) { copy(nudgeOpens = 2, strictestLevel = Level.LOCKDOWN) },
        )
        val module = TS.module(ModuleSlot.SOCIAL)
        val runtime = ModuleRuntime(today, Level.NUDGE)
            .noteModuleState(module.copy(level = Level.LOCKDOWN))
            .noteModuleState(module.copy(level = Level.NUDGE))
        assertEquals(Level.LOCKDOWN, runtime.usage.strictestLevel)
    }

    @Test
    fun revocationBreaksEveryLevel() {
        for (level in Level.entries) {
            assertEquals(DayOutcome.BROKEN, outcome(level) { copy(authorizationRevoked = true) })
        }
    }

    @Test
    fun disabledAllDayIsFrozen() {
        for (level in Level.entries) {
            assertEquals(DayOutcome.FROZEN, StreakRules.outcome(DayUsage(today, level, wasEnabled = false)))
        }
    }

    @Test
    fun summaries() {
        val clean = DayOutcome.CLEAN
        val assisted = DayOutcome.ASSISTED
        val broken = DayOutcome.BROKEN
        val frozen = DayOutcome.FROZEN
        val cases = listOf(
            emptyList<DayOutcome>() to StreakSummary(0, 0),
            listOf(clean, clean, clean) to StreakSummary(3, 3),
            listOf(clean, assisted, clean) to StreakSummary(3, 3),
            listOf(clean, clean, broken, clean) to StreakSummary(1, 2),
            listOf(clean, frozen, clean) to StreakSummary(2, 2),
            listOf(clean, clean, clean, broken) to StreakSummary(0, 3),
            listOf(broken, frozen, frozen) to StreakSummary(0, 0),
            listOf(clean, broken, clean, clean, clean, broken, clean) to StreakSummary(1, 3),
        )
        for ((outcomes, summary) in cases) {
            assertEquals("$outcomes", summary, StreakCalculator.summary(days(outcomes)))
        }
    }

    @Test
    fun incrementalMatchesBatch() {
        val outcomes = listOf(
            DayOutcome.CLEAN, DayOutcome.ASSISTED, DayOutcome.BROKEN,
            DayOutcome.CLEAN, DayOutcome.FROZEN, DayOutcome.CLEAN,
        )
        val incremental = outcomes.fold(StreakSummary(), StreakSummary::adding)
        assertEquals(StreakCalculator.summary(days(outcomes)), incremental)
    }

    @Test
    fun missingDaysAreFrozenAndDuplicatesMergeToWorst() {
        val entries = listOf(
            StreakDay(day(2026, 12, 1), DayOutcome.CLEAN),
            StreakDay(day(2026, 12, 5), DayOutcome.CLEAN),
            StreakDay(day(2026, 12, 5), DayOutcome.BROKEN),
            StreakDay(day(2026, 12, 6), DayOutcome.CLEAN),
            StreakDay(day(2026, 12, 6), DayOutcome.CLEAN),
        )
        assertEquals(StreakSummary(1, 1), StreakCalculator.summary(entries))
    }

    @Test
    fun historyKeepsLast90DaysInOrder() {
        val all = days(List(120) { DayOutcome.CLEAN })
        assertEquals(all.drop(30), StreakCalculator.history(all.reversed()))
    }

    @Test
    fun endToEndDayClosingFeedsStreak() {
        val module = TS.module(ModuleSlot.SOCIAL).copy(nudge = NudgeSettings(openCap = 1))
        fun StreakSummary.close(rollover: DayRollover) =
            rollover.closed.fold(this) { summary, usage -> summary.adding(StreakRules.outcome(usage)) }
        val first = TS.runtime(module, TS.date(2026, 12, 3, 9)).rollOver(module, TS.date(2026, 12, 4, 9), TS.cal)
        val second = first.runtime.recordNudgeOpen(module, TS.date(2026, 12, 4, 10)).done
            .rollOver(module, TS.date(2026, 12, 5, 9), TS.cal)
        assertEquals(StreakSummary(current = 0, best = 1), StreakSummary().close(first).close(second))
    }
}
