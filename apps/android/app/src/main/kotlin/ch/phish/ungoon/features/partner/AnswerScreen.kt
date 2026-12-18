package ch.phish.ungoon.features.partner

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerRequest
import ch.phish.ungoon.data.partner.PartnerRequestDetail
import ch.phish.ungoon.data.partner.RequestAnswer
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CompactButtonRow
import ch.phish.ungoon.ui.components.DestructiveButton
import ch.phish.ungoon.ui.components.LevelBadge
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import java.time.Duration
import java.util.UUID
import kotlinx.coroutines.launch

internal sealed interface AnswerPhase {
    data object Loading : AnswerPhase
    data class Open(val request: PartnerRequest, val isSending: Boolean = false, val failed: Boolean = false) : AnswerPhase
    data class Answered(val text: String) : AnswerPhase

    /** P6-Expired: expired, withdrawn, or answered on another phone before this one looked. */
    data class Gone(val request: PartnerRequest?) : AnswerPhase
}

/** P6 · Request decision (UR-2, UR-4, LV-11). Also the target of a push: the row is read again first (UR-3). */
@Composable
internal fun AnswerScreen(core: AppCore, nav: NavController, requestId: UUID?) {
    PrivateScreen() // a friend's kind, minutes and reason
    HoldQuestions(core) // P10 never covers P6
    val context = LocalContext.current
    val resources = LocalResources.current
    // The answer's confirmation is saved: after a rotation a fresh read would only say "already answered".
    var answered by rememberSaveable { mutableStateOf<String?>(null) }
    var phase by remember { mutableStateOf<AnswerPhase>(answered?.let(AnswerPhase::Answered) ?: AnswerPhase.Loading) }
    LaunchedEffect(requestId) {
        if (answered != null) return@LaunchedEffect
        val request = requestId?.let { core.requests.find(it) }
        phase = if (request == null || request.expiresAt <= core.device.now()) {
            AnswerPhase.Gone(request)
        } else {
            AnswerPhase.Open(request)
        }
    }

    fun send(request: PartnerRequest, answer: RequestAnswer) {
        if (request.expiresAt <= core.device.now()) {
            phase = AnswerPhase.Gone(request)
            return
        }
        phase = AnswerPhase.Open(request, isSending = true)
        core.services.scope.launch {
            val failed = core.requests.answer(request.id, answer).errorOrNull
            val at = context.time(core.device.now())
            val done = when (failed) {
                null -> context.answeredText(request, answer, at)
                PartnerError.RequestClosed -> resources.getString(R.string.partner_already_answered_on_your_other_device)
                else -> null
            }
            answered = done
            phase = done?.let(AnswerPhase::Answered) ?: AnswerPhase.Open(request, failed = true)
        }
    }

    val isWeakening = (phase as? AnswerPhase.Open)?.request?.detail is PartnerRequestDetail.Weakening
    val title = stringResource(if (isWeakening) R.string.partner_change_request else R.string.common_unlock_request)
    LoggoutScreen(title, helpAction(nav), leave = closeAction(nav)) {
        when (val now = phase) {
            AnswerPhase.Loading -> LoadingRow(stringResource(R.string.partner_loading))
            is AnswerPhase.Answered -> StatusBanner(BannerKind.Success, now.text)
            is AnswerPhase.Gone -> Text(
                if (now.request != null) {
                    stringResource(R.string.partner_this_request_expired_at_or_was_withdrawn, context.time(now.request.expiresAt))
                } else {
                    stringResource(R.string.common_this_was_already_answered_withdrawn_or_expired)
                },
            )
            is AnswerPhase.Open -> RequestCard(core, now) { answer -> send(now.request, answer) }
        }
    }
}

private fun android.content.Context.answeredText(request: PartnerRequest, answer: RequestAnswer, at: String): String =
    when (answer) {
        RequestAnswer.Deny -> getString(R.string.partner_you_said_no_at, at)
        is RequestAnswer.Approve -> when (val detail = request.detail) {
            is PartnerRequestDetail.Unlock ->
                getString(R.string.partner_you_approved_min_at, (answer.minutes ?: detail.minutes).toString(), at)
            is PartnerRequestDetail.Weakening -> getString(R.string.partner_you_approved_at, at)
        }
    }

@Composable
private fun ColumnScope.RequestCard(core: AppCore, open: AnswerPhase.Open, onAnswer: (RequestAnswer) -> Unit) {
    val context = LocalContext.current
    val request = open.request
    val name = request.requesterName
    val muted = LoggoutTheme.colors.textSecondary
    val sending = if (open.isSending) stringResource(R.string.partner_saving) else null
    when (val detail = request.detail) {
        is PartnerRequestDetail.Unlock -> {
            val reason = detail.reason?.let(context::reasonName)
            if (request.slot == null) {
                Undisclosed(
                    if (reason == null) {
                        stringResource(R.string.partner_asks_to_unlock_a_module_for_min, name, detail.minutes.toString())
                    } else {
                        stringResource(R.string.partner_asks_to_unlock_a_module_for_min_2, name, detail.minutes.toString(), reason)
                    },
                    name,
                )
            } else {
                val module = context.friendModule(request.slot)
                Text(stringResource(R.string.partner_asks_to_unlock, name), style = LoggoutType.headline)
                Text(
                    if (reason == null) {
                        stringResource(R.string.partner_for_min, module, detail.minutes.toString())
                    } else {
                        stringResource(R.string.partner_for_min_2, module, detail.minutes.toString(), reason)
                    },
                    style = LoggoutType.title,
                )
            }
            Text(stringResource(R.string.partner_sent_expires, context.time(request.sentAt), context.time(request.expiresAt)), color = muted)
            val left = Duration.between(core.device.now(), request.expiresAt).toMinutes().coerceAtLeast(1)
            Text(stringResource(R.string.partner_left_to_answer, stringResource(R.string.common_x_min, left.toString())), color = muted)
            if (open.failed) StatusBanner(BannerKind.Error, stringResource(R.string.partner_couldnt_send_your_answer_try_again))
            PrimaryButton(
                stringResource(R.string.partner_approve_min, detail.minutes.toString()), { onAnswer(RequestAnswer.Approve()) },
                enabled = !open.isSending, loadingText = sending,
            )
            ApproveFor(enabled = !open.isSending) { minutes -> onAnswer(RequestAnswer.Approve(minutes)) }
            DestructiveButton(stringResource(R.string.common_deny), { onAnswer(RequestAnswer.Deny) }, enabled = !open.isSending)
            Text(stringResource(R.string.partner_youll_never_see_which_app), color = muted, style = LoggoutType.footnote)
        }
        is PartnerRequestDetail.Weakening -> {
            val module = context.friendModule(request.slot)
            val from = detail.from
            val to = detail.to
            when {
                request.slot == null -> Undisclosed(stringResource(R.string.partner_asks_to_make_a_module_less_strict, name), name)
                from != null && to != null -> {
                    Text(stringResource(R.string.partner_wants_to_make_less_strict_2, name, module), style = LoggoutType.headline)
                    val fromName = context.levelName(from)
                    val toName = context.levelName(to)
                    val toWord = stringResource(R.string.partner_to)
                    // One element read as "Lockdown to Commit": the badges' own labels and the arrow are replaced.
                    CompactButtonRow(
                        Modifier.clearAndSetSemantics {
                            contentDescription = "$fromName $toWord $toName"
                        },
                    ) {
                        LevelBadge(from, fromName, fromName)
                        Text("→")
                        LevelBadge(to, toName, toName)
                    }
                }
                else -> Text(
                    detail.change?.let { stringResource(R.string.partner_wants_to_make_less_strict_3, name, module, context.askedChange(it)) }
                        ?: stringResource(R.string.partner_wants_to_make_less_strict, name, module),
                    style = LoggoutType.headline,
                )
            }
            if (open.failed) StatusBanner(BannerKind.Error, stringResource(R.string.partner_couldnt_send_your_answer_try_again))
            PrimaryButton(stringResource(R.string.common_approve), { onAnswer(RequestAnswer.Approve()) }, enabled = !open.isSending, loadingText = sending)
            DestructiveButton(stringResource(R.string.common_deny), { onAnswer(RequestAnswer.Deny) }, enabled = !open.isSending)
            Text(stringResource(R.string.partner_if_you_dont_answer_nothing_changes), color = muted, style = LoggoutType.footnote)
        }
    }
}

/** PA-8: the friend shares no kind, so the request is about "a module". */
@Composable
private fun ColumnScope.Undisclosed(sentence: String, name: String) {
    Text(sentence, style = LoggoutType.title)
    Text(stringResource(R.string.partner_doesnt_share_which_module_message_them_if, name), color = LoggoutTheme.colors.textSecondary)
}

/** "Approve for…": 5, 15, 30 or 60 minutes (UR-1). */
@Composable
private fun ApproveFor(enabled: Boolean, onPick: (Int) -> Unit) {
    var isOpen by remember { mutableStateOf(false) }
    val spoken = stringResource(R.string.partner_approve_for_menu_5_15_30_or)
    Box {
        SecondaryButton(
            stringResource(R.string.partner_approve_for), { isOpen = true },
            Modifier.semantics { contentDescription = spoken }, enabled = enabled,
        )
        DropdownMenu(isOpen, { isOpen = false }, containerColor = LoggoutTheme.colors.card) {
            RuleConstants.unlockDurationsMinutes.forEach { minutes ->
                DropdownMenuItem(
                    { Text(stringResource(R.string.common_x_min, minutes.toString())) },
                    {
                        isOpen = false
                        onPick(minutes)
                    },
                )
            }
        }
    }
}
