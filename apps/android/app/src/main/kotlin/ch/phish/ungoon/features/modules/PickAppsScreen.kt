package ch.phish.ungoon.features.modules

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.blocking.api.InstalledApp
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.ShieldTargetSet
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.components.Avatar
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.CheckRow
import ch.phish.ungoon.ui.components.InlineError
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.withText
import kotlinx.coroutines.launch

/**
 * M3 for a module that exists (also the "Resume" after the permissions). Saving goes through the gate path.
 * [onSaved] gets the number of apps now picked (M3-Saved on M2); [onBack] leaves without saving.
 */
@Composable
internal fun PickAppsScreen(
    core: AppCore,
    slot: ModuleSlot,
    onHelp: () -> Unit,
    onSaved: (Int) -> Unit,
    onBack: () -> Unit,
) {
    val stored by core.stored.collectAsStateWithLifecycle()
    val snapshot = (stored as? StoredState.Ready)?.snapshot
    val module = snapshot?.module(slot)
    val scope = rememberCoroutineScope()
    val holder: EditHolder = viewModel()
    var problem by remember { mutableStateOf<String?>(null) }
    val notSaved = stringResource(R.string.common_couldnt_save_it_try_again)
    val notPossible = stringResource(R.string.modules_that_change_isnt_possible_right_now)

    holder.gate?.let { model ->
        GateScreen(core, model, onHelp, onClose = holder::closeGate, onDone = {
            onSaved(model.request.proposed.targets.packages.size)
        })
        return
    }

    val name = moduleName(module, slot)
    AppPicker(
        core = core,
        title = name,
        kind = slot.kind,
        initial = module?.targets?.packages.orEmpty(),
        state = holder.picker,
        problem = problem,
        onHelp = onHelp,
        onBack = onBack,
        onSave = { picked ->
            val current = module ?: return@AppPicker
            // A module that waited for the permissions is switched on with its first apps.
            val wasWaiting = slot in snapshot.awaitingAccessSlots
            val proposed = current.copy(targets = ShieldTargetSet(picked), isEnabled = current.isEnabled || wasWaiting)
            scope.launch {
                problem = null
                when (val step = core.propose(current, proposed)) {
                    EditStep.Saved -> onSaved(proposed.targets.packages.size)
                    EditStep.Moved -> problem = notPossible
                    EditStep.NotSaved -> problem = notSaved
                    is EditStep.Gate -> holder.open(core, step.request)
                    is EditStep.Rejected -> problem = notPossible
                }
            }
        },
    )
}

/**
 * The picker itself, shared by M3 and the "add" flow. Labels and icons come from the phone's package manager while
 * the screen is open; they are never stored, logged or sent (D6/D7), and the screen is private.
 */
@Composable
internal fun AppPicker(
    core: AppCore,
    title: String,
    kind: ModuleKind,
    initial: Set<String>,
    state: PickerState,
    problem: String?,
    onHelp: () -> Unit,
    onBack: () -> Unit,
    onSave: (Set<String>) -> Unit,
    saveLabel: String = stringResource(R.string.common_save),
) {
    PrivateScreen()
    val installed by produceState<List<InstalledApp>?>(null, core) { value = core.services.blocking.installedApps() }
    // The caller's view model keeps the ticks and the search: memory only, never saved state (AppCore).
    val selected = state.selected ?: initial

    LoggoutScreen(
        title = stringResource(R.string.modules_pick_apps),
        help = helpAction(onHelp),
        leave = LeaveAction(stringResource(R.string.common_back), onClick = onBack),
    ) {
        Text(title, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.headline)
        val apps = installed
        if (apps == null) {
            LoadingRow(stringResource(R.string.modules_android_loading_apps))
            return@LoggoutScreen
        }
        val choice = PickerChoice(apps, selected)
        when (kind) {
            ModuleKind.PORN -> Note(stringResource(R.string.modules_picker_note_porn))
            ModuleKind.GAMBLING -> Note(stringResource(R.string.modules_picker_note_gambling))
            ModuleKind.GAMING -> Note(stringResource(R.string.android_picker_new_games))
            else -> Unit
        }
        if (choice.gone.isNotEmpty()) StatusBanner(BannerKind.Warning, stringResource(R.string.android_apps_gone))
        LoggoutTextField(
            value = state.query,
            onValueChange = { state.query = it },
            label = stringResource(R.string.android_picker_search),
            isPrivate = true,
        )
        for ((group, list) in choice.groups(groupOrder(kind), state.query)) {
            SectionLabel(stringResource(group.titleRes()))
            val notAll = list.count { it.pkg !in selected }
            // A group of one needs no "Select all 1": its own row is the same tap.
            if (notAll > 0 && list.size > 1 && state.query.isBlank()) {
                QuietButton(stringResource(R.string.android_picker_select_group, list.size), {
                    state.selected = choice.selectAll(group).selected
                })
            }
            CardList(
                list.map { app ->
                    @Composable {
                        CheckRow(
                            title = app.label,
                            checked = app.pkg in selected,
                            onCheckedChange = { state.selected = PickerChoice(apps, selected).toggle(app.pkg).selected },
                            icon = { AppIcon(core, app.pkg, app.label) },
                        )
                    }
                },
            )
        }
        Note(stringResource(R.string.android_picker_group_note))
        if (choice.picksMessagesApp) StatusBanner(BannerKind.Warning, stringResource(R.string.android_picker_messages_warning))
        if (choice.picksAllBrowsers) StatusBanner(BannerKind.Warning, stringResource(R.string.android_picker_all_browsers_warning))
        Note(stringResource(R.string.android_picker_hidden))
        Note(stringResource(R.string.android_picker_private))
        problem?.let { InlineError(it) }
        val count = selected.size
        PrimaryButton(
            if (count == 0) saveLabel else "$saveLabel · " + pluralStringResource(R.plurals.modules_n_apps, count, count),
            { onSave(selected) },
            enabled = choice.canSave,
        )
        if (!choice.canSave) Note(stringResource(R.string.modules_android_pick_one_installed))
    }
}

private fun PickerGroup.titleRes(): Int = when (this) {
    PickerGroup.GAMES -> R.string.android_picker_group_games
    PickerGroup.SOCIAL -> R.string.android_picker_group_social
    PickerGroup.BROWSERS -> R.string.android_picker_group_browsers
    PickerGroup.OTHER -> R.string.android_picker_group_other
}

/**
 * The app's own icon, read from the phone for this frame only. Silent: the row's title names the app. An app without
 * an icon (or while it loads) shows its initials, never an empty space.
 */
@Composable
internal fun AppIcon(core: AppCore, pkg: String, label: String, side: Dp = 32.dp) {
    val shown = side.withText()
    val px = with(LocalDensity.current) { shown.roundToPx() }
    val bitmap by produceState<android.graphics.Bitmap?>(null, pkg, px) { value = core.services.blocking.icon(pkg, px) }
    val icon = bitmap
    if (icon != null) {
        Image(icon.asImageBitmap(), contentDescription = null, modifier = Modifier.size(shown))
    } else {
        Avatar(label, side = side)
    }
}

@Composable
internal fun ColumnScope.Note(text: String) =
    Text(text, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
