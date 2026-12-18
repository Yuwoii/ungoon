package ch.phish.ungoon.features.modules

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.LockPeriod
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.IconLine
import ch.phish.ungoon.ui.components.InlineError
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutDialog
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SegmentedChoice
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.launch
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

/** How long a lock period lasts. Its start is taken only when it is saved, so it always "starts now" (LV-8). */
internal sealed interface LockLength {
    data class Days(val days: Int) : LockLength

    /** A picked day; the period ends on it at the time of day it was set. */
    data class Until(val date: LocalDate) : LockLength
}

internal fun LockLength.end(from: Instant, calendar: LocalCalendar): Instant = when (this) {
    is LockLength.Days -> calendar.plusDays(from, days)
    is LockLength.Until -> date.atTime(from.atZone(calendar.zone).toLocalTime()).atZone(calendar.zone).toInstant()
}

/** A new period from [now]; null when the rules refuse it (out of 1 day … 1 year). */
internal fun LockLength.periodFrom(now: Instant, calendar: LocalCalendar): LockPeriod? =
    LockPeriod.make(now, end(now, calendar), calendar).valueOrNull

/** M6 for one module: Choose, Active (extend only) or Ended. */
@Composable
internal fun LockPeriodScreen(
    core: AppCore,
    slot: ModuleSlot,
    onHelp: () -> Unit,
    onChangeLevel: () -> Unit,
    onBack: () -> Unit,
) {
    PrivateIfCustom(listOf(slot))
    val stored by core.stored.collectAsStateWithLifecycle()
    val module = (stored as? StoredState.Ready)?.snapshot?.module(slot)
    val people by core.people.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    val now = rememberNow(core)
    val dates = rememberDates(core)
    val holder: EditHolder = viewModel()
    var error by remember { mutableStateOf<RuleError?>(null) }
    var failed by remember { mutableStateOf(false) }
    var restart by remember { mutableStateOf(false) }
    val name = moduleName(module, slot)

    holder.gate?.let { model ->
        GateScreen(core, model, onHelp, onClose = holder::closeGate, onDone = onBack)
        return
    }

    fun save(period: LockPeriod) {
        val current = module ?: return
        scope.launch {
            failed = false
            error = null
            when (val step = core.propose(current, current.copy(level = Level.LOCKDOWN, lockPeriod = period))) {
                EditStep.Saved -> onBack()
                is EditStep.Gate -> holder.open(core, step.request)
                is EditStep.Rejected -> error = step.error
                EditStep.NotSaved, EditStep.Moved -> failed = true
            }
        }
    }

    LoggoutScreen(
        title = stringResource(R.string.modules_lock_x, name),
        help = helpAction(onHelp),
        leave = LeaveAction(stringResource(R.string.common_back), onClick = onBack),
    ) {
        val active = module?.lockPeriod?.takeIf { module.hasActiveLockPeriod(now) }
        val ended = module?.lockPeriod?.takeIf { active == null && module.level == Level.LOCKDOWN }
        when {
            module == null -> Text(stringResource(R.string.modules_that_change_isnt_possible_right_now))
            active != null -> ExtendContent(core, active, now, dates) { save(it) }
            ended != null && !restart -> {
                StatusBanner(BannerKind.Success, stringResource(R.string.modules_your_lock_ended_on, dates.day(ended.end)))
                Text(stringResource(R.string.common_stays_at_lockdown, name))
                PrimaryButton(stringResource(R.string.modules_start_a_new_lock), { restart = true })
                SecondaryButton(stringResource(R.string.modules_change_level), onChangeLevel)
                // M6-Ended "(solo: 24 h wait)": without a partner, lowering it waits 24 h (brief D5).
                if (!people.hasPartner) Note(stringResource(R.string.modules_android_solo_wait))
            }
            else -> LockChooser(core, holder.lock) { length ->
                val period = length.periodFrom(core.device.now(), core.device.calendar())
                if (period == null) error = RuleError.InvalidLockPeriod else save(period)
            }
        }
        error?.let { InlineError(ruleErrorText(it, dates)) }
        if (failed) InlineError(stringResource(R.string.common_couldnt_save_it_try_again))
    }
}

/** M6-Choose: presets or a day, the end, and one confirmation (it can't be undone). */
@Composable
internal fun ColumnScope.LockChooser(core: AppCore, choice: LockChoice, onLock: (LockLength) -> Unit) {
    val dates = rememberDates(core)
    val now = rememberNow(core)
    val calendar = core.device.calendar()
    val presets = RuleConstants.lockPeriodPresetDays
    // Kept by the caller's view model, so a turn of the phone keeps the choice.
    var selected by choice::preset
    var picked by choice::picked
    var isPicking by remember { mutableStateOf(false) }
    var isConfirming by remember { mutableStateOf(false) }
    val length: LockLength = if (selected == presets.size) {
        picked?.let { LockLength.Until(it) } ?: LockLength.Days(presets.last())
    } else {
        LockLength.Days(presets[selected])
    }
    val end = length.end(now, calendar)
    val days = Duration.between(now, end).toDays().toInt().coerceAtLeast(1)

    Text(stringResource(R.string.modules_for_how_long_you_cant_shorten_or))
    val options = presets.map { if (it == 365) stringResource(R.string.modules_1_y) else stringResource(R.string.common_n_d, it) } +
        stringResource(R.string.modules_pick_a_date)
    SegmentedChoice(options, selected, { index ->
        selected = index
        if (index == presets.size) isPicking = true
    })
    Text(stringResource(R.string.modules_ends_x, dates.dayTime(end)), color = LoggoutTheme.colors.textSecondary)
    PrimaryButton(pluralStringResource(R.plurals.modules_lock_for_days, days, days), { isConfirming = true })

    if (isPicking) {
        DayPicker(
            first = calendar.day(now).let { LocalDate.ofEpochDay(it.dayNumber + 1) },
            last = LocalDate.ofEpochDay(calendar.day(now).dayNumber + RuleConstants.LOCK_PERIOD_MAXIMUM_DAYS),
            onPicked = { picked = it; isPicking = false },
            onCancel = {
                isPicking = false
                if (picked == null) selected = LockChoice().preset
            },
        )
    }
    if (isConfirming) {
        LoggoutDialog(
            title = stringResource(R.string.modules_lock_until, dates.dayTime(end)),
            message = stringResource(R.string.modules_you_cant_undo_this),
            confirm = UiAction(stringResource(R.string.modules_lock)) {
                isConfirming = false
                onLock(length)
            },
            dismiss = UiAction(stringResource(R.string.common_cancel)) { isConfirming = false },
        )
    }
}

/** M6-Active: only a later end is possible, at most a year from now. */
@Composable
private fun ColumnScope.ExtendContent(
    core: AppCore,
    active: LockPeriod,
    now: Instant,
    dates: Dates,
    onExtend: (LockPeriod) -> Unit,
) {
    val calendar = core.device.calendar()
    val steps = listOf(7, 30)
    var selected by remember { mutableStateOf(0) }
    var picked by remember { mutableStateOf<LocalDate?>(null) }
    var isPicking by remember { mutableStateOf(false) }
    var refused by remember { mutableStateOf(false) }
    val newEnd = if (selected == steps.size) {
        picked?.let { LockLength.Until(it).end(active.end, calendar) } ?: active.end
    } else {
        calendar.plusDays(active.end, steps[selected])
    }

    IconLine(R.drawable.ic_calendar, stringResource(R.string.common_locked_until, dates.dayYearTime(active.end)))
    Text(
        stringResource(R.string.common_x_left, durationText(Duration.between(now, active.end))),
        color = LoggoutTheme.colors.textSecondary,
    )
    Text(stringResource(R.string.modules_extend), style = LoggoutType.headline)
    val options = steps.map { "+" + stringResource(R.string.common_n_d, it) } + stringResource(R.string.modules_pick_a_date)
    SegmentedChoice(options, selected, { index ->
        selected = index
        if (index == steps.size) isPicking = true
    })
    Text(stringResource(R.string.modules_ends_x, dates.dayTime(newEnd)), color = LoggoutTheme.colors.textSecondary)
    PrimaryButton(stringResource(R.string.modules_extend), {
        val longer = active.extended(newEnd, core.device.now(), calendar).valueOrNull
        refused = longer == null || newEnd == active.end
        if (!refused && longer != null) onExtend(longer)
    })
    if (refused) InlineError(stringResource(R.string.modules_pick_an_end_date_1_day_to))
    Text(
        stringResource(R.string.modules_theres_no_way_to_shorten_or_end),
        color = LoggoutTheme.colors.textSecondary,
        style = LoggoutType.subhead,
    )
    if (isPicking) {
        DayPicker(
            first = LocalDate.ofEpochDay(calendar.day(active.end).dayNumber + 1),
            last = LocalDate.ofEpochDay(calendar.day(now).dayNumber + RuleConstants.LOCK_PERIOD_MAXIMUM_DAYS),
            onPicked = { picked = it; isPicking = false },
            onCancel = {
                isPicking = false
                if (picked == null) selected = 0
            },
        )
    }
}

/** "Pick a date": days outside [first] … [last] cannot be picked, so no error is needed. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DayPicker(first: LocalDate, last: LocalDate, onPicked: (LocalDate) -> Unit, onCancel: () -> Unit) {
    val range = remember(first, last) {
        object : SelectableDates {
            override fun isSelectableDate(utcTimeMillis: Long): Boolean {
                val day = Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate()
                return day in first..last
            }

            override fun isSelectableYear(year: Int): Boolean = year in first.year..last.year
        }
    }
    val state = rememberDatePickerState(
        initialSelectedDateMillis = first.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
        selectableDates = range,
    )
    DatePickerDialog(
        onDismissRequest = onCancel,
        confirmButton = {
            TextButton({
                state.selectedDateMillis?.let {
                    onPicked(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate())
                } ?: onCancel()
            }) { Text(stringResource(R.string.common_done)) }
        },
        dismissButton = { TextButton(onCancel) { Text(stringResource(R.string.common_cancel)) } },
    ) { DatePicker(state) }
}
