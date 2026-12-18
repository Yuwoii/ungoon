package ch.phish.ungoon.features.modules

import androidx.activity.compose.BackHandler
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import ch.phish.ungoon.R
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.FieldCounter
import ch.phish.ungoon.ui.components.GetHelpButton
import ch.phish.ungoon.ui.components.IconLine
import ch.phish.ungoon.ui.components.InlineError
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import java.text.BreakIterator
import kotlinx.coroutines.flow.StateFlow
import java.time.Duration
import java.time.Instant

/**
 * Get help from M7 (X1 with block 0 for the gate) and its answer: "Ask {partner}" there leaves the slot under
 * [GetHelp.GATE_ASK] in this screen's back-stack entry. Provided by the modules routes for every module screen; null
 * (a screen shown without navigation) = the plain Get help and no hand-over.
 */
internal class GateHelp(val open: () -> Unit, val asks: StateFlow<String?>, val take: () -> Unit)

internal val LocalGateHelp = staticCompositionLocalOf<GateHelp?> { null }

/**
 * M7, drawn over the screen that asked for the edit (its own pane, not a route: the proposed module never travels in a
 * route). [onClose] leaves without a change, [onDone] after it was applied. The 24 h path ends here too (M8-Waiting).
 * [model] comes from the screen's [EditHolder], so the reason and a running timer survive a turn of the phone.
 */
@Composable
internal fun GateScreen(
    core: AppCore,
    model: GateModel,
    onHelp: () -> Unit,
    onClose: () -> Unit,
    onDone: () -> Unit,
) {
    PrivateScreen() // the typed reason
    val request = model.request
    val scope = rememberCoroutineScope()
    val people by core.people.collectAsState()
    val now = rememberNow(core, Duration.ofSeconds(1))
    val dates = rememberDates(core)
    val name = moduleName(request.current, request.current.id)
    val partner = people.partnerName ?: stringResource(R.string.common_your_partner)
    val level = levelName(request.current.level)

    BackHandler(onBack = onClose)
    DisposableEffect(model) {
        // No question of the app may come over a gate.
        core.presenter.hold(model)
        onDispose {
            core.presenter.release(model)
            core.services.scope.launch { model.paused() }
        }
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { scope.launch { model.resumed() } }
    LifecycleEventEffect(Lifecycle.Event.ON_PAUSE) { scope.launch { model.paused() } }
    LaunchedEffect(model.phase) { if (model.phase == GatePhase.Done) onDone() }
    val gateHelp = LocalGateHelp.current
    val asked = gateHelp?.asks?.collectAsState()?.value
    LaunchedEffect(asked) {
        if (asked == null) return@LaunchedEffect
        gateHelp.take() // read once
        model.askFromHelp(asked)
    }

    val help = helpAction(gateHelp?.open ?: onHelp)
    LoggoutScreen(
        title = stringResource(R.string.modules_make_less_strict, name),
        help = help,
        leave = LeaveAction(stringResource(R.string.common_close), isClose = true, onClick = onClose),
    ) {
        if (model.phase !is GatePhase.Scheduled) {
            Text(gateSummary(request, name), style = LoggoutType.headline)
        }
        when (val phase = model.phase) {
            is GatePhase.Nudge -> {
                Text(stringResource(R.string.modules_take_a_breath_first))
                val left = model.secondsLeft(now)
                Text(
                    if (left == 0L) stringResource(R.string.modules_ready_now)
                    else stringResource(R.string.common_ready_at, dates.time(phase.readyAt)),
                    color = LoggoutTheme.colors.textSecondary,
                )
                ConfirmButtons(model, left, now, onClose, scope)
            }
            is GatePhase.Commit -> {
                val left = model.secondsLeft(now)
                Text(
                    when {
                        phase.readyAt == null -> ""
                        left == 0L -> stringResource(R.string.modules_ready_now)
                        else -> stringResource(R.string.modules_wait_ready_at, dates.time(phase.readyAt))
                    },
                    color = LoggoutTheme.colors.textSecondary,
                )
                ReasonField(model)
                ConfirmButtons(model, left, now, onClose, scope)
            }
            is GatePhase.LockdownChoice -> {
                val at = dates.dayTime(phase.delayUntil)
                if (phase.canAsk) {
                    PrimaryButton(stringResource(R.string.common_ask_x, partner), { scope.launch { model.ask() } },
                        loadingText = stringResource(R.string.modules_android_sending).takeIf { model.isWorking })
                    Quiet(stringResource(R.string.modules_approves_or_denies, partner))
                    SecondaryButton(stringResource(R.string.modules_wait_24_hours), { scope.launch { model.waitInstead() } })
                    Quiet(stringResource(R.string.modules_applies_at_you_can_cancel_is_told, at, partner))
                } else {
                    PrimaryButton(stringResource(R.string.modules_wait_24_hours), { scope.launch { model.waitInstead() } })
                    Quiet(stringResource(R.string.modules_applies_at_you_can_cancel, at))
                }
            }
            is GatePhase.LockActive -> {
                IconLine(R.drawable.ic_calendar, stringResource(R.string.common_locked_until, dates.dayYearTime(phase.until)))
                Text(stringResource(R.string.modules_nothing_can_be_made_less_strict_until))
                Text(stringResource(R.string.modules_struggling_right_now), style = LoggoutType.headline)
                GetHelpButton(help)
            }
            is GatePhase.Sent -> {
                Text(stringResource(R.string.modules_asked_at, partner, dates.time(phase.at)))
                Text(stringResource(R.string.modules_stays_at_until_they_answer, name, level))
                phase.checkedAt?.let { Quiet(stringResource(R.string.common_checked_x, dates.time(it))) }
                PrimaryButton(stringResource(R.string.modules_check_for_an_answer), { scope.launch { model.check() } },
                    loadingText = stringResource(R.string.modules_android_checking).takeIf { model.isWorking })
                SecondaryButton(stringResource(R.string.modules_withdraw_request), { scope.launch { model.withdraw() } })
                SecondaryButton(stringResource(R.string.modules_wait_24_hours_instead), { scope.launch { model.waitInstead() } })
            }
            GatePhase.Denied -> {
                Text(stringResource(R.string.modules_said_no_stays_at, partner, name, level))
                SecondaryButton(stringResource(R.string.modules_wait_24_hours_instead), { scope.launch { model.waitInstead() } })
                GetHelpButton(help)
            }
            GatePhase.Expired -> {
                Text(stringResource(R.string.modules_no_answer_from_within_24_h_nothing, partner))
                PrimaryButton(stringResource(R.string.common_ask_again), { scope.launch { model.ask() } })
                SecondaryButton(stringResource(R.string.modules_wait_24_hours), { scope.launch { model.waitInstead() } })
            }
            is GatePhase.Scheduled -> {
                if (phase.replaced) StatusBanner(BannerKind.Warning, stringResource(R.string.modules_a_new_change_replaced_the_old_one))
                // A cancel stays on this pane, so its "Change cancelled" line can show; "Done" closes.
                PendingContent(core, request.current.id, onCancelled = {})
                PrimaryButton(stringResource(R.string.common_done), onClose)
            }
            GatePhase.Done -> Unit
            is GatePhase.Refused -> {
                Text(ruleErrorText(phase.error, dates))
                SecondaryButton(stringResource(R.string.modules_keep_it_as_it_is), onClose)
            }
        }
        model.problem?.let { InlineError(problemText(it, dates)) }
    }
}

@Composable
private fun ConfirmButtons(
    model: GateModel,
    left: Long,
    now: Instant,
    onClose: () -> Unit,
    scope: CoroutineScope,
) {
    val label = if (left in 1 until Long.MAX_VALUE) {
        stringResource(R.string.modules_confirm_in_s, left.coerceAtMost(Int.MAX_VALUE.toLong()).toInt())
    } else {
        stringResource(R.string.modules_confirm)
    }
    PrimaryButton(label, { scope.launch { model.confirm() } }, enabled = model.canConfirm(now) && !model.isWorking)
    SecondaryButton(stringResource(R.string.modules_keep_it_as_it_is), onClose)
}

@Composable
private fun ReasonField(model: GateModel) {
    val minimum = RuleConstants.COMMIT_REASON_MINIMUM_CHARACTERS
    val count = characters(model.reason.trim())
    val shown = if (count >= minimum) {
        stringResource(R.string.common_x_x_plus, "$count", "$minimum")
    } else {
        stringResource(R.string.common_x_x_3, "$count", "$minimum")
    }
    LoggoutTextField(
        value = model.reason,
        onValueChange = { model.reason = it },
        label = stringResource(R.string.modules_why_at_least_characters, "$minimum"),
        counter = FieldCounter(shown, stringResource(R.string.common_of_characters, count, minimum)),
        minLines = 3,
        isPrivate = true,
    )
    Quiet(stringResource(R.string.common_never_sent_to, stringResource(R.string.app_name)))
}

/** Characters as a person counts them (one emoji is one), for the counter only; the rule itself is in `:core`. */
private fun characters(text: String): Int {
    val breaks = BreakIterator.getCharacterInstance()
    breaks.setText(text)
    var count = 0
    while (breaks.next() != BreakIterator.DONE) count++
    return count
}

@Composable
private fun Quiet(text: String) = Text(text, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.subhead)

/** "Gaming: Commit → Pause first", "Delete Porn", "Turn off Social". */
@Composable
internal fun gateSummary(request: GateRequest, name: String): String {
    val from: Module = request.current
    val to: Module = request.proposed
    return when {
        request.isDelete -> stringResource(R.string.modules_delete_x, name)
        to.level != from.level -> stringResource(R.string.modules_x_x_to_x, name, levelName(from.level), levelName(to.level))
        from.isEnabled && !to.isEnabled -> stringResource(R.string.modules_turn_off, name)
        to.targets.removedSince(from.targets) > 0 -> stringResource(R.string.modules_fewer_apps, name)
        else -> stringResource(R.string.modules_less_strict_settings, name)
    }
}

@Composable
internal fun ruleErrorText(error: RuleError, dates: Dates): String = when (error) {
    is RuleError.LockPeriodActive ->
        stringResource(R.string.modules_locked_until_making_it_stricter_still_works, dates.dayTime(error.until))
    RuleError.LockPeriodCannotBeShortened -> stringResource(R.string.modules_a_lock_period_cant_be_shortened_or)
    RuleError.LockdownWithoutPartnerNeedsLockPeriod ->
        stringResource(R.string.modules_you_have_no_partner_so_lockdown_needs)
    else -> stringResource(R.string.modules_that_change_isnt_possible_right_now)
}

@Composable
private fun problemText(problem: GateProblem, dates: Dates): String = when (problem) {
    GateProblem.NotSaved -> stringResource(R.string.common_couldnt_save_it_try_again)
    GateProblem.Moved -> stringResource(R.string.modules_that_change_isnt_possible_right_now)
    GateProblem.WaitNotOver -> stringResource(R.string.modules_the_cooldown_isnt_finished_yet)
    is GateProblem.Partner -> partnerErrorText(problem.error, dates)
}

@Composable
internal fun partnerErrorText(error: PartnerError, dates: Dates): String = when (error) {
    is PartnerError.RateLimited -> stringResource(
        R.string.common_thats_in_24_hours_you_can_ask, RuleConstants.UNLOCK_REQUESTS_PER_DAY, dates.time(error.retryAt),
    )
    PartnerError.Offline -> stringResource(R.string.common_youre_offline_partner_features_need_a_connection)
    PartnerError.NotSignedIn -> stringResource(R.string.common_sign_in_to_pair_first)
    PartnerError.RequestClosed -> stringResource(R.string.common_this_was_already_answered_withdrawn_or_expired)
    else -> stringResource(R.string.common_that_didnt_work_try_again_in_a)
}
