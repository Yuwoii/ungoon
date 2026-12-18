package ch.phish.ungoon.features.partner

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.app.title
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.LevelBadge
import ch.phish.ungoon.ui.components.ReflowRow
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import kotlinx.coroutines.launch

/**
 * P10-Ask before an invite or a partner-back request (PA-8). The answer is stored on the server first; until that
 * worked no invite or request is made ([onStored] is not called). [partner] null = no partner known yet.
 */
@Composable
internal fun ColumnScope.KindsAskContent(
    core: AppCore,
    partner: String?,
    onStored: () -> Unit,
    withTitle: Boolean = true,
    saving: KindsAskSaving = remember { KindsAskSaving() },
) {
    var failed by remember { mutableStateOf(false) }
    val modules = core.device.snapshot?.modules.orEmpty().map { it.id to it.level }
    fun answer(listed: Set<ModuleKind>?) {
        if (saving.isSaving) return
        saving.isSaving = true
        failed = false
        // Survives the screen: a half-awaited write is a lost answer.
        core.services.scope.launch {
            val stored = core.consent.answerBeforePairing(listed).errorOrNull == null
            saving.isSaving = false
            failed = !stored
            if (stored) onStored()
        }
    }
    KindsAskWords(partner, modules, withTitle)
    if (failed) StatusBanner(BannerKind.Error, stringResource(R.string.common_couldnt_save_it_try_again))
    val savingText = if (saving.isSaving) stringResource(R.string.partner_saving) else null
    // Both look the same on purpose: no nudge towards either answer.
    SecondaryButton(stringResource(R.string.partner_show_module_kinds), {
        // PA-8: a yes covers exactly the rows listed above, the modules on this phone. Before an invite or an
        // ask-back no earlier kinds are listed (iOS `ModuleKindsAskStore`: `.invite, .askBack: []`), so none
        // may be agreed: a stale kind would later skip P10-NewKind.
        answer(core.consent.deviceKinds)
    }, enabled = !saving.isSaving, loadingText = savingText)
    SecondaryButton(stringResource(R.string.partner_dont_show_kinds), { answer(null) }, enabled = !saving.isSaving)
}

/** Whether the P10 answer is being written; the sheet holds it so it cannot be swiped away meanwhile. */
@Stable
internal class KindsAskSaving {
    var isSaving by mutableStateOf(false)
}

/** The words of P10-Ask; on their own for screenshots. */
@Composable
internal fun ColumnScope.KindsAskWords(
    partner: String?,
    modules: List<Pair<ModuleSlot, Level>>,
    withTitle: Boolean = true,
) {
    if (withTitle) Text(kindsAskTitle(partner), Modifier.semantics { heading() }, style = LoggoutType.title)
    if (modules.isEmpty()) {
        Text(stringResource(R.string.partner_no_modules_yet_well_ask_again_before), color = LoggoutTheme.colors.textSecondary)
    } else {
        Column(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(Spacing.xs)) {
            Text(
                if (partner == null) {
                    stringResource(R.string.partner_your_partner_would_see)
                } else {
                    stringResource(R.string.partner_would_see, partner)
                },
                style = LoggoutType.headline,
            )
            modules.forEach { (slot, level) ->
                val levelName = stringResource(level.title)
                ReflowRow(
                    leading = { Text(stringResource(slot.title)) },
                    trailing = { LevelBadge(level, levelName, stringResource(R.string.common_level_x, levelName)) },
                )
            }
        }
    }
    Text(stringResource(R.string.partner_a_modules_kind_can_show_what_youre))
    Text(
        if (partner == null) {
            stringResource(R.string.partner_without_it_your_partner_sees_only_an)
        } else {
            stringResource(R.string.partner_without_it_sees_only_an_overall_state, partner)
        },
    )
}

/**
 * P10-Ask as a sheet (ask back from P1 or P5). It has no close button (wireframes P10): swiping it away is no answer
 * and sends nothing. While the answer is being written it cannot be swiped away (iOS `interactiveDismissDisabled`).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun KindsAskSheet(core: AppCore, partner: String, onDismiss: () -> Unit, onStored: () -> Unit) {
    PrivateScreen() // my own modules and levels
    HoldQuestions(core)
    val saving = remember { KindsAskSaving() }
    val sheetState = rememberModalBottomSheetState(
        skipPartiallyExpanded = true,
        confirmValueChange = { it != SheetValue.Hidden || !saving.isSaving },
    )
    ModalBottomSheet(
        onDismissRequest = { if (!saving.isSaving) onDismiss() },
        sheetState = sheetState,
        containerColor = LoggoutTheme.colors.ground,
        contentColor = LoggoutTheme.colors.text,
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(start = Spacing.m, end = Spacing.m, bottom = Spacing.l),
            Arrangement.spacedBy(Spacing.m),
        ) {
            KindsAskContent(core, partner, onStored, withTitle = true, saving = saving)
        }
    }
}

/**
 * P10-Ask from T7's "Show module kinds to {partner}" switch (Gate 2): the same words and kind list as before an
 * invite, then [onShow] or [onDismiss]. Nothing is written here; the caller stores the answer.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun KindsShowSheet(core: AppCore, partner: String, onDismiss: () -> Unit, onShow: () -> Unit) {
    PrivateScreen() // my own modules and levels
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val modules = core.device.snapshot?.modules.orEmpty().map { it.id to it.level }
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = LoggoutTheme.colors.ground,
        contentColor = LoggoutTheme.colors.text,
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(start = Spacing.m, end = Spacing.m, bottom = Spacing.l),
            Arrangement.spacedBy(Spacing.m),
        ) {
            KindsAskWords(partner, modules, withTitle = true)
            // Both look the same on purpose: no nudge towards either answer.
            SecondaryButton(stringResource(R.string.partner_show_module_kinds), onShow)
            SecondaryButton(stringResource(R.string.partner_dont_show_kinds), onDismiss)
        }
    }
}

@Composable
private fun kindsAskTitle(partner: String?) = if (partner == null) {
    stringResource(R.string.partner_show_your_module_kinds_to_your_partner)
} else {
    stringResource(R.string.partner_show_your_module_kinds_to, partner)
}
