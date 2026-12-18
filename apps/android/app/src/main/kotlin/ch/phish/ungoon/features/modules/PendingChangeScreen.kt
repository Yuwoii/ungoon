package ch.phish.ungoon.features.modules

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.EditResult
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.InlineError
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.launch
import java.time.Duration

/** M8 as its own page (from M2's "View"): Waiting, Applied, Cancelled. */
@Composable
internal fun PendingChangeScreen(core: AppCore, slot: ModuleSlot, onHelp: () -> Unit, onBack: () -> Unit) {
    PrivateIfCustom(listOf(slot))
    val stored by core.stored.collectAsStateWithLifecycle()
    val module = (stored as? StoredState.Ready)?.snapshot?.module(slot)
    LoggoutScreen(
        title = stringResource(R.string.modules_pending_change),
        help = helpAction(onHelp),
        leave = LeaveAction(stringResource(R.string.common_back), onClick = onBack),
    ) {
        Text(moduleName(module, slot), color = LoggoutTheme.colors.textSecondary, style = LoggoutType.headline)
        PendingContent(core, slot, onCancelled = {})
    }
}

/**
 * The waiting change (LV-11): what changes, when, and "Cancel change" (always possible, at once). Also the end of
 * the 24 h path inside M7.
 */
@Composable
internal fun ColumnScope.PendingContent(core: AppCore, slot: ModuleSlot, onCancelled: () -> Unit) {
    val stored by core.stored.collectAsStateWithLifecycle()
    val matured by core.modules.matured.collectAsStateWithLifecycle()
    val people by core.people.collectAsStateWithLifecycle()
    val snapshot = (stored as? StoredState.Ready)?.snapshot
    val change = snapshot?.pending?.bySlot?.get(slot)
    val module = snapshot?.module(slot)
    val name = moduleName(module, slot)
    val now = rememberNow(core)
    val dates = rememberDates(core)
    val scope = rememberCoroutineScope()
    var didCancel by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val applied = matured.applied[slot]

    when {
        didCancel -> StatusBanner(BannerKind.Success, stringResource(R.string.modules_change_cancelled_stays_as_it_is, name))
        change != null -> {
            val current = module ?: change.base
            Text(
                if (change.proposed.level != current.level) {
                    stringResource(R.string.modules_x_to_x, levelName(current.level), levelName(change.proposed.level))
                } else {
                    gateSummary(GateRequest(change.base, change.proposed, ch.phish.ungoon.core.rules.ChangeGate.ApplyNow), name)
                },
                style = LoggoutType.title,
            )
            Text(stringResource(R.string.modules_applies_x, dates.dayTime(change.appliesAt)))
            Text(
                stringResource(R.string.common_x_left, durationText(Duration.between(now, change.appliesAt))),
                color = LoggoutTheme.colors.textSecondary,
            )
            people.partnerName?.let { Text(stringResource(R.string.modules_was_told_when_you_started, it)) }
            PrimaryButton(stringResource(R.string.modules_cancel_change), {
                scope.launch {
                    failed = core.modules.cancelWaiting(slot) != EditResult.DONE
                    if (!failed) {
                        didCancel = true
                        onCancelled()
                    }
                }
            })
            Text(
                stringResource(R.string.modules_starting_a_new_change_restarts_the_24),
                color = LoggoutTheme.colors.textSecondary,
                style = LoggoutType.subhead,
            )
            if (failed) InlineError(stringResource(R.string.common_couldnt_save_it_try_again))
        }
        applied != null -> {
            StatusBanner(
                BannerKind.Success,
                stringResource(R.string.modules_is_now_at, name, levelName(applied.proposed.level)),
                message = people.partnerName?.let { stringResource(R.string.modules_was_told_your_streak_carries_on, it) }
                    ?: stringResource(R.string.modules_your_streak_carries_on),
            )
            SecondaryButton(stringResource(R.string.common_ok), { core.modules.maturedSeen(slot) })
        }
        else -> Text(stringResource(R.string.modules_no_change_is_pending))
    }
}
