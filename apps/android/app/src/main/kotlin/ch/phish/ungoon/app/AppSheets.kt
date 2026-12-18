package ch.phish.ungoon.app

import android.icu.text.ListFormatter
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ModalBottomSheetProperties
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.AppSheet
import ch.phish.ungoon.state.PrePromptTrigger
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import kotlinx.coroutines.launch

/** The questions of the app itself. Which one, and when, is decided in the state layer (`Presenter`). */
@Composable
internal fun AppSheets(core: AppCore, askForNotifications: () -> Unit) {
    val sheet = core.presenter.state.collectAsStateWithLifecycle().value.sheet ?: return
    val people by core.people.collectAsStateWithLifecycle()
    val name = people.partnerName ?: stringResource(R.string.common_your_partner)
    val scope = rememberCoroutineScope()
    LaunchedEffect(sheet) { core.consent.shown(sheet) }
    when (sheet) {
        is AppSheet.PrePrompt -> QuestionSheet({ core.consent.dismiss(sheet) }) {
            val friend = people.friends.lastOrNull()?.displayName ?: name
            PrePromptContent(sheet.trigger, name, friend) {
                core.consent.dismiss(sheet)
                askForNotifications()
            }
        }
        AppSheet.ConsentExistingPair -> QuestionSheet({ core.consent.dismiss(sheet) }) {
            val modules = core.device.snapshot?.modules.orEmpty().map { it.id to it.level }
            val earlier = core.consent.earlierKinds
            ExistingPairContent(
                name, modules, earlier,
                onShow = { scope.launch { core.consent.show(modules.map { it.first.kind }.toSet() + earlier) } },
                onHide = { scope.launch { core.consent.hide() } },
            )
        }
        // No way round it: without an answer the question would come back at every start.
        is AppSheet.ConsentNewKinds -> QuestionSheet(onDismiss = null) {
            NewKindsContent(
                name, sheet.kinds, isOnlyEarlier = core.consent.deviceKinds.none { it in sheet.kinds },
                onShow = { scope.launch { core.consent.showAlso(sheet.kinds.toSet()) } },
                onStop = { scope.launch { core.consent.hide() } },
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun QuestionSheet(onDismiss: (() -> Unit)?, content: @Composable ColumnScope.() -> Unit) {
    val mayClose = onDismiss != null
    ModalBottomSheet(
        onDismissRequest = { onDismiss?.invoke() },
        sheetState = rememberModalBottomSheetState(
            skipPartiallyExpanded = true, confirmValueChange = { mayClose || it != SheetValue.Hidden },
        ),
        sheetGesturesEnabled = mayClose,
        properties = ModalBottomSheetProperties(shouldDismissOnBackPress = mayClose),
        containerColor = LoggoutTheme.colors.ground,
        contentColor = LoggoutTheme.colors.text,
    ) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState())
                .padding(start = Spacing.m, end = Spacing.m, bottom = Spacing.l),
            Arrangement.spacedBy(Spacing.m),
            content = content,
        )
    }
}

@Composable
private fun Title(text: String) = Text(text, Modifier.semantics { heading() }, style = LoggoutType.title)

/** O7: one reason and one button. Android's own question comes next and has the "no". */
@Composable
internal fun ColumnScope.PrePromptContent(
    trigger: PrePromptTrigger,
    partner: String,
    friend: String,
    onContinue: () -> Unit,
) {
    Title(
        when (trigger) {
            PrePromptTrigger.PAIRING -> stringResource(R.string.onboarding_know_when_answers, partner)
            PrePromptTrigger.PARTNER, PrePromptTrigger.SUPPORTER ->
                stringResource(R.string.onboarding_counts_on_you, friend)
            PrePromptTrigger.SQUAD -> stringResource(R.string.onboarding_stay_in_touch_with_your_squad)
        },
    )
    Text(
        stringResource(
            when (trigger) {
                PrePromptTrigger.PAIRING -> R.string.onboarding_turn_on_notifications_to_hear_back_on
                PrePromptTrigger.PARTNER, PrePromptTrigger.SUPPORTER ->
                    R.string.onboarding_unlock_requests_and_alerts_only_reach_you
                PrePromptTrigger.SQUAD -> R.string.onboarding_turn_on_notifications_to_hear_when_someone
            },
        ),
    )
    PrimaryButton(stringResource(R.string.common_continue), onContinue)
}

/** P10 for a pair from before the question. Both buttons look the same on purpose: no nudge towards "show". */
@Composable
internal fun ColumnScope.ExistingPairContent(
    partner: String,
    modules: List<Pair<ModuleSlot, Level>>,
    earlier: Set<ModuleKind>,
    onShow: () -> Unit,
    onHide: () -> Unit,
) {
    Title(stringResource(R.string.partner_show_your_module_kinds_to, partner))
    Text(stringResource(R.string.partner_new_sees_your_module_kinds_only_if, partner, partner))
    if (modules.isEmpty() && earlier.isEmpty()) {
        Text(stringResource(R.string.partner_no_modules_yet_well_ask_again_before), color = LoggoutTheme.colors.textSecondary)
    } else {
        Column(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(Spacing.xs)) {
            Text(stringResource(R.string.partner_would_see, partner), style = LoggoutType.headline)
            modules.forEach { (slot, level) ->
                Text(stringResource(slot.title) + " · " + stringResource(level.title))
            }
            ModuleKind.entries.filter { it in earlier }.forEach {
                Text(stringResource(R.string.partner_earlier_requests_and_alerts, stringResource(it.title)))
            }
        }
    }
    Text(stringResource(R.string.partner_a_modules_kind_can_show_what_youre))
    Text(stringResource(R.string.partner_without_it_sees_only_an_overall_state, partner))
    Text(stringResource(R.string.partner_this_also_covers_requests_and_alerts_since))
    SecondaryButton(stringResource(R.string.partner_show_module_kinds), onShow)
    SecondaryButton(stringResource(R.string.partner_dont_show_kinds), onHide)
}

/** P10-NewKind. */
@Composable
internal fun ColumnScope.NewKindsContent(
    partner: String,
    kinds: List<ModuleKind>,
    isOnlyEarlier: Boolean,
    onShow: () -> Unit,
    onStop: () -> Unit,
) {
    val names = kinds.map { stringResource(R.string.android_quoted, stringResource(it.title)) }
    val list = ListFormatter.getInstance(LocalConfiguration.current.locales[0]).format(names)
    Title(stringResource(R.string.partner_show_to_too, list, partner))
    Text(
        stringResource(
            if (isOnlyEarlier) {
                R.string.partner_earlier_requests_and_alerts_name_this_kind
            } else {
                R.string.partner_you_added_a_new_kind_of_module
            },
            partner,
        ),
    )
    Text(stringResource(R.string.partner_stop_showing_kinds_hides_the_kinds_of))
    SecondaryButton(stringResource(R.string.partner_show), onShow)
    SecondaryButton(stringResource(R.string.partner_stop_showing_kinds), onStop)
}
