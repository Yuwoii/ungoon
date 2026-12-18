package ch.phish.ungoon.features.modules

import ch.phish.ungoon.core.rules.HistoryCounts
import ch.phish.ungoon.core.rules.HistoryDayState
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.StreakHistory
import ch.phish.ungoon.core.rules.StreakHistoryBuilder
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.data.state.CommitReason
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.state.runtime
import java.time.Instant

/** What M10 shows for one module, worked out from the stored days only (no loading, nothing sent). */
internal data class HistoryView(
    val history: StreakHistory,
    val counts7: HistoryCounts,
    val counts30: HistoryCounts,
    /** The own Commit reasons of the 90 days, newest first (LV-5, on this phone only). */
    val reasons: List<CommitReason>,
) {
    /** The fixed legend, plus "no record" when a drawn cell has none, so no symbol goes unexplained. */
    val legend: List<HistoryDayState>
        get() = LEGEND + listOfNotNull(
            HistoryDayState.NO_RECORD.takeIf { history.shownDays.any { it.state == HistoryDayState.NO_RECORD } },
        )

    private companion object {
        val LEGEND = listOf(HistoryDayState.CLEAN, HistoryDayState.ASSISTED, HistoryDayState.BROKEN, HistoryDayState.OFF)
    }
}

internal fun historyView(snapshot: DeviceSnapshot, slot: ModuleSlot, now: Instant, calendar: LocalCalendar): HistoryView {
    val records = snapshot.streakDays[slot].orEmpty()
    val usage = snapshot.runtime(slot, now, calendar).usage
    val openDay = usage.day
    val history = StreakHistoryBuilder.build(records, openDay, calendar, snapshot.streakBaselines[slot] ?: StreakSummary())
    fun counts(days: Int) = StreakHistoryBuilder.counts(
        days, slot, records, usage.commitExtensions, snapshot.unlockHistory, openDay, now,
    )
    val since = StreakHistoryBuilder.windowStart(openDay, calendar)
    val reasons = snapshot.journal.commitReasons
        .filter { it.slot == slot && since != null && it.at >= since }
        .sortedByDescending { it.at }
    return HistoryView(history, counts(WEEK), counts(MONTH), reasons)
}

private const val WEEK = 7
private const val MONTH = 30
