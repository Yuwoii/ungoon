package ch.phish.ungoon.features.modules

import android.text.format.DateUtils
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.data.partner.FriendOverview
import ch.phish.ungoon.data.partner.FriendSummary
import ch.phish.ungoon.data.partner.PartnerRequest
import ch.phish.ungoon.data.partner.PartnerRequestDetail
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.PersonRow
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import java.time.Instant
import java.util.UUID

/** M1-Start: three cards (M1StartCards). "Add a partner" opens P1, "Enter a code" the supporter path (FL-09b). */
@Composable
internal fun ColumnScope.StartCards(actions: HomeActions) {
    LoggoutCard {
        Text(stringResource(R.string.modules_protect_your_first_app), style = LoggoutType.headline)
        Text(
            stringResource(R.string.modules_pick_a_vice_and_what_to_block),
            color = LoggoutTheme.colors.textSecondary,
            style = LoggoutType.subhead,
        )
        PrimaryButton(stringResource(R.string.modules_start), actions.add)
    }
    CardList(
        listOf<@Composable () -> Unit>(
            {
                SettingRow(
                    stringResource(R.string.common_add_a_partner),
                    description = stringResource(R.string.modules_with_a_partner_gambling_and_porn_need),
                    onClick = actions.partnerTab,
                )
            },
        ),
    )
    CardList(
        listOf<@Composable () -> Unit>(
            {
                SettingRow(
                    stringResource(R.string.modules_supporting_a_friend),
                    description = stringResource(R.string.common_enter_a_code),
                    onClick = actions.supporterStart,
                )
            },
        ),
    )
}

/**
 * M1-Supporter (M1SupporterSection): each friend with ok / alerts, the last check-in and the fixed 36 h line; their
 * open requests (P6); and, without own modules, "Want help for yourself too?". The P5 data is fetched per friend;
 * while it is missing (offline) only what the friend list knows is shown, never a guess.
 */
@Composable
internal fun ColumnScope.SupporterBody(
    core: AppCore,
    friends: List<FriendSummary>,
    actions: HomeActions,
    offerSetUp: Boolean,
) {
    val overviews by produceState(emptyMap<UUID, FriendOverview>(), friends) {
        value = friends.mapNotNull { friend -> core.requests.overview(friend.id).valueOrNull?.let { friend.id to it } }.toMap()
    }
    val now = rememberNow(core)
    SectionLabel(stringResource(R.string.modules_youre_supporting))
    CardList(
        friends.map { friend ->
            @Composable {
                PersonRow(
                    friend.displayName,
                    friendLines(friend, overviews[friend.id], now),
                    onClick = { actions.friend(friend.id.toString()) },
                )
            }
        },
    )
    val open = overviews.values.mapNotNull { it.openRequest }.sortedBy { it.sentAt }
    if (open.isNotEmpty()) {
        SectionLabel(stringResource(R.string.modules_open_requests))
        CardList(
            open.map { request ->
                @Composable { SettingRow(requestLine(request), onClick = { actions.request(request.id.toString()) }) }
            },
        )
    }
    if (offerSetUp) {
        CardList(
            listOf<@Composable () -> Unit>(
                {
                    SettingRow(
                        stringResource(R.string.modules_want_help_for_yourself_too),
                        description = stringResource(R.string.modules_set_up),
                        onClick = actions.add,
                    )
                },
            ),
        )
    }
}

/** "✓ ok" or "! 2 alerts" (a symbol and a word, never colour alone), then check-in and the 36 h line. */
@Composable
private fun friendLines(friend: FriendSummary, overview: FriendOverview?, now: Instant): String {
    val state = if (friend.openAlerts > 0) {
        "! " + pluralStringResource(R.plurals.common_n_alerts, friend.openAlerts, friend.openAlerts)
    } else {
        "✓ " + stringResource(R.string.common_ok_2)
    }
    val checkIn = overview?.let {
        it.lastCheckIn?.let { at ->
            val ago = DateUtils.getRelativeTimeSpanString(at.toEpochMilli(), now.toEpochMilli(), DateUtils.MINUTE_IN_MILLIS)
            stringResource(R.string.common_last_check_in, ago.toString())
        } ?: stringResource(R.string.common_no_check_in_yet)
    }
    // TA-3: describes the alert, never the phone's timing; with no module on no alert is ever sent.
    val threshold = overview?.let {
        if (it.hasModulesOn) {
            stringResource(R.string.common_youre_alerted_if_theres_no_check_in, "${it.thresholdHours}")
        } else {
            stringResource(R.string.common_hasnt_turned_on_any_modules_yet, friend.displayName)
        }
    }
    return listOfNotNull(state, checkIn, threshold).joinToString("\n")
}

/** "Request: Gaming 15 min" (the P5 sentences). "a module" when the friend does not share kinds (PA-8). */
@Composable
private fun requestLine(request: PartnerRequest): String = when (val detail = request.detail) {
    is PartnerRequestDetail.Unlock -> request.slot?.let {
        stringResource(R.string.partner_request_min, stringResource(slotNameRes(it)), "${detail.minutes}")
    } ?: stringResource(R.string.partner_request_a_module_min, "${detail.minutes}")
    is PartnerRequestDetail.Weakening -> request.slot?.let {
        stringResource(R.string.partner_request_make_less_strict, stringResource(slotNameRes(it)))
    } ?: stringResource(R.string.partner_request_make_a_module_less_strict)
}
