package ch.phish.ungoon.features.partner

import android.content.Context
import android.icu.text.ListFormatter
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.data.partner.FriendSummary
import ch.phish.ungoon.data.partner.Invite
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.features.squad.SquadHome
import ch.phish.ungoon.features.squad.StartSquad
import ch.phish.ungoon.state.People
import ch.phish.ungoon.state.RequestLists
import ch.phish.ungoon.state.SquadState
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.CompactButton
import ch.phish.ungoon.ui.components.CompactButtonRow
import ch.phish.ungoon.ui.components.DestructiveButton
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.PersonRow
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType

/** What P1 shows, worked out from the state layer. Pure, so the variants are tested without a screen. */
internal data class HubState(val people: People, val lists: RequestLists, val showsKinds: Boolean) {
    enum class Variant { NO_PARTNER, INVITE_PENDING, PAIRED, MUTUAL }

    val variant: Variant
        get() = when (val partner = people.partner) {
            MyPartner.None -> Variant.NO_PARTNER
            is MyPartner.InviteOpen -> Variant.INVITE_PENDING
            is MyPartner.Paired -> if (partner.isMutual) Variant.MUTUAL else Variant.PAIRED
        }

    /** ON-8: no partner of my own, but I support someone. */
    val isSupporter: Boolean get() = variant == Variant.NO_PARTNER && people.friends.isNotEmpty()

    /** "I have a code" sits under the friends whenever the top card does not offer it already. */
    val showsCodeUnderFriends: Boolean get() = variant != Variant.NO_PARTNER || isSupporter

    /** PA-7, the same rule as `Requests.offersPartnerBack`: known, not mutual, no partner, nothing of mine open. */
    val askBackFriends: List<FriendSummary>
        get() = if (!people.isKnown || people.partner != MyPartner.None || lists.outgoingBack != null) {
            emptyList()
        } else {
            people.friends.filterNot { it.isMutual }
        }
}

internal class HubActions(
    val invite: () -> Unit,
    val enterCode: () -> Unit,
    val shareAgain: (Invite) -> Unit,
    val cancelInvite: () -> Unit,
    val askBack: (FriendSummary) -> Unit,
    val cancelAskBack: () -> Unit,
    val openFriend: (FriendSummary) -> Unit,
    val unpair: () -> Unit,
)

/** P1-InvitePending "Share again", P3 "Share invite". Links are not live yet: the code alone (PA-1). */
internal fun Context.inviteMessage(invite: Invite, from: String?): String = getString(
    R.string.partner_be_my_partner_code_valid_24_h, getString(R.string.app_name), invite.displayCode, from.orEmpty(),
)

@Composable
internal fun ColumnScope.MyPartnerSection(
    state: HubState,
    isAskingBack: Boolean,
    askBackError: String?,
    actions: HubActions,
) {
    val context = LocalContext.current
    SectionLabel(stringResource(R.string.partner_my_partner))
    LoggoutCard {
        when (val partner = state.people.partner) {
            MyPartner.None -> if (state.isSupporter) {
                val names = state.people.friends.map { it.displayName }
                Text(
                    stringResource(R.string.partner_youre_supporting, ListFormatter.getInstance(LocalConfiguration.current.locales[0]).format(names)),
                    style = LoggoutType.headline,
                )
                Text(stringResource(R.string.partner_want_a_partner_for_yourself))
                SecondaryButton(stringResource(R.string.partner_invite_a_partner), actions.invite)
            } else {
                Text(stringResource(R.string.partner_someone_in_your_corner), style = LoggoutType.headline)
                Text(stringResource(R.string.partner_a_partner_approves_unlocks_and_hears_if))
                PrimaryButton(stringResource(R.string.partner_invite_a_partner), actions.invite)
                SecondaryButton(stringResource(R.string.partner_i_have_a_code), actions.enterCode)
            }
            is MyPartner.InviteOpen -> {
                Text(stringResource(R.string.partner_invite_sent, partner.invite.displayCode), style = LoggoutType.headline)
                Text(
                    stringResource(R.string.partner_expires_x, context.dayTime(partner.invite.expiresAt)),
                    color = LoggoutTheme.colors.textSecondary,
                )
                CompactButtonRow {
                    CompactButton(stringResource(R.string.partner_share_again), { actions.shareAgain(partner.invite) })
                    CompactButton(stringResource(R.string.common_cancel), actions.cancelInvite)
                }
            }
            is MyPartner.Paired -> {
                Text(
                    if (partner.isMutual) {
                        stringResource(R.string.partner_x_mutual, partner.displayName)
                    } else {
                        stringResource(R.string.partner_x_since_x, partner.displayName, context.day(partner.since))
                    },
                    Modifier.semantics(mergeDescendants = true) {},
                    style = LoggoutType.headline,
                )
                Text(
                    stringResource(
                        if (state.showsKinds) R.string.partner_sees_levels_streaks_states else R.string.partner_sees_only_an_overall_state,
                    ),
                    color = LoggoutTheme.colors.textSecondary,
                )
            }
        }
        AskedBack(state, isAskingBack, askBackError, actions)
    }
    FriendsSection(state, actions)
    if (state.people.hasPartner) {
        DestructiveButton(stringResource(R.string.partner_unpair), actions.unpair)
    }
}

/** P1-AskedBack (PA-7): the button, the waiting line with "Cancel request", or how it ended. */
@Composable
private fun ColumnScope.AskedBack(state: HubState, isWorking: Boolean, error: String?, actions: HubActions) {
    val context = LocalContext.current
    val asked = state.lists.outgoingBack
    if (asked != null) {
        Text(
            stringResource(R.string.partner_you_asked_to_be_your_partner_too, asked.displayName, context.time(asked.createdAt)),
            style = LoggoutType.headline,
        )
        Text(
            stringResource(R.string.partner_waiting_for_ends, asked.displayName, context.dayTime(asked.expiresAt)),
            color = LoggoutTheme.colors.textSecondary,
        )
        SecondaryButton(stringResource(R.string.partner_cancel_request), actions.cancelAskBack, enabled = !isWorking)
    } else {
        state.lists.backEnded?.let { ended ->
            Text(
                if (ended.isExpired) {
                    stringResource(R.string.partner_no_answer_from_you_can_ask_again, ended.name)
                } else {
                    stringResource(R.string.partner_said_no_for_now_you_can_ask, ended.name)
                },
                color = LoggoutTheme.colors.textSecondary,
            )
        }
        state.askBackFriends.forEach { friend ->
            SecondaryButton(
                stringResource(R.string.partner_ask_to_be_my_partner_too, friend.displayName),
                { actions.askBack(friend) },
                enabled = !isWorking,
            )
        }
    }
    if (error != null) StatusBanner(BannerKind.Error, error)
}

@Composable
private fun ColumnScope.FriendsSection(state: HubState, actions: HubActions) {
    SectionLabel(stringResource(R.string.partner_im_partner_for))
    val friends = state.people.friends
    if (friends.isEmpty() && !state.showsCodeUnderFriends) {
        LoggoutCard { Text(stringResource(R.string.partner_nobody_yet), color = LoggoutTheme.colors.textSecondary) }
        return
    }
    val rows = friends.map { friend -> @Composable { FriendRow(friend) { actions.openFriend(friend) } } } +
        if (friends.isEmpty()) {
            listOf(@Composable { SettingRow(stringResource(R.string.partner_nobody_yet)) })
        } else {
            emptyList()
        } +
        if (state.showsCodeUnderFriends) {
            listOf(@Composable { SettingRow(stringResource(R.string.partner_i_have_a_code), onClick = actions.enterCode) })
        } else {
            emptyList()
        }
    CardList(rows)
    if (state.variant == HubState.Variant.MUTUAL) {
        Text(
            stringResource(R.string.partner_you_look_out_for_each_other),
            color = LoggoutTheme.colors.textSecondary,
            style = LoggoutType.footnote,
        )
    }
}

/** "Jo · 2 modules · ok" or "Kim · 1 alert"; mutual is said in words, not only by a symbol. */
@Composable
private fun FriendRow(friend: FriendSummary, onClick: () -> Unit) {
    val status = if (friend.openAlerts > 0) {
        pluralStringResource(R.plurals.common_n_alerts, friend.openAlerts, friend.openAlerts)
    } else {
        pluralStringResource(R.plurals.partner_modules_ok, friend.modulesOn, friend.modulesOn)
    }
    val detail = if (friend.isMutual) {
        stringResource(R.string.partner_android_dot, stringResource(R.string.partner_mutual), status)
    } else {
        status
    }
    PersonRow(friend.displayName, detail, onClick = onClick)
}

/**
 * N7: as on the iPhone (`openSquad(.start / .join)` goes through K1), a removal not seen yet shows K1-Removed first;
 * otherwise straight to [wanted].
 */
internal fun squadEntry(squad: SquadState, wanted: Any): Any = if (squad.wasRemoved) SquadHome else wanted

/** Below the partner sections in every state (SQ-14: squad members never appear above). */
@Composable
internal fun ColumnScope.SquadSection(squad: SquadState, nav: NavController) {
    SectionLabel(stringResource(R.string.common_squad))
    val overview = squad.overview
    if (squad.isIn == true && overview != null) {
        val name = overview.ownerName?.let { stringResource(R.string.squad_s_squad, it) } ?: stringResource(R.string.common_squad)
        val people = pluralStringResource(R.plurals.squad_n_people, overview.memberCount, overview.memberCount)
        CardList(listOf { SettingRow(stringResource(R.string.partner_android_dot, name, people), onClick = { nav.navigate(SquadHome) }) })
    } else {
        CardList(
            listOf(
                { SettingRow(stringResource(R.string.common_start_a_squad), onClick = { nav.navigate(squadEntry(squad, StartSquad)) }) },
                // N8: P4 takes partner and squad codes alike, so a partner's code typed here works too.
                { SettingRow(stringResource(R.string.common_join_with_a_code), onClick = { nav.navigate(squadEntry(squad, AcceptInvite)) }) },
            ),
        )
    }
}
