package ch.phish.ungoon.core.rules

import java.time.Instant

/** M10: how one calendar day reads. The screen gives every state its own symbol and word, never only a colour. */
enum class HistoryDayState {
    CLEAN,
    ASSISTED,
    BROKEN,

    /** The module was off all day (ST-1). */
    OFF,

    /** Before the history starts, or a day a time-zone change skipped (SC-4). Neither counts nor breaks. */
    NO_RECORD,
    ;

    companion object {
        fun of(outcome: DayOutcome): HistoryDayState = when (outcome) {
            DayOutcome.CLEAN -> CLEAN
            DayOutcome.ASSISTED -> ASSISTED
            DayOutcome.BROKEN -> BROKEN
            DayOutcome.FROZEN -> OFF
        }
    }
}

/** M10: one cell of the calendar. */
data class HistoryDay(
    val day: LocalDay,
    val state: HistoryDayState,
    /** LV-6. */
    val extensions: Int = 0,
    /** UR-3. */
    val approvedUnlocks: Int = 0,
    private val protectionOff: Boolean = false,
) {
    /** ST-5: the day broke because the protection was off. */
    val protectionWasOff: Boolean get() = protectionOff && state == HistoryDayState.BROKEN
}

/** M10: how many days of each state, e.g. for a week's spoken summary. */
data class HistoryTally(
    val clean: Int = 0,
    val assisted: Int = 0,
    val broken: Int = 0,
    val off: Int = 0,
    val noRecord: Int = 0,
) {
    companion object {
        fun of(days: List<HistoryDay>): HistoryTally {
            val counts = days.groupingBy { it.state }.eachCount()
            fun count(state: HistoryDayState) = counts[state] ?: 0
            return HistoryTally(
                clean = count(HistoryDayState.CLEAN),
                assisted = count(HistoryDayState.ASSISTED),
                broken = count(HistoryDayState.BROKEN),
                off = count(HistoryDayState.OFF),
                noRecord = count(HistoryDayState.NO_RECORD),
            )
        }
    }
}

/** M10: one calendar row: always 7 [cells], null outside the 90 days. [start] may lie before them. */
data class HistoryWeek(val start: LocalDay, val cells: List<HistoryDay?>) {
    val days: List<HistoryDay> get() = cells.filterNotNull()
    val tally: HistoryTally get() = HistoryTally.of(days)
}

/** UR-6, LV-6 on M10: the user's own counts of the last 7 or 30 days. Shown on this phone only. */
data class HistoryCounts(
    val requests: Int = 0,
    val approvals: Int = 0,
    val denials: Int = 0,
    val extensions: Int = 0,
) {
    val isZero: Boolean get() = this == HistoryCounts()
}

/** M10 for one module. */
data class StreakHistory(
    /** The 90 days before the open day, oldest first. */
    val days: List<HistoryDay>,
    /** The same days as calendar rows. */
    val weeks: List<HistoryWeek>,
    /** ST-1: the same numbers as on Home. */
    val summary: StreakSummary,
) {
    /** M10-Empty: no closed day yet. Days with the module off are a history too. */
    val isEmpty: Boolean get() = days.all { it.state == HistoryDayState.NO_RECORD }

    /** The rows to draw: from the first week with a record on. Gaps after that stay (SC-4). */
    val shownWeeks: List<HistoryWeek>
        get() = weeks.dropWhile { week -> week.days.all { it.state == HistoryDayState.NO_RECORD } }

    val shownDays: List<HistoryDay> get() = shownWeeks.flatMap { it.days }
}

/** What stays stored after a trim, and the streak of everything older. */
data class TrimmedStreak(val kept: List<StreakDay>, val baseline: StreakSummary)

/**
 * ST-6, UR-6: M10 from the stored closed days (`StreakDay(closing)` after `ModuleRuntime.rollOver`).
 *
 * - The window is the 90 local days before the open day; today is not closed, so it is never shown.
 * - Days stay as recorded after a time-zone change (SC-4): two records of one day merge to the worst outcome with their
 *   counts added, and a skipped day shows "no record".
 * - Days older than the window leave the store, but their streak is kept ([trim]), so a streak longer than 90 days is
 *   never cut.
 */
object StreakHistoryBuilder {
    /** The [length] days before [openDay], oldest first. */
    fun window(openDay: LocalDay, length: Int = RuleConstants.STREAK_HISTORY_DAYS): List<LocalDay> =
        (length downTo 1).map { openDay.adding(days = -it) }

    /** M10 "Your reasons": the first moment of the window. Null for an empty window. */
    fun windowStart(
        openDay: LocalDay,
        calendar: LocalCalendar,
        length: Int = RuleConstants.STREAK_HISTORY_DAYS,
    ): Instant? = window(openDay, length).firstOrNull()?.let(calendar::start)

    fun build(
        records: List<StreakDay>,
        openDay: LocalDay,
        calendar: LocalCalendar,
        baseline: StreakSummary = StreakSummary(),
        length: Int = RuleConstants.STREAK_HISTORY_DAYS,
    ): StreakHistory {
        val merged = merge(records)
        val days = window(openDay, length).map { day ->
            val record = merged[day] ?: return@map HistoryDay(day, HistoryDayState.NO_RECORD)
            val detail = record.detail ?: DayDetail()
            HistoryDay(
                day = day,
                state = HistoryDayState.of(record.outcome),
                extensions = detail.extensions,
                approvedUnlocks = detail.approvedUnlocks,
                protectionOff = detail.protectionOff,
            )
        }
        return StreakHistory(days, weeks(days, calendar), StreakCalculator.summary(records, baseline))
    }

    /** Calendar rows that start on the calendar's first weekday. */
    fun weeks(days: List<HistoryDay>, calendar: LocalCalendar): List<HistoryWeek> = days
        .groupBy { it.day.adding(days = -calendar.column(it.day)) }
        .map { (start, inWeek) ->
            val byDay = inWeek.associateBy { it.day }
            HistoryWeek(start, cells = (0..6).map { byDay[start.adding(days = it)] })
        }

    /**
     * UR-6, LV-6: the last [lastDays] days (7 or 30). Requests and answers are the rolling figures the partner sees
     * too; extensions come from the closed days plus today's [todayExtensions].
     */
    fun counts(
        lastDays: Int,
        slot: ModuleSlot,
        records: List<StreakDay>,
        todayExtensions: Int,
        unlockHistory: List<UnlockRequestRecord>,
        openDay: LocalDay,
        now: Instant,
    ): HistoryCounts {
        val unlocks = UnlockRequestPolicy.counts(unlockHistory, lastDays, now)[slot] ?: UnlockCounts()
        val closedDays = window(openDay, lastDays - 1).toSet()
        val closedExtensions = records.filter { it.day in closedDays }.sumOf { it.detail?.extensions ?: 0 }
        return HistoryCounts(
            requests = unlocks.requests,
            approvals = unlocks.approvals,
            denials = unlocks.denials,
            extensions = closedExtensions + maxOf(0, todayExtensions),
        )
    }

    /**
     * After a day closes: keeps the days of the window and later, and adds every older one to the baseline, so the
     * streak over `kept` from the new baseline equals the streak over all days ever recorded.
     */
    fun trim(
        records: List<StreakDay>,
        baseline: StreakSummary,
        openDay: LocalDay,
        length: Int = RuleConstants.STREAK_HISTORY_DAYS,
    ): TrimmedStreak {
        val first = window(openDay, length).firstOrNull() ?: return TrimmedStreak(records, baseline)
        val (old, kept) = records.partition { it.day < first }
        return TrimmedStreak(kept.sortedBy { it.day }, StreakCalculator.summary(old, baseline))
    }

    private fun merge(records: List<StreakDay>): Map<LocalDay, StreakDay> = records
        .groupingBy { it.day }
        .reduce { _, merged, next ->
            StreakDay(
                day = next.day,
                outcome = maxOf(merged.outcome, next.outcome),
                detail = merged.detail?.let { own -> next.detail?.let(own::merged) ?: own } ?: next.detail,
            )
        }
}
