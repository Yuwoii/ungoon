package ch.phish.ungoon.features.unlock

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.UnlockRequestLimit
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.CheckRow
import ch.phish.ungoon.ui.components.GetHelpButton
import ch.phish.ungoon.ui.components.GetHelpLink
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.SegmentedChoice
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit

/** S8 from the navigation. Once sent it gives way to S9 for the same module. */
@Composable
fun AskPartnerScreen(context: FeatureContext, slot: ModuleSlot?) {
    if (slot == null) return LeaveAtOnce(context)
    val model = rememberScreenModel(slot.code) { AskPartnerModel(context.core, slot) }
    AskPartnerScreen(
        context.core, model,
        onLeave = { context.nav.popBackStack() },
        onHelp = { context.nav.toHelp(slot) },
        onSent = {
            context.nav.navigate(UnlockStatus(slot)) { popUpTo<AskPartner> { inclusive = true } }
        },
    )
}

@Composable
fun AskPartnerScreen(core: AppCore, model: AskPartnerModel, onLeave: () -> Unit, onHelp: () -> Unit, onSent: () -> Unit) {
    PrivateScreen() // a Custom label may be in the question
    val people by core.people.collectAsState()
    val words = LocalContext.current
    val partner = people.partnerName ?: stringResource(R.string.common_your_partner)
    val phase = model.phase
    val isComposing = phase == AskPartnerModel.Phase.Compose || phase == AskPartnerModel.Phase.Sending
    val leave = LeaveAction(stringResource(if (isComposing) R.string.common_cancel else R.string.common_close), true) {
        if (phase != AskPartnerModel.Phase.Sending) onLeave()
    }
    // Sending runs in the app's scope; S9 follows from the model's phase, so a screen rebuilt meanwhile (rotation)
    // still moves on once the request went out.
    val send: () -> Unit = { core.services.scope.launch { model.send() } }
    val latestOnSent by rememberUpdatedState(onSent)
    LaunchedEffect(phase) { if (phase == AskPartnerModel.Phase.Sent) latestOnSent() }
    // System back does nothing while sending, like Cancel: the person must see that it went out.
    BackHandler(phase == AskPartnerModel.Phase.Sending) {}
    LoggoutScreen(stringResource(R.string.unlock_ask_to_unlock, partner), getHelp(onHelp), leave = leave) {
        when (phase) {
            AskPartnerModel.Phase.Compose -> ComposePart(core, model, partner, people.account?.displayName, send)
            AskPartnerModel.Phase.Sending, AskPartnerModel.Phase.Sent ->
                LoadingRow(stringResource(R.string.unlock_sending))
            is AskPartnerModel.Phase.LimitReached -> {
                StatusBanner(
                    BannerKind.Warning, words.limitTitle(phase.limit, core.device.now()),
                    message = (phase.limit as? UnlockRequestLimit.TooSoon)?.let {
                        val gap = RuleConstants.unlockRequestMinimumGap.toMinutes().toInt()
                        stringResource(R.string.unlock_min_between_unlock_requests, gap)
                    },
                )
                GetHelpButton(getHelp(onHelp))
            }
            AskPartnerModel.Phase.Offline -> {
                StatusBanner(
                    BannerKind.Error, stringResource(R.string.unlock_cant_be_reached_right_now_youre_offline, partner),
                    message = stringResource(R.string.unlock_requests_arent_saved_for_later_an_old),
                )
                GetHelpButton(getHelp(onHelp))
                SecondaryButton(stringResource(R.string.common_try_again), send)
            }
            AskPartnerModel.Phase.Failed -> {
                StatusBanner(BannerKind.Error, stringResource(R.string.unlock_that_didnt_send_try_again_in_a))
                PrimaryButton(stringResource(R.string.common_try_again), send)
                GetHelpLink(getHelp(onHelp))
            }
        }
    }
}

@Composable
private fun ComposePart(core: AppCore, model: AskPartnerModel, partner: String, me: String?, onSend: () -> Unit) {
    val words = LocalContext.current
    val module = words.moduleName(core.device.snapshot?.module(model.slot), model.slot)
    LoggoutCard {
        SectionHeading(stringResource(R.string.unlock_for_how_long, module))
        SegmentedChoice(
            model.durations.map { stringResource(R.string.common_x_min, "$it") },
            model.durations.indexOf(model.minutes),
            { model.choose(model.durations[it]) },
        )
    }
    SectionLabel(stringResource(R.string.unlock_reason_optional))
    CardList(
        UnlockPresetReason.entries.map { reason ->
            @Composable { CheckRow(words.reasonTitle(reason), model.reason == reason, { model.toggle(reason) }) }
        },
    )
    LoggoutCard(Modifier.semantics(mergeDescendants = true) {}) {
        Text(words.preview(model, partner, me))
        Text(
            stringResource(R.string.unlock_never_which_app),
            color = LoggoutTheme.colors.textSecondary,
            style = LoggoutType.subhead,
        )
    }
    PrimaryButton(stringResource(R.string.unlock_send), onSend, enabled = model.canSend)
}

@Composable
private fun SectionHeading(text: String) =
    Text(
        text,
        Modifier.semantics { heading() },
        style = LoggoutType.headline,
    )

internal fun Context.reasonTitle(reason: UnlockPresetReason): String = getString(
    when (reason) {
        UnlockPresetReason.WORK -> R.string.common_work
        UnlockPresetReason.TALKING_TO_SOMEONE -> R.string.common_talking_to_someone
        UnlockPresetReason.OTHER -> R.string.common_other
    },
)

/** "Sam sees: “Alex asks to unlock Gaming for 15 min · Work”." Exactly what goes out; never which app. */
internal fun Context.preview(model: AskPartnerModel, partner: String, me: String?): String {
    val who = me ?: getString(R.string.common_you)
    val what = if (model.showsKind) partnerFacingName(model.slot) else getString(R.string.common_a_module)
    val sentence = model.reason?.let {
        getString(R.string.unlock_asks_to_unlock_for_min_2, who, what, model.minutes, reasonTitle(it))
    } ?: getString(R.string.unlock_asks_to_unlock_for_min, who, what, model.minutes)
    return getString(R.string.unlock_x_sees_x, partner, getString(R.string.common_x, sentence))
}

/** "You can ask again at 14:12." or "That's 6 in 24 hours. You can ask again at 08:40 tomorrow." */
internal fun Context.limitTitle(limit: UnlockRequestLimit, now: Instant): String {
    val at = retryText(limit.retryAt, now)
    return when (limit) {
        is UnlockRequestLimit.TooSoon -> getString(R.string.unlock_you_can_ask_again_at, at)
        is UnlockRequestLimit.DailyLimit ->
            getString(R.string.common_thats_in_24_hours_you_can_ask, RuleConstants.UNLOCK_REQUESTS_PER_DAY, at)
    }
}

/** "14:12", "08:40 tomorrow", or a date further out. */
internal fun Context.retryText(at: Instant, now: Instant): String {
    val zone = ZoneId.systemDefault()
    val days = ChronoUnit.DAYS.between(now.atZone(zone).toLocalDate(), at.atZone(zone).toLocalDate())
    return when (days) {
        0L -> time(at)
        1L -> getString(R.string.unlock_x_tomorrow, time(at))
        else -> dayTime(at)
    }
}
