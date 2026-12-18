package ch.phish.ungoon.features.unlock

import android.content.Context
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.help.MyWhy
import ch.phish.ungoon.features.modules.ModuleDetail
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardTone
import ch.phish.ungoon.ui.components.GetHelpButton
import ch.phish.ungoon.ui.components.GetHelpLink
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import kotlinx.coroutines.launch
import java.time.Instant

/** Where S9's buttons lead. */
class UnlockStatusExits(
    val leave: () -> Unit,
    val help: () -> Unit,
    val askAgain: () -> Unit,
    val why: () -> Unit,
    val lowerLevel: () -> Unit,
)

@Composable
fun UnlockStatusScreen(context: FeatureContext, slot: ModuleSlot?) {
    if (slot == null) return LeaveAtOnce(context)
    val model = rememberScreenModel(slot.code) { UnlockStatusModel(context.core, slot) }
    val nav = context.nav
    UnlockStatusScreen(
        context.core, model,
        UnlockStatusExits(
            leave = { nav.popBackStack() },
            help = { nav.toHelp(slot) },
            askAgain = { nav.navigate(AskPartner(slot)) { popUpTo<UnlockStatus> { inclusive = true } } },
            why = { nav.navigate(MyWhy) },
            lowerLevel = { nav.navigate(ModuleDetail(slot)) },
        ),
    )
}

@Composable
fun UnlockStatusScreen(core: AppCore, model: UnlockStatusModel, exits: UnlockStatusExits) {
    PrivateScreen() // a Custom label may be in the lines
    core.stored.collectAsState().value
    val people by core.people.collectAsState()
    val scope = rememberCoroutineScope()
    val now = rememberNow(core)
    val phase = model.phase(now)
    // Each look reads the server (UR-3); while waiting it asks again every 5 s, only while S9 is in front (map-ios 3.4).
    OnEachResume { model.refresh() }
    PollWhileResumed(LocalClockRuns.current && phase is UnlockRequestPhase.Waiting, UnlockStatusModel.POLL_MILLIS) {
        model.refresh()
    }
    val partner = people.partnerName ?: stringResource(R.string.common_your_partner)
    val leave = LeaveAction(stringResource(R.string.common_home), onClick = exits.leave)
    // One Get help, as on the iPhone (S9-Waiting): when the body offers it, the header pill stays away.
    val headerHelp = if (model.offersGetHelp(now)) null else getHelp(exits.help)
    LoggoutScreen(stringResource(R.string.common_unlock_request), headerHelp, leave = leave) {
        Header(core, model, phase, now, partner)
        model.problem?.let { StatusBanner(BannerKind.Warning, problemText(it, core, model)) }
        Actions(model, now, exits) { work -> scope.launch { work() } }
    }
}

@Composable
private fun Header(core: AppCore, model: UnlockStatusModel, phase: UnlockRequestPhase?, now: Instant, partner: String) {
    val words = LocalContext.current
    val module = words.moduleName(core.device.snapshot?.module(model.slot), model.slot)
    val isOpen = phase is UnlockRequestPhase.Active
    LoggoutCard(tone = if (isOpen) CardTone.Green else CardTone.Normal) {
        // State changes are read out as they come (wireframe S9).
        Column(
            Modifier.fillMaxWidth().semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
            Arrangement.spacedBy(Spacing.xs),
        ) {
            if (phase is UnlockRequestPhase.Waiting || phase is UnlockRequestPhase.Approved || phase == null && model.isWorking) {
                CircularProgressIndicator(Modifier.align(Alignment.CenterHorizontally), LoggoutTheme.colors.primary.fill)
            }
            Text(
                words.headline(phase, module, partner, model.isWorking),
                Modifier.semantics { heading() },
                style = LoggoutType.title,
            )
            words.details(model, phase, module, partner).forEach {
                Text(it, color = LoggoutTheme.colors.textSecondary)
            }
        }
    }
}

@Composable
private fun Actions(model: UnlockStatusModel, now: Instant, exits: UnlockStatusExits, run: (suspend () -> Unit) -> Unit) {
    val phase = model.phase(now)
    if (phase is UnlockRequestPhase.Waiting) {
        SecondaryButton(stringResource(R.string.unlock_withdraw), { run { model.withdraw() } }, enabled = !model.isWorking)
    }
    if (model.offersRetryApply(now)) PrimaryButton(stringResource(R.string.common_try_again), { run { model.retryApply() } })
    if (model.offersGetHelp(now)) {
        // A link while waiting; prominent when the request ended without an opening.
        if (phase is UnlockRequestPhase.Waiting) GetHelpLink(getHelp(exits.help)) else GetHelpButton(getHelp(exits.help))
    }
    if (phase == UnlockRequestPhase.Denied) SecondaryButton(stringResource(R.string.unlock_read_your_why), exits.why)
    if (model.offersLowerLevel(now)) {
        val label = if (model.isLockdown) R.string.common_lower_the_level_24_h_wait else R.string.common_lower_the_level
        SecondaryButton(stringResource(label), exits.lowerLevel)
    }
    if (model.offersAskAgain(now)) PrimaryButton(stringResource(R.string.common_ask_again), exits.askAgain)
    if (model.offersOk(now)) {
        PrimaryButton(stringResource(R.string.common_ok), {
            run {
                model.acknowledge()
                exits.leave()
            }
        })
    }
}

@Composable
private fun problemText(problem: UnlockStatusModel.Problem, core: AppCore, model: UnlockStatusModel): String =
    when (problem) {
        UnlockStatusModel.Problem.CHECK_FAILED -> stringResource(R.string.unlock_couldnt_check_with_the_server_it_will)
        UnlockStatusModel.Problem.NOT_OPENED -> stringResource(
            R.string.common_couldnt_open_try_again,
            LocalContext.current.moduleName(core.device.snapshot?.module(model.slot), model.slot),
        )
        UnlockStatusModel.Problem.WITHDRAW_OFFLINE -> stringResource(R.string.unlock_youre_offline_the_request_is_still_open)
        UnlockStatusModel.Problem.WITHDRAW_FAILED -> stringResource(R.string.unlock_couldnt_withdraw_it_try_again)
    }

internal fun Context.headline(phase: UnlockRequestPhase?, module: String, partner: String, isChecking: Boolean): String =
    when (phase) {
        is UnlockRequestPhase.Waiting -> getString(R.string.unlock_waiting_for, partner)
        is UnlockRequestPhase.Approved -> getString(R.string.unlock_said_yes_opening, partner, module)
        is UnlockRequestPhase.Active -> getString(R.string.common_is_open_until, module, time(phase.until))
        is UnlockRequestPhase.Ended -> getString(R.string.unlock_is_shielded_again, module)
        UnlockRequestPhase.Denied -> getString(R.string.unlock_said_no_this_time, partner)
        UnlockRequestPhase.NoAnswer -> getString(R.string.unlock_no_answer_from_in_30_min, partner)
        is UnlockRequestPhase.ApprovalStale ->
            getString(R.string.unlock_approved_at_but_it_wasnt_used_within, partner, time(phase.approvedAt))
        UnlockRequestPhase.Withdrawn -> getString(R.string.unlock_you_withdrew_this_request)
        null -> getString(if (isChecking) R.string.unlock_checking_your_request else R.string.unlock_this_request_isnt_on_this_phone_any)
    }

internal fun Context.details(model: UnlockStatusModel, phase: UnlockRequestPhase?, module: String, partner: String) =
    when (phase) {
        is UnlockRequestPhase.Waiting -> listOfNotNull(
            model.request?.let { getString(R.string.unlock_min_sent, module, it.requestedMinutes, time(it.sentAt)) },
            getString(R.string.unlock_expires_at_if_no_answer, time(phase.expiresAt)),
        )
        is UnlockRequestPhase.Approved -> listOf(getString(R.string.unlock_checking_with_the_server))
        is UnlockRequestPhase.Active -> listOf(
            getString(R.string.unlock_approved_min, partner, phase.minutes),
            getString(R.string.unlock_today_counts_as_clean_with_help),
        )
        is UnlockRequestPhase.Ended -> listOf(getString(R.string.unlock_ended_at, time(phase.at)))
        UnlockRequestPhase.Denied ->
            listOf(getString(if (model.isLockdown) R.string.unlock_stays_locked else R.string.unlock_stays_blocked, module))
        UnlockRequestPhase.NoAnswer, UnlockRequestPhase.Withdrawn -> listOf(getString(R.string.unlock_nothing_was_unlocked))
        is UnlockRequestPhase.ApprovalStale, null -> emptyList()
    }
