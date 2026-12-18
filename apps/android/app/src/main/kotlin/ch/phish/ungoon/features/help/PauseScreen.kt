package ch.phish.ungoon.features.help

import android.os.SystemClock
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.ShieldTopCard
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.state.OpenResult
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
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import java.time.Instant

/**
 * S10 · Nudge pause (LV-2, LV-3), the second button of the block screen. On Android our own screen starts the app
 * afterwards, so the done state needs no "open it from your home screen". Leaving the screen restarts the pause.
 */
@Composable
internal fun PauseScreen(context: FeatureContext, slot: ModuleSlot) {
    val core = context.core
    val nav = context.nav
    val android = context()
    val scope = rememberCoroutineScope()
    val now = rememberTick(core, everyMillis = 250)
    var startedAt by remember { mutableLongStateOf(SystemClock.elapsedRealtime()) }
    var opened by remember { mutableStateOf<Instant?>(null) }
    var problem by remember { mutableStateOf<OpenResult?>(null) }
    var isOpening by remember { mutableStateOf(false) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { startedAt = SystemClock.elapsedRealtime() }

    val name = moduleName(core.module(slot))
    val pkg = core.presenter.blockedApp?.takeIf { it.slot == slot }?.pkg
    val card = remember(now) { core.opens.topCard(slot) }
    val leave = LeaveAction(stringResource(R.string.common_back)) { nav.leave() }
    LoggoutScreen(stringResource(R.string.common_open_x, name), help = helpAction(nav, slot), leave = leave) {
        val until = opened
        if (until != null) {
            StatusBanner(BannerKind.Success, stringResource(R.string.common_is_open_until, name, android.clock(until)))
            PrimaryButton(stringResource(R.string.common_close), { nav.leave() })
            return@LoggoutScreen
        }
        if (pkg == null || card !is ShieldTopCard.Nudge) {
            // The process ended since the block screen, or the module changed: only the block screen knows the app.
            NotAvailable(card, name) { android.goToPhoneHome(); nav.leave() }
            return@LoggoutScreen
        }
        val elapsed = remember(now, startedAt) { SystemClock.elapsedRealtime() - startedAt }
        val left = ((card.pauseSeconds * 1_000L - elapsed + 999) / 1_000).coerceAtLeast(0)
        if (left > 0) {
            val cue = stringResource(if (BreathingCycle.isBreathingIn(elapsed)) R.string.help_in else R.string.help_out)
            BreathingRing(BreathingCycle.isBreathingIn(elapsed), cue)
            Text(stringResource(R.string.help_breathe_in_breathe_out), style = LoggoutType.headline)
            Text(stringResource(R.string.help_android_seconds, left.toInt()), style = LoggoutType.title)
        } else {
            Text(stringResource(R.string.help_still_want_it_thats_fine_its_your), style = LoggoutType.title)
        }
        problem?.let { ProblemBanner(it, name) }
        PrimaryButton(
            stringResource(R.string.help_open_for_min, RuleConstants.NUDGE_SESSION_MINUTES),
            onClick = {
                isOpening = true
                val work = core.services.scope.async { core.opens.openAfterPause(slot, pkg) }
                scope.launch {
                    val result = work.await()
                    isOpening = false
                    if (result is OpenResult.Opened) {
                        opened = result.until
                        android.launch(core.opens.launch(pkg))
                    } else {
                        problem = result
                    }
                }
            },
            enabled = left == 0L && !isOpening,
        )
        Text(
            pluralStringResource(R.plurals.help_opens_left_today, card.opensRemaining, card.opensRemaining),
            color = LoggoutTheme.colors.textSecondary,
        )
        QuietButton(
            stringResource(R.string.common_not_now),
            {
                core.services.scope.launch { core.opens.closedInstead(slot) }
                android.goToPhoneHome()
                nav.leave()
            },
        )
    }
}

/** Nothing can be opened from here: say why, and offer the safe way out. */
@Composable
internal fun NotAvailable(card: ShieldTopCard, name: String, onClose: () -> Unit) {
    val text = when (card) {
        is ShieldTopCard.Open -> card.until?.let { stringResource(R.string.common_is_open_until, name, context().clock(it)) }
            ?: stringResource(R.string.help_isnt_blocked_right_now, name)
        ShieldTopCard.CapReached -> stringResource(R.string.help_no_opens_left_today)
        else -> stringResource(R.string.help_open_it_again)
    }
    StatusBanner(BannerKind.Info, text, message = stringResource(R.string.help_android_open_from_block_screen))
    PrimaryButton(stringResource(R.string.common_close), onClose)
}

@Composable
internal fun ProblemBanner(problem: OpenResult, name: String) {
    val text = when (problem) {
        OpenResult.CapReached -> stringResource(R.string.help_no_opens_left_today)
        OpenResult.ReasonTooShort, is OpenResult.WaitNotOver, OpenResult.NotAvailable ->
            stringResource(R.string.help_android_changed_meanwhile)
        else -> stringResource(R.string.common_couldnt_open_try_again, name)
    }
    StatusBanner(BannerKind.Error, text)
}
