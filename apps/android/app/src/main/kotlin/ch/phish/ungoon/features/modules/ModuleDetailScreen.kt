package ch.phish.ungoon.features.modules

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.rules.ChangeGate
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.data.state.OpenWeakeningRequest
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.state.streak
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.DestructiveButton
import ch.phish.ungoon.ui.components.EmptyState
import ch.phish.ungoon.ui.components.InlineError
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LevelBadge
import ch.phish.ungoon.ui.components.LoggoutDialog
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.ProtectionLabel
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** Where M2 leads. */
internal class DetailActions(
    val help: () -> Unit,
    val back: () -> Unit,
    val pickApps: () -> Unit,
    val websites: () -> Unit,
    val level: () -> Unit,
    val lockPeriod: () -> Unit,
    val pending: () -> Unit,
    val streak: () -> Unit,
    val protectionInfo: () -> Unit,
)

/** M2: one module. Every edit goes through [propose] (the gate path); M7 is drawn in place of this screen. */
@Composable
internal fun ModuleDetailScreen(
    core: AppCore,
    slot: ModuleSlot,
    actions: DetailActions,
    savedCount: StateFlow<Int?>? = null,
) {
    PrivateScreen() // the custom label and the number of picked apps
    val stored by core.stored.collectAsStateWithLifecycle()
    val notCovered by core.services.blocking.notCovered.collectAsStateWithLifecycle()
    val people by core.people.collectAsStateWithLifecycle()
    val saved = savedCount?.collectAsStateWithLifecycle()?.value
    val snapshot = (stored as? StoredState.Ready)?.snapshot
    val module = snapshot?.module(slot)
    val scope = rememberCoroutineScope()
    val now = rememberNow(core)
    val dates = rememberDates(core)
    // The open M7 (with a typed reason) survives a turn of the phone in the screen's view model.
    val holder: EditHolder = viewModel()
    var askDelete by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    val notSaved = stringResource(R.string.common_couldnt_save_it_try_again)
    val notPossible = stringResource(R.string.modules_that_change_isnt_possible_right_now)

    holder.gate?.let { model ->
        GateScreen(core, model, actions.help, onClose = holder::closeGate, onDone = {
            holder.closeGate()
            if (model.request.isDelete) actions.back()
        })
        return
    }

    fun edit(current: Module, proposed: Module) = scope.launch {
        problem = null
        when (val step = core.propose(current, proposed)) {
            EditStep.Saved, EditStep.Moved -> Unit
            EditStep.NotSaved -> problem = notSaved
            is EditStep.Gate -> holder.open(core, step.request)
            // The needs-lock-period card below says why and offers both ways out.
            is EditStep.Rejected ->
                if (step.error != RuleError.LockdownWithoutPartnerNeedsLockPeriod) problem = notPossible
        }
    }

    val name = moduleName(module, slot)
    LoggoutScreen(
        title = name,
        help = helpAction(actions.help),
        leave = LeaveAction(stringResource(R.string.common_back), onClick = actions.back),
    ) {
        if (module == null) {
            // Deleted meanwhile, or never there: nothing here claims anything.
            EmptyState(
                R.drawable.ic_info,
                stringResource(R.string.modules_nothing_picked_yet),
                stringResource(R.string.modules_that_change_isnt_possible_right_now),
                action = UiAction(stringResource(R.string.common_back), actions.back),
            )
            return@LoggoutScreen
        }
        val status = HomeRules.rowStatus(core.access.protection(module), notCovered)
        ProtectionLabel(status.look(), stringResource(status.textRes()))
        val lock = module.lockPeriod?.takeIf { module.hasActiveLockPeriod(now) }
        DetailBanners(
            core,
            DetailFacts(module, status, snapshot, people, saved, now),
            name,
            actions,
            edit = { proposed -> edit(module, proposed) },
            openGate = { holder.open(core, it) },
        )

        SectionLabel(stringResource(R.string.modules_targets))
        val count = module.targets.packages.size
        val rows = buildList<@Composable () -> Unit> {
            add {
                SettingRow(
                    stringResource(R.string.modules_pick_apps),
                    value = if (count == 0) stringResource(R.string.modules_nothing_picked)
                    else pluralStringResource(R.plurals.modules_n_apps, count, count),
                    onClick = actions.pickApps,
                )
            }
            // M2-Loaded: up to 3 app chips. Labels and icons are read on this phone for the frame only (D6/D7).
            if (count > 0) add { AppChips(core, module.targets.packages) }
            if (module.kind != ModuleKind.SOCIAL && module.kind != ModuleKind.GAMING) {
                add { SettingRow(stringResource(R.string.android_websites_title), onClick = actions.websites) }
            }
        }
        CardList(rows)

        SectionLabel(stringResource(R.string.modules_level))
        CardList(
            listOf<@Composable () -> Unit>(
                // M2-Locked: nothing can get weaker, and Lockdown has nothing stricter, so the row only shows.
                {
                    SettingRow(
                        levelName(module.level),
                        description = stringResource(levelDescriptionRes(module.level)),
                        onClick = actions.level.takeIf { lock == null },
                    )
                },
                { LevelSettings(module) },
            ) + if (module.level == Level.LOCKDOWN) {
                listOf<@Composable () -> Unit>({
                    SettingRow(
                        stringResource(R.string.modules_lock_period),
                        value = lock?.let { dates.day(it.end) } ?: stringResource(R.string.modules_set),
                        onClick = actions.lockPeriod,
                    )
                })
            } else {
                emptyList()
            },
        )

        SectionLabel(stringResource(R.string.modules_streak))
        val streak = snapshot.streak(slot)
        CardList(
            listOf<@Composable () -> Unit>({
                SettingRow(
                    stringResource(R.string.modules_streak_history),
                    value = stringResource(R.string.modules_d_best, "${streak.current}", "${streak.best}"),
                    onClick = actions.streak,
                )
            }),
        )

        problem?.let { InlineError(it) }
        if (module.isEnabled) {
            SecondaryButton(
                if (lock != null) stringResource(R.string.modules_turn_off_locked_until, dates.day(lock.end))
                else stringResource(R.string.modules_turn_off, name),
                { edit(module, module.copy(isEnabled = false)) },
                // M2-Locked: weakening controls are disabled and show the date (wireframes).
                enabled = lock == null,
            )
        }
        DestructiveButton(stringResource(R.string.modules_delete_module), {
            problem = null
            val request = core.deleteRequest(module)
            if (request == null) askDelete = true else holder.open(core, request)
        })

        if (askDelete) {
            LoggoutDialog(
                title = stringResource(R.string.modules_delete_x_2, name),
                message = stringResource(R.string.modules_its_picks_settings_and_streak_history_are),
                confirm = UiAction(stringResource(R.string.modules_delete_module)) {
                    askDelete = false
                    scope.launch {
                        when (core.deleteNow(module)) {
                            EditStep.Saved -> actions.back()
                            EditStep.NotSaved -> problem = notSaved
                            else -> problem = notPossible
                        }
                    }
                },
                dismiss = UiAction(stringResource(R.string.common_cancel)) { askDelete = false },
                destructive = true,
            )
        }
    }
}

/** What the level means with this module's numbers. Read only here; M4 changes the level. */
@Composable
private fun LevelSettings(module: Module) {
    when (module.level) {
        Level.NUDGE -> SettingRow(
            stringResource(R.string.modules_pause_and_opens),
            value = pluralStringResource(
                R.plurals.modules_s_pause_opens_a_day, module.nudge.openCap, "${module.nudge.pauseSeconds}", module.nudge.openCap,
            ),
        )
        Level.COMMIT -> SettingRow(
            stringResource(R.string.modules_open_time),
            value = stringResource(R.string.modules_min_a_day, "${module.commit.allowanceMinutes}"),
            description = stringResource(R.string.modules_wait_grows),
        )
        Level.LOCKDOWN -> SettingRow(stringResource(R.string.modules_blocks), value = stringResource(R.string.modules_all_day_every_day))
    }
}

/** How many app chips M2 shows (wireframes M2: "up to 3 Label(token) chips"). */
internal const val APP_CHIPS_SHOWN = 3

/** The first apps of a module as chips, sorted by label. Never stored, logged or sent; the screen is private. */
@Composable
private fun AppChips(core: AppCore, packages: Set<String>) {
    val labels by produceState<List<Pair<String, String>>?>(null, packages) {
        value = packages.mapNotNull { pkg -> core.services.blocking.label(pkg)?.let { pkg to it } }
            .sortedBy { it.second.lowercase() }
            .take(APP_CHIPS_SHOWN)
    }
    val shown = labels ?: return
    if (shown.isEmpty()) return
    FlowRow(
        Modifier.fillMaxWidth().padding(horizontal = Spacing.m, vertical = Spacing.s),
        horizontalArrangement = Arrangement.spacedBy(Spacing.xs),
        verticalArrangement = Arrangement.spacedBy(Spacing.xs),
    ) {
        shown.forEach { (pkg, label) ->
            Row(
                Modifier
                    .clip(LoggoutShapes.pill)
                    .background(LoggoutTheme.colors.fill)
                    .padding(horizontal = Spacing.s, vertical = Spacing.xxs),
                horizontalArrangement = Arrangement.spacedBy(Spacing.xxs),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                AppIcon(core, pkg, label, side = 20.dp)
                Text(label, style = LoggoutType.footnote, color = LoggoutTheme.colors.text)
            }
        }
    }
}
