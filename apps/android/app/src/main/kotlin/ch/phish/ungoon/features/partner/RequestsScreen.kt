package ch.phish.ungoon.features.partner

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerRequest
import ch.phish.ungoon.data.partner.PartnerRequestDetail
import ch.phish.ungoon.features.modules.ModuleDetail
import ch.phish.ungoon.features.unlock.UnlockStatus
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import java.util.UUID
import kotlinx.coroutines.launch

/**
 * P9 · Requests (UR-7, PA-7): "To answer" and "Mine". Only what P6 shows anyway: never an app, a site or a typed
 * reason. My own rows name my own modules, labels included, so the screen is private.
 */
@Composable
internal fun RequestsScreen(core: AppCore, nav: NavController) {
    PrivateScreen()
    val context = LocalContext.current
    val lists by core.requests.state.collectAsStateWithLifecycle()
    val people by core.people.collectAsStateWithLifecycle()
    core.stored.collectAsStateWithLifecycle().value // my own requests are in the stored state
    var workingOn by remember { mutableStateOf<UUID?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) { core.requests.refresh() }

    fun backAnswer(id: UUID, block: suspend () -> PartnerError?) {
        if (workingOn != null) return
        workingOn = id
        core.services.scope.launch {
            error = block()?.let(context::partnerErrorText)
            workingOn = null
        }
    }

    val partner = people.partnerName ?: stringResource(R.string.common_your_partner)
    val now = core.device.now()
    val unlocks = core.requests.myUnlocks
    val weakenings = core.requests.myWeakenings
    val outgoing = lists.outgoingBack
    val hasToAnswer = lists.incoming.isNotEmpty() || lists.incomingBack.isNotEmpty()
    val hasMine = unlocks.isNotEmpty() || weakenings.isNotEmpty() || outgoing != null
    val modules = core.device.snapshot?.modules.orEmpty()
    fun own(slot: ch.phish.ungoon.core.rules.ModuleSlot) = context.ownModule(slot, modules.firstOrNull { it.id == slot }?.customLabel)

    RefreshingScreen(stringResource(R.string.partner_requests), helpAction(nav), core.requests::refresh, backAction(nav)) {
        when (val failed = lists.error) {
            null -> Unit
            PartnerError.Offline -> StatusBanner(BannerKind.Error, stringResource(R.string.partner_youre_offline_this_list_may_be_out))
            else -> StatusBanner(BannerKind.Error, context.partnerErrorText(failed))
        }
        error?.let { StatusBanner(BannerKind.Error, it) }
        if (!hasToAnswer && !hasMine) {
            val someone = people.partnerName ?: people.friends.firstOrNull()?.displayName
            Text(
                if (someone != null) {
                    stringResource(R.string.partner_nothing_waiting_requests_from_and_your_own, someone)
                } else {
                    stringResource(R.string.partner_nothing_waiting_requests_show_up_here)
                },
                color = LoggoutTheme.colors.textSecondary,
            )
        }
        if (hasToAnswer) {
            SectionLabel(stringResource(R.string.partner_to_answer))
            lists.incomingBack.forEach { back ->
                LoggoutCard {
                    Text(stringResource(R.string.partner_asks_you_to_be_their_partner_too, back.displayName), style = LoggoutType.headline)
                    Text(stringResource(R.string.partner_youd_get_their_unlock_requests_and_alerts), color = LoggoutTheme.colors.textSecondary)
                    val busy = workingOn == back.id
                    PrimaryButton(
                        stringResource(R.string.common_accept),
                        { backAnswer(back.id) { core.requests.answerPartnerBack(back.id, accept = true).errorOrNull } },
                        enabled = workingOn == null, loadingText = if (busy) stringResource(R.string.partner_saving) else null,
                    )
                    SecondaryButton(
                        stringResource(R.string.partner_decline),
                        { backAnswer(back.id) { core.requests.answerPartnerBack(back.id, accept = false).errorOrNull } },
                        enabled = workingOn == null,
                    )
                }
            }
            if (lists.incoming.isNotEmpty()) {
                CardList(lists.incoming.map { request -> @Composable { IncomingRow(request) { nav.navigate(AnswerRequest(request.id.toString())) } } })
            }
        }
        if (hasMine) {
            SectionLabel(stringResource(R.string.partner_mine))
            val rows = unlocks.map { request ->
                @Composable {
                    val phase = request.phase(now)
                    val state = stringResource(if (phase is UnlockRequestPhase.Approved) R.string.common_approved else R.string.partner_waiting)
                    val detail = if (phase is UnlockRequestPhase.Approved) {
                        stringResource(R.string.partner_for_use_by, partner, context.time(phase.applyBy))
                    } else {
                        stringResource(R.string.partner_for_expires, partner, context.time(request.expiresAt))
                    }
                    TwoLineRow(stringResource(R.string.partner_x_n_min_x, own(request.slot), request.requestedMinutes, state), detail, null) {
                        nav.navigate(UnlockStatus(request.slot))
                    }
                }
            } + weakenings.map { request ->
                @Composable {
                    TwoLineRow(
                        stringResource(R.string.partner_change_request_waiting, own(request.slot)),
                        stringResource(R.string.partner_for_sent, partner, context.time(request.sentAt)), null,
                    ) { nav.navigate(ModuleDetail(request.slot)) }
                }
            }
            if (rows.isNotEmpty()) CardList(rows)
            if (outgoing != null) {
                LoggoutCard {
                    Text(stringResource(R.string.partner_you_asked_to_be_your_partner_too_2, outgoing.displayName), style = LoggoutType.headline)
                    Text(
                        stringResource(R.string.partner_waiting_for_ends, outgoing.displayName, context.dayTime(outgoing.expiresAt)),
                        color = LoggoutTheme.colors.textSecondary,
                    )
                    SecondaryButton(
                        stringResource(R.string.partner_cancel_request),
                        { backAnswer(outgoing.id) { core.requests.cancelPartnerBack().errorOrNull } },
                        enabled = workingOn == null,
                    )
                }
            }
        }
    }
}

/** "Alex · Gaming · 15 min / expires 14:32", read in full: "Alex asks to unlock Gaming for 15 minutes, expires 14:32". */
@Composable
private fun IncomingRow(request: PartnerRequest, onClick: () -> Unit) {
    val context = LocalContext.current
    val module = context.friendModule(request.slot)
    val expires = context.time(request.expiresAt)
    when (val detail = request.detail) {
        is PartnerRequestDetail.Unlock -> TwoLineRow(
            stringResource(R.string.partner_x_x_n_min, request.requesterName, module, detail.minutes),
            stringResource(R.string.partner_expires_x_2, expires),
            stringResource(R.string.partner_asks_to_unlock_for_minutes_expires, request.requesterName, module, detail.minutes, expires),
            onClick,
        )
        is PartnerRequestDetail.Weakening -> TwoLineRow(
            stringResource(R.string.partner_android_dot, request.requesterName, module),
            stringResource(R.string.partner_change_request_expires, expires),
            stringResource(R.string.partner_asks_to_make_less_strict_expires, request.requesterName, module, expires),
            onClick,
        )
    }
}

@Composable
private fun TwoLineRow(title: String, detail: String, spoken: String?, onClick: () -> Unit) {
    // The button merges what is inside; with [spoken] that is one sentence instead of the two short lines.
    Column(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.m, vertical = Spacing.s),
    ) {
        Column(
            if (spoken != null) Modifier.clearAndSetSemantics { contentDescription = spoken } else Modifier,
            Arrangement.spacedBy(Spacing.xxs),
        ) {
            Text(title, style = LoggoutType.headline)
            Text(detail, color = LoggoutTheme.colors.textSecondary)
        }
    }
}
