package ch.phish.ungoon.features.unlock

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.features.help.closeHelp
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.FieldCounter
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.launch
import java.time.Instant

/** S6 from the navigation (`ReasonToOpen`). */
@Composable
fun ReasonToOpenScreen(context: FeatureContext, slot: ModuleSlot?) {
    if (slot == null) return LeaveAtOnce(context)
    val nav = context.nav
    val model = rememberScreenModel(slot.code) { CommitReasonModel(context.core, slot) }
    CommitReasonScreen(
        context.core, model,
        // Back goes one step (to X1 when it came from there); Close after Done closes Get help too, as on iOS.
        onLeave = { if (model.phase is CommitReasonModel.Phase.Done) nav.closeHelp() else nav.popBackStack() },
        onHelp = { nav.toHelp(slot) },
    )
}

@Composable
fun CommitReasonScreen(core: AppCore, model: CommitReasonModel, onLeave: () -> Unit, onHelp: () -> Unit) {
    PrivateScreen() // the reason and a Custom label
    core.stored.collectAsState().value
    val scope = rememberCoroutineScope()
    val now = rememberNow(core)
    val words = LocalContext.current
    val module = words.moduleName(core.device.snapshot?.module(model.slot), model.slot)
    // LV-4: the wait counts only while this screen has the focus (split screen: only the focused side).
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { scope.launch { model.resumed() } }
    // Undispatched: the model marks "away" at once, so a quick return can never overtake it.
    LifecycleEventEffect(Lifecycle.Event.ON_PAUSE) {
        core.services.scope.launch(start = CoroutineStart.UNDISPATCHED) { model.paused() }
    }
    val phase = model.phase
    val isDone = phase is CommitReasonModel.Phase.Done
    val leave = LeaveAction(stringResource(if (isDone) R.string.common_close else R.string.common_back), isDone, onLeave)
    LoggoutScreen(stringResource(R.string.common_open_x, module), getHelp(onHelp), leave = leave) {
        when (phase) {
            CommitReasonModel.Phase.Waiting, CommitReasonModel.Phase.Opening -> {
                if (!model.isWaitOver(now)) CoolingPart(model, now)
                EntryPart(model, now, module)
            }
            is CommitReasonModel.Phase.Done -> OpenedPart(
                core, model.pkg,
                if (phase.isExtension) {
                    stringResource(R.string.help_more_minutes_until, RuleConstants.COMMIT_EXTENSION_MINUTES, words.time(phase.until))
                } else {
                    stringResource(R.string.common_is_open_until, module, words.time(phase.until))
                },
                note = if (phase.isExtension) stringResource(R.string.help_todays_minutes_were_used_so_today_is) else null,
                onDone = onLeave,
            )
            CommitReasonModel.Phase.AppUnknown -> AppUnknownPart(onLeave)
            CommitReasonModel.Phase.NotAvailable -> NotAvailablePart(module, onLeave)
        }
    }
}

/**
 * What TalkBack hears by itself (S6, wireframes): the whole minutes left while waiting, so at most once a minute, then
 * once that the wait is over. Its words are fixed when the wait ends: "You can open it now" when the reason was already
 * long enough, else "Write your reason". One hidden node, so the change from waiting to over is a change it hears.
 */
@Composable
private fun WaitAnnouncement(model: CommitReasonModel, now: Instant) {
    val isOver = model.isWaitOver(now)
    val wasLongEnough = remember(isOver) { model.isLongEnough }
    val minutes = (model.remainingSeconds(now) + 59) / 60
    val spoken = when {
        !isOver -> pluralStringResource(R.plurals.help_minutes_left, minutes, minutes)
        wasLongEnough -> stringResource(R.string.help_the_wait_is_over_you_can_open)
        else -> stringResource(R.string.help_the_wait_is_over_write_your_reason)
    }
    Box(Modifier.size(1.dp).semantics { liveRegion = LiveRegionMode.Polite; contentDescription = spoken })
}

@Composable
private fun CoolingPart(model: CommitReasonModel, now: Instant) {
    val words = LocalContext.current
    val left = model.remainingSeconds(now)
    Text(
        stringResource(R.string.help_write_your_reason_while_you_wait),
        Modifier.semantics { heading() },
        style = LoggoutType.title,
    )
    val spoken = words.spokenTimeLeft(left)
    Text(
        clock(left),
        Modifier.fillMaxWidth().semantics { contentDescription = spoken },
        style = LoggoutType.timer,
        textAlign = TextAlign.Center,
        maxLines = 1,
    )
    Text(stringResource(R.string.common_ready_at, words.time(model.readyAt(now))))
    Text(
        stringResource(R.string.help_the_wait_only_counts_while_is_open, stringResource(R.string.app_name)),
        color = LoggoutTheme.colors.textSecondary,
    )
}

@Composable
private fun EntryPart(model: CommitReasonModel, now: Instant, module: String) {
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    val isOver = model.isWaitOver(now)
    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(Spacing.s)) {
        // A Box, not another row of the column: the hidden announcement takes no room.
        Box {
            // The end of the wait is announced by WaitAnnouncement.
            Column(Modifier.semantics(mergeDescendants = true) {}) {
                Text(
                    stringResource(R.string.help_why_open_it_now),
                    Modifier.semantics { heading() },
                    style = if (isOver) LoggoutType.title else LoggoutType.headline,
                )
                if (isOver && !model.isLongEnough) {
                    Text(stringResource(R.string.help_the_wait_is_over_write_your_reason), color = LoggoutTheme.colors.textSecondary)
                }
            }
            WaitAnnouncement(model, now)
        }
        val count = model.characterCount
        val least = RuleConstants.COMMIT_REASON_MINIMUM_CHARACTERS
        LoggoutTextField(
            model.reason,
            model::type,
            stringResource(R.string.help_your_reason),
            Modifier.onFocusChanged { if (!it.isFocused) model.fieldLeft() },
            placeholder = stringResource(R.string.help_one_sentence_for_you),
            counter = FieldCounter(
                // Never colour alone: the counter says "+" until it is long enough, then nothing is missing.
                stringResource(R.string.common_x_x_plus, "$count", "$least"),
                stringResource(R.string.common_of_characters, count, least),
            ),
            error = if (model.isTooShort) stringResource(R.string.help_a_few_more_words_at_least_characters, least, count) else null,
            minLines = 3,
            keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { focus.clearFocus() }),
            isPrivate = true,
        )
        Text(
            stringResource(R.string.help_only_you_see_this) + " " +
                stringResource(R.string.common_never_sent_to, stringResource(R.string.app_name)),
            color = LoggoutTheme.colors.textSecondary,
            style = LoggoutType.footnote,
        )
    }
    if (model.hasFailed) StatusBanner(BannerKind.Error, stringResource(R.string.common_couldnt_open_try_again, module))
    val minutes = model.openMinutes(now)
    val spokenOpen = pluralStringResource(R.plurals.help_open_for_minutes, minutes, minutes)
    PrimaryButton(
        stringResource(R.string.help_open_for_min, minutes),
        { scope.launch { model.submit() } },
        Modifier.semantics { contentDescription = spokenOpen },
        enabled = model.canSubmit(now),
        loadingText = if (model.phase == CommitReasonModel.Phase.Opening) spokenOpen else null,
    )
    if (!isOver && model.isLongEnough) {
        Text(
            stringResource(R.string.help_the_button_works_when_the_wait_is),
            color = LoggoutTheme.colors.textSecondary,
            style = LoggoutType.footnote,
        )
    }
    if (model.isAllowanceUsed(now)) {
        Text(
            stringResource(R.string.help_todays_minutes_are_used_this_is_a),
            color = LoggoutTheme.colors.textSecondary,
            style = LoggoutType.footnote,
        )
    }
}
