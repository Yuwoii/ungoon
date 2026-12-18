package ch.phish.ungoon.features.help

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.ShieldTopCard
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.state.OpenResult
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CountdownRing
import ch.phish.ungoon.ui.components.FieldCounter
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.Instant

/** The S6 result: until when, and whether it was the 5 minutes after the day's allowance (LV-6). */
private data class Opened(val until: Instant, val isExtension: Boolean)

/** Whether S6 may open now: the wait is over and the reason has its 15 characters (LV-4, LV-5). */
internal fun canOpenWithReason(waitSeconds: Int, reason: String) =
    waitSeconds <= 0 && reason.trim().length >= RuleConstants.COMMIT_REASON_MINIMUM_CHARACTERS

/**
 * S6 · Commit wait and reason. The wait counts only while this screen is in front (started on resume, left on pause);
 * the reason is typed during the wait and kept on this phone only, never sent (PR-2).
 */
@Composable
internal fun ReasonScreen(context: FeatureContext, slot: ModuleSlot) {
    PrivateScreen()
    val core = context.core
    val nav = context.nav
    val android = context()
    val scope = rememberCoroutineScope()
    val now = rememberTick(core)
    var reason by rememberSaveable { mutableStateOf(core.opens.reasonDraft(slot).orEmpty()) }
    var showsTooShort by remember { mutableStateOf(false) }
    var opened by remember { mutableStateOf<Opened?>(null) }
    var problem by remember { mutableStateOf<OpenResult?>(null) }
    var isOpening by remember { mutableStateOf(false) }

    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { core.services.scope.launch { core.opens.startWait(slot) } }
    LifecycleEventEffect(Lifecycle.Event.ON_PAUSE) { core.services.scope.launch { core.opens.leaveWait(slot) } }
    // Kept while typing, so a call in between loses nothing; saved a moment after the last key.
    LaunchedEffect(reason) {
        delay(500)
        core.opens.saveReasonDraft(slot, reason)
    }

    val name = moduleName(core.module(slot))
    val pkg = core.presenter.blockedApp?.takeIf { it.slot == slot }?.pkg
    val card = remember(now) { core.opens.topCard(slot) }
    val leave = LeaveAction(stringResource(R.string.common_back)) { nav.leave() }
    LoggoutScreen(stringResource(R.string.common_open_x, name), help = helpAction(nav, slot), leave = leave) {
        opened?.let { done ->
            val until = android.clock(done.until)
            if (done.isExtension) {
                StatusBanner(
                    BannerKind.Success, stringResource(R.string.help_more_minutes_until, RuleConstants.COMMIT_EXTENSION_MINUTES, until),
                    message = stringResource(R.string.help_todays_minutes_were_used_so_today_is),
                )
            } else {
                StatusBanner(BannerKind.Success, stringResource(R.string.common_is_open_until, name, until))
            }
            PrimaryButton(stringResource(R.string.common_close), { nav.leave() })
            return@LoggoutScreen
        }
        if (pkg == null || card !is ShieldTopCard.Commit) {
            NotAvailable(card, name) { android.goToPhoneHome(); nav.leave() }
            return@LoggoutScreen
        }
        val wait = card.waitSeconds
        if (wait > 0) {
            val readyAt = android.clock(now.plusSeconds(wait.toLong()))
            CountdownRing(
                minutesAndSeconds(wait.toLong()), 1f, stringResource(R.string.common_ready_at, readyAt),
                caption = stringResource(R.string.common_ready_at, readyAt),
            )
            Text(stringResource(R.string.help_the_wait_only_counts_while_is_open, appName()), color = LoggoutTheme.colors.textSecondary)
            Text(stringResource(R.string.help_write_your_reason_while_you_wait), style = LoggoutType.headline)
        } else {
            Text(stringResource(R.string.help_why_open_it_now), style = LoggoutType.title)
        }
        if (card.allowanceRemainingMinutes <= 0) {
            StatusBanner(BannerKind.Info, stringResource(R.string.help_todays_minutes_are_used_this_is_a))
        }
        val length = reason.trim().length
        val minimum = RuleConstants.COMMIT_REASON_MINIMUM_CHARACTERS
        val tooShort = stringResource(R.string.help_a_few_more_words_at_least_characters, minimum, length)
        LoggoutTextField(
            reason,
            { reason = it; showsTooShort = false },
            stringResource(R.string.help_your_reason),
            Modifier.onFocusChanged { if (!it.isFocused && length in 1 until minimum) showsTooShort = true },
            counter = FieldCounter(
                stringResource(R.string.common_x_x_plus, length.toString(), minimum.toString()),
                stringResource(R.string.common_of_characters, length, minimum),
            ),
            error = tooShort.takeIf { showsTooShort },
            minLines = 3,
        )
        Text(stringResource(R.string.help_only_you_see_this), color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
        problem?.let { ProblemBanner(it, name) }
        val minutes = if (card.allowanceRemainingMinutes > 0) {
            minOf(card.allowanceRemainingMinutes, RuleConstants.COMMIT_SESSION_MAX_MINUTES)
        } else {
            RuleConstants.COMMIT_EXTENSION_MINUTES
        }
        PrimaryButton(
            stringResource(R.string.help_open_for_min, minutes),
            onClick = {
                if (!canOpenWithReason(wait, reason)) {
                    showsTooShort = wait <= 0
                    return@PrimaryButton
                }
                isOpening = true
                val typed = reason
                val work = core.services.scope.async { core.opens.openWithReason(slot, pkg, typed) }
                scope.launch {
                    val result = work.await()
                    isOpening = false
                    if (result is OpenResult.Opened) {
                        opened = Opened(result.until, result.isExtension)
                        android.launch(core.opens.launch(pkg))
                    } else {
                        if (result == OpenResult.ReasonTooShort) showsTooShort = true else problem = result
                    }
                }
            },
            enabled = wait <= 0 && !isOpening,
        )
        if (wait > 0) {
            Text(stringResource(R.string.help_the_button_works_when_the_wait_is), color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
        }
    }
}
