package ch.phish.ungoon.features.modules

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.HistoryDay
import ch.phish.ungoon.core.rules.HistoryDayState
import ch.phish.ungoon.core.rules.HistoryWeek
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.EmptyState
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.RadioCard
import ch.phish.ungoon.ui.components.RadioCardGroup
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.SegmentedChoice
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import java.time.LocalDate
import java.time.format.TextStyle

/**
 * M10 for one module (StreakHistoryStore): the 90 closed days, the own counts of 7 and 30 days and the own Commit
 * reasons. Everything is read from this phone; nothing here is ever sent (D7, PR-2). No loading state: the data is
 * on the phone.
 */
@Composable
internal fun StreakHistoryScreen(core: AppCore, slot: ModuleSlot, onHelp: () -> Unit, onBack: () -> Unit) {
    val stored by core.stored.collectAsStateWithLifecycle()
    val snapshot = (stored as? StoredState.Ready)?.snapshot
    val now = rememberNow(core)
    // A slot code only: the choice of a module is not private and may be restored.
    var chosenCode by rememberSaveable { mutableStateOf(slot.code) }
    val slots = snapshot?.modules.orEmpty().map { it.id }.sorted()
    val shown = slots.firstOrNull { it.code == chosenCode } ?: slots.firstOrNull { it == slot } ?: slots.firstOrNull() ?: slot
    // Own typed reasons below (and custom labels in the picker): private with any module, like S6 and M7.
    PrivateScreen()
    val calendar = core.device.calendar()
    val view = snapshot?.let { historyView(it, shown, now, calendar) }

    LoggoutScreen(
        title = stringResource(R.string.modules_streaks),
        help = helpAction(onHelp),
        leave = LeaveAction(stringResource(R.string.common_back), onClick = onBack),
    ) {
        if (slots.size > 1) {
            ModulePicker(slots.map { it to moduleName(snapshot?.module(it), it) }, shown) { chosenCode = it.code }
        }
        if (view == null || view.history.isEmpty) {
            // M10-Empty.
            EmptyState(
                R.drawable.ic_calendar,
                stringResource(R.string.modules_no_days_yet),
                stringResource(R.string.modules_your_first_day_counts_from_midnight_tonight),
            )
            return@LoggoutScreen
        }
        CalendarCard(view)
        CountsCard(view)
        ReasonsCard(core, view)
    }
}

@Composable
private fun ColumnScope.ModulePicker(options: List<Pair<ModuleSlot, String>>, shown: ModuleSlot, onPick: (ModuleSlot) -> Unit) {
    SectionLabel(stringResource(R.string.modules_module))
    val isLarge = LocalDensity.current.fontScale >= LARGE_FONT
    if (options.size <= 3 && !isLarge) {
        SegmentedChoice(options.map { it.second }, options.indexOfFirst { it.first == shown }, { onPick(options[it].first) })
    } else {
        RadioCardGroup {
            options.forEach { (slot, name) -> RadioCard(name, null, slot == shown, { onPick(slot) }) }
        }
    }
}

@Composable
private fun ColumnScope.CalendarCard(view: HistoryView) {
    val summary = view.history.summary
    SectionLabel(stringResource(R.string.modules_last_90_days))
    LoggoutCard {
        val spoken = pluralStringResource(R.plurals.modules_current_streak_days, summary.current, summary.current) + ", " +
            pluralStringResource(R.plurals.modules_best_days, summary.best, summary.best)
        Text(
            stringResource(R.string.modules_now_d_best_d, "${summary.current}", "${summary.best}"),
            style = LoggoutType.headline,
            modifier = Modifier.semantics { heading(); contentDescription = spoken },
        )
        // At large text a grid of seven no longer fits: one line per day, as on the iPhone.
        if (LocalDensity.current.fontScale >= LARGE_FONT) {
            view.history.shownWeeks.forEach { WeekList(it) }
        } else {
            WeekdayHeader(view.history.shownWeeks.firstOrNull()?.start)
            view.history.shownWeeks.forEach { WeekRow(it) }
        }
        Legend(view.legend)
        if (view.history.days.any { it.protectionWasOff }) {
            Text(
                stringResource(R.string.modules_x_with_protection_was_off_a_permission),
                color = LoggoutTheme.colors.textSecondary,
                style = LoggoutType.footnote,
            )
        }
    }
}

@Composable
private fun ColumnScope.CountsCard(view: HistoryView) {
    SectionLabel(stringResource(R.string.modules_opens_and_requests))
    CardList(
        listOf<@Composable () -> Unit>(
            { SettingRow(stringResource(R.string.modules_last_7_days), value = countsLine(view.counts7)) },
            { SettingRow(stringResource(R.string.modules_last_30_days), value = countsLine(view.counts30)) },
        ),
    )
    Text(
        stringResource(R.string.modules_counted_on_this_phone_your_partner_sees),
        color = LoggoutTheme.colors.textSecondary,
        style = LoggoutType.footnote,
    )
}

@Composable
private fun countsLine(counts: ch.phish.ungoon.core.rules.HistoryCounts): String = stringResource(
    R.string.modules_extensions_requests_approved_denied,
    "${counts.extensions}", "${counts.requests}", "${counts.approvals}", "${counts.denials}",
)

@Composable
private fun ColumnScope.ReasonsCard(core: AppCore, view: HistoryView) {
    val dates = rememberDates(core)
    val german = LocalConfiguration.current.locales[0].language == "de"
    SectionLabel(stringResource(R.string.modules_your_reasons_never_sent_to, stringResource(R.string.app_name)))
    if (view.reasons.isEmpty()) {
        Text(stringResource(R.string.modules_no_reasons_in_the_last_90_days), color = LoggoutTheme.colors.textSecondary)
        return
    }
    val extension = stringResource(R.string.modules_extension)
    val extensionTag = stringResource(R.string.modules_extension_2)
    CardList(
        view.reasons.map { reason ->
            @Composable {
                val quoted = if (german) "„${reason.text}“" else "“${reason.text}”"
                val spokenWhen = dates.spokenDay(reason.at) + ", " + dates.time(reason.at)
                val spoken = listOfNotNull(spokenWhen, extension.takeIf { reason.isExtension }, quoted).joinToString(", ")
                Column(
                    Modifier.fillMaxWidth().padding(Spacing.m).clearAndSetSemantics { contentDescription = spoken },
                    Arrangement.spacedBy(Spacing.xxs),
                ) {
                    Text(
                        dates.dayYearTime(reason.at) + if (reason.isExtension) " $extensionTag" else "",
                        color = LoggoutTheme.colors.textSecondary,
                        style = LoggoutType.subhead,
                    )
                    Text(quoted)
                }
            }
        },
    )
}

/** The weekday letters above the grid, from the calendar's first weekday. Silent: every day names its date. */
@Composable
private fun WeekdayHeader(start: LocalDay?) {
    val locale = LocalConfiguration.current.locales[0]
    val first = start ?: return
    Row(Modifier.fillMaxWidth().clearAndSetSemantics {}) {
        repeat(DAYS_A_WEEK) { column ->
            val letter = LocalDate.ofEpochDay(first.adding(days = column).dayNumber).dayOfWeek
                .getDisplayName(TextStyle.NARROW_STANDALONE, locale)
            Text(
                letter,
                Modifier.weight(1f),
                color = LoggoutTheme.colors.textSecondary,
                style = LoggoutType.caption,
                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            )
        }
    }
}

@Composable
private fun WeekRow(week: HistoryWeek) {
    val label = weekLabel(week)
    Row(Modifier.fillMaxWidth().semantics { contentDescription = label }) {
        week.cells.forEach { day ->
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                if (day != null) {
                    val spoken = dayLabel(day)
                    Column(
                        Modifier.clearAndSetSemantics { contentDescription = spoken },
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        DaySymbol(day.state)
                        Text("${day.day.day}", color = LoggoutTheme.colors.textSecondary, style = LoggoutType.caption)
                    }
                }
            }
        }
    }
}

@Composable
private fun WeekList(week: HistoryWeek) {
    Text(weekLabel(week), style = LoggoutType.headline)
    week.days.forEach { day ->
        Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(Spacing.xs)) {
            Column(Modifier.clearAndSetSemantics {}) { DaySymbol(day.state) }
            Text(dayLabel(day))
        }
    }
}

@Composable
private fun Legend(states: List<HistoryDayState>) {
    FlowRow(
        Modifier.fillMaxWidth().semantics(mergeDescendants = true) {},
        horizontalArrangement = Arrangement.spacedBy(Spacing.s),
    ) {
        states.forEach { state ->
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.xxs), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.clearAndSetSemantics {}) { DaySymbol(state) }
                Text(stateWord(state), style = LoggoutType.footnote)
            }
        }
    }
}

/** A shape per state, so colour is never the only cue (wireframes M10: ■ clean ◩ assisted ✕ broken · off). */
@Composable
private fun DaySymbol(state: HistoryDayState) {
    val colors = LoggoutTheme.colors
    val (symbol, color) = when (state) {
        HistoryDayState.CLEAN -> "■" to colors.primary.fill
        HistoryDayState.ASSISTED -> "◩" to colors.primary.fill
        HistoryDayState.BROKEN -> "✕" to colors.text
        HistoryDayState.OFF -> "•" to colors.textSecondary
        HistoryDayState.NO_RECORD -> "□" to colors.textSecondary
    }
    Text(symbol, color = color, style = LoggoutType.headline)
}

@Composable
private fun stateWord(state: HistoryDayState): String = stringResource(
    when (state) {
        HistoryDayState.CLEAN -> R.string.modules_clean
        HistoryDayState.ASSISTED -> R.string.modules_assisted
        HistoryDayState.BROKEN -> R.string.modules_broken
        HistoryDayState.OFF -> R.string.common_off_2
        HistoryDayState.NO_RECORD -> R.string.modules_no_record_2
    },
)

/** "1 December 2026, broken, Protection was off, 1 approved unlock". */
@Composable
private fun dayLabel(day: HistoryDay): String {
    val parts = mutableListOf(spokenDate(day.day), stateWord(day.state))
    if (day.protectionWasOff) parts += stringResource(R.string.modules_protection_was_off)
    if (day.approvedUnlocks > 0) {
        parts += pluralStringResource(R.plurals.modules_approved_unlocks, day.approvedUnlocks, day.approvedUnlocks)
    }
    if (day.extensions > 0) parts += pluralStringResource(R.plurals.modules_n_extensions, day.extensions, day.extensions)
    return parts.joinToString(", ")
}

/** "Week of 30 November 2026: 3 clean, 1 broken". Zero counts are left out. */
@Composable
private fun weekLabel(week: HistoryWeek): String {
    val tally = week.tally
    val parts = listOfNotNull(
        stringResource(R.string.modules_n_clean, tally.clean).takeIf { tally.clean > 0 },
        stringResource(R.string.modules_n_assisted, tally.assisted).takeIf { tally.assisted > 0 },
        stringResource(R.string.modules_n_broken, tally.broken).takeIf { tally.broken > 0 },
        stringResource(R.string.modules_n_off, tally.off).takeIf { tally.off > 0 },
        stringResource(R.string.modules_no_record, tally.noRecord).takeIf { tally.noRecord > 0 },
    )
    val start = week.days.firstOrNull()?.day ?: week.start
    return stringResource(R.string.modules_week_of, spokenDate(start), parts.joinToString(", "))
}

@Composable
private fun spokenDate(day: LocalDay): String {
    val locale = LocalConfiguration.current.locales[0]
    val pattern = if (locale.language == "de") "d. MMMM yyyy" else "d MMMM yyyy"
    return java.time.format.DateTimeFormatter.ofPattern(pattern, locale).format(LocalDate.ofEpochDay(day.dayNumber))
}

private const val DAYS_A_WEEK = 7

/** From here the calendar is drawn as a list (200 % text). */
private const val LARGE_FONT = 1.5f
