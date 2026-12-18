package ch.phish.ungoon.features.modules

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.components.InlineError
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LevelCard
import ch.phish.ungoon.ui.components.LevelCardState
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.launch

/** What the button of M4 does for a chosen level (LevelPickerStore outcomes). */
internal enum class LevelChoice { KEEP, STRICTER_NOW, NEEDS_LOCK_PERIOD, WEAKER }

internal fun levelChoice(current: Module, chosen: Level, hasPartner: Boolean, hasActiveLock: Boolean): LevelChoice = when {
    chosen == current.level -> LevelChoice.KEEP
    chosen == Level.LOCKDOWN && !hasPartner && !hasActiveLock -> LevelChoice.NEEDS_LOCK_PERIOD
    chosen > current.level -> LevelChoice.STRICTER_NOW
    else -> LevelChoice.WEAKER
}

/** M4: stricter applies at once (LV-9); weaker goes through M7 at the current level's price (LV-10, LV-11). */
@Composable
internal fun LevelScreen(
    core: AppCore,
    slot: ModuleSlot,
    onHelp: () -> Unit,
    onLockPeriod: () -> Unit,
    onAddPartner: () -> Unit,
    onBack: () -> Unit,
) {
    PrivateIfCustom(listOf(slot))
    val stored by core.stored.collectAsStateWithLifecycle()
    val people by core.people.collectAsStateWithLifecycle()
    val module = (stored as? StoredState.Ready)?.snapshot?.module(slot)
    val scope = rememberCoroutineScope()
    val now = rememberNow(core)
    // In the screen's view model: the tapped level and an open M7 (with its reason) survive a turn of the phone.
    val holder: EditHolder = viewModel()
    val chosen = holder.level ?: module?.level ?: Level.NUDGE
    var problem by remember { mutableStateOf<String?>(null) }
    val notSaved = stringResource(R.string.common_couldnt_save_it_try_again)
    val notPossible = stringResource(R.string.modules_that_change_isnt_possible_right_now)
    val name = moduleName(module, slot)

    holder.gate?.let { model ->
        GateScreen(core, model, onHelp, onClose = holder::closeGate, onDone = onBack)
        return
    }

    LoggoutScreen(
        title = stringResource(R.string.modules_x_level, name),
        help = helpAction(onHelp),
        leave = LeaveAction(stringResource(R.string.common_back), onClick = onBack),
    ) {
        if (module == null) {
            Text(notPossible)
            return@LoggoutScreen
        }
        for (level in Level.entries) {
            val levelText = levelName(level)
            val note = when {
                level == module.level -> stringResource(R.string.modules_current)
                level < module.level -> stringResource(R.string.modules_less_strict)
                else -> null
            }
            val description = stringResource(levelDescriptionRes(level))
            val summary = levelSummary(module, level)
            LevelCard(
                LevelCardState(
                    level = level,
                    name = levelText,
                    description = description,
                    summary = summary,
                    note = note,
                    spoken = listOfNotNull(levelText, note, description, summary).joinToString(". "),
                ),
                selected = chosen == level,
                onSelect = { holder.level = level },
            )
        }
        val choice = levelChoice(module, chosen, people.hasPartner, module.hasActiveLockPeriod(now))
        when (choice) {
            LevelChoice.WEAKER -> Text(
                stringResource(R.string.modules_this_makes_less_strict, name) + " " + stringResource(priceRes(module.level, people.hasPartner)),
                color = LoggoutTheme.colors.textSecondary,
                style = LoggoutType.subhead,
            )
            LevelChoice.NEEDS_LOCK_PERIOD -> Text(
                stringResource(R.string.modules_you_have_no_partner_so_lockdown_needs_2),
                color = LoggoutTheme.colors.textSecondary,
                style = LoggoutType.subhead,
            )
            else -> Unit
        }
        problem?.let { InlineError(it) }
        when (choice) {
            LevelChoice.KEEP -> SecondaryButton(stringResource(R.string.modules_keep_x, levelName(module.level)), onBack)
            // M4-NeedsLockPeriod: three choices (wireframes, 2026-12-05). "Add a partner first" saves nothing.
            LevelChoice.NEEDS_LOCK_PERIOD -> {
                PrimaryButton(stringResource(R.string.modules_set_a_lock_period), onLockPeriod)
                SecondaryButton(stringResource(R.string.modules_add_a_partner_first), onAddPartner)
                SecondaryButton(stringResource(R.string.modules_lower_to_commit), { holder.level = Level.COMMIT })
            }
            LevelChoice.STRICTER_NOW, LevelChoice.WEAKER -> PrimaryButton(
                stringResource(if (choice == LevelChoice.WEAKER) R.string.common_continue else R.string.modules_make_stricter_now),
                {
                    scope.launch {
                        problem = null
                        when (val step = core.propose(module, module.copy(level = chosen))) {
                            EditStep.Saved -> onBack()
                            EditStep.Moved -> Unit
                            EditStep.NotSaved -> problem = notSaved
                            is EditStep.Gate -> holder.open(core, step.request)
                            is EditStep.Rejected ->
                                if (step.error == RuleError.LockdownWithoutPartnerNeedsLockPeriod) onLockPeriod()
                                else problem = notPossible
                        }
                    }
                },
            )
        }
        if (choice == LevelChoice.WEAKER) {
            SecondaryButton(stringResource(R.string.modules_keep_x, levelName(module.level)), onBack)
        }
    }
}

/** The price of a weakening is set by the level it leaves (LV-10). */
private fun priceRes(current: Level, hasPartner: Boolean): Int = when (current) {
    Level.NUDGE -> R.string.modules_at_pause_first_that_means_a_short
    Level.COMMIT -> R.string.modules_at_commit_that_means_a_wait_and
    Level.LOCKDOWN ->
        if (hasPartner) R.string.modules_at_lockdown_that_means_your_partner_says
        else R.string.modules_at_lockdown_without_a_partner_that_means
}
