package ch.phish.ungoon.features.unlock

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.help.closeHelp
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.BreathingCycle
import ch.phish.ungoon.ui.components.BreathingRing
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import kotlinx.coroutines.launch
import java.time.Duration
import java.time.Instant

/** S10 from the navigation (`PauseToOpen`). Back always leads to Home, never into another app's gate. */
@Composable
fun PauseToOpenScreen(context: FeatureContext, slot: ModuleSlot?) {
    if (slot == null) return LeaveAtOnce(context)
    val nav = context.nav
    val model = rememberScreenModel(slot.code) { NudgePauseModel(context.core, slot) }
    // "Not now" and "Close" close Get help too when S10 was opened from there (iOS `closeHelp()`).
    NudgePauseScreen(context.core, model, onLeave = { nav.closeHelp() }, onHelp = { nav.toHelp(slot) })
}

@Composable
fun NudgePauseScreen(core: AppCore, model: NudgePauseModel, onLeave: () -> Unit, onHelp: () -> Unit) {
    PrivateScreen() // a Custom label may be in the title
    core.stored.collectAsState().value // drawn again when the counts change
    val now = rememberNow(core)
    val words = LocalContext.current
    val module = words.moduleName(core.device.snapshot?.module(model.slot), model.slot)
    val activity = LocalContext.current.findActivity()
    // A rotation stops the activity too; that is no leaving, so the pause must not start again.
    LifecycleEventEffect(Lifecycle.Event.ON_STOP) {
        if (activity?.isChangingConfigurations != true) model.wentAway(core.device.now())
    }
    LifecycleEventEffect(Lifecycle.Event.ON_START) { model.cameBack(core.device.now()) }
    val phase = model.phase
    val isDone = phase is NudgePauseModel.Phase.Done
    val leave = LeaveAction(stringResource(if (isDone) R.string.common_close else R.string.common_back), isDone) {
        if (!isDone) core.services.scope.launch { model.notNow() }
        onLeave()
    }
    // System back is the same as Back: counted as a close (LV-2).
    BackHandler(!isDone) { leave.onClick() }
    LoggoutScreen(stringResource(R.string.common_open_x, module), getHelp(onHelp), leave = leave) {
        when (phase) {
            NudgePauseModel.Phase.Pausing, NudgePauseModel.Phase.Opening -> PausePart(model, now, module, leave.onClick)
            is NudgePauseModel.Phase.Done -> OpenedPart(
                core, model.pkg, stringResource(R.string.common_is_open_until, module, words.time(phase.until)),
                note = null, onDone = onLeave,
            )
            NudgePauseModel.Phase.CapReached -> {
                StatusBanner(
                    BannerKind.Info, stringResource(R.string.help_no_opens_left_today),
                    message = stringResource(R.string.help_it_resets_at_midnight),
                )
                QuietButton(stringResource(R.string.common_back), onLeave)
            }
            NudgePauseModel.Phase.AppUnknown -> AppUnknownPart(onLeave)
            NudgePauseModel.Phase.NotAvailable -> NotAvailablePart(module, onLeave)
        }
    }
}

@Composable
private fun PausePart(model: NudgePauseModel, now: Instant, module: String, onNotNow: () -> Unit) {
    val scope = rememberCoroutineScope()
    val isOver = model.isPauseOver(now)
    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(Spacing.m), Alignment.CenterHorizontally) {
        if (isOver) {
            // Said once when the pause ends, so nobody has to keep checking the dimmed button.
            Column(
                Modifier.semantics(mergeDescendants = true) {
                    heading()
                    liveRegion = LiveRegionMode.Polite
                },
                Arrangement.spacedBy(Spacing.xs),
                Alignment.CenterHorizontally,
            ) {
                Text(stringResource(R.string.help_still_want_it), style = LoggoutType.title, textAlign = TextAlign.Center)
                Text(
                    stringResource(R.string.help_thats_fine_its_your_call),
                    color = LoggoutTheme.colors.textSecondary,
                    textAlign = TextAlign.Center,
                )
            }
        } else {
            val elapsed = Duration.between(model.pauseEndsAt.minusSeconds(model.pauseSeconds.toLong()), now).toMillis()
            val breathingIn = BreathingCycle.isBreathingIn(elapsed)
            BreathingRing(
                breathingIn,
                stringResource(if (breathingIn) R.string.help_breathe_in else R.string.help_breathe_out),
            )
            val spoken = stringResource(R.string.help_breathe_in_breathe_out)
            Text(
                stringResource(R.string.unlock_seconds_short, model.secondsLeft(now)),
                Modifier.semantics { contentDescription = spoken },
                style = LoggoutType.title,
            )
        }
        if (model.hasFailed) {
            StatusBanner(BannerKind.Error, stringResource(R.string.common_couldnt_open_try_again, module))
        }
        val minutes = model.sessionMinutes
        val spokenOpen = pluralStringResource(R.plurals.help_open_for_minutes, minutes, minutes)
        PrimaryButton(
            stringResource(R.string.help_open_for_min, minutes),
            { scope.launch { model.open() } },
            Modifier.semantics { contentDescription = spokenOpen },
            enabled = model.canOpen(now),
            loadingText = if (model.phase == NudgePauseModel.Phase.Opening) spokenOpen else null,
        )
        val left = model.opensRemaining
        Text(
            pluralStringResource(R.plurals.help_opens_left_today, left, left),
            color = LoggoutTheme.colors.textSecondary,
            style = LoggoutType.footnote,
        )
        QuietButton(stringResource(R.string.common_not_now), onNotNow)
    }
}
