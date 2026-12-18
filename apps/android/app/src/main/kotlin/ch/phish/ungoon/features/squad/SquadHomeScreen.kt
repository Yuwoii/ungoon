package ch.phish.ungoon.features.squad

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.data.squad.SquadMemberSummary
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.CardTone
import ch.phish.ungoon.ui.components.IconAction
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.LoggoutScaffold
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.ScreenTitle
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.withText

/** What K1's buttons do. */
class SquadHomeActions(
    val refresh: () -> Unit = {},
    val start: () -> Unit = {},
    val join: () -> Unit = {},
    val invite: () -> Unit = {},
    val checkIn: () -> Unit = {},
    val settings: () -> Unit = {},
    val member: (SquadMemberSummary) -> Unit = {},
    val removalSeen: () -> Unit = {},
    val weekCompleteSeen: (LocalDay) -> Unit = {},
)

/** What K1 shows, worked out from the app state (SquadHomeModel). */
data class SquadHomeView(
    val phase: HomePhase,
    val answered: Boolean = false,
    val weekComplete: LocalDay? = null,
    val isRefreshing: Boolean = false,
)

/**
 * K1 · Squad home: None, Forming, Active, WeekComplete, Removed, Offline, Error, Loading. Live: it reads on every
 * open and on pull to refresh (owner 2026-12-15).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SquadHomeContent(view: SquadHomeView, frame: SquadFrame, actions: SquadHomeActions) {
    val phase = view.phase
    val overview = (phase as? HomePhase.InSquad)?.overview
    val title = squadTitle(overview)
    LoggoutScaffold(
        title,
        helpAction(frame),
        leave = LeaveAction(stringResource(R.string.common_back), onClick = frame.onLeave),
        actions = {
            if (overview != null) {
                IconAction(R.drawable.ic_settings, stringResource(R.string.squad_squad_settings), actions.settings)
            }
        },
    ) { padding ->
        PullToRefreshBox(view.isRefreshing, actions.refresh, Modifier.fillMaxSize().padding(padding)) {
            Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), Alignment.TopCenter) {
                Column(
                    Modifier.widthIn(max = Spacing.contentWidth).fillMaxWidth().padding(Spacing.m),
                    Arrangement.spacedBy(Spacing.m),
                ) {
                    ScreenTitle(title)
                    HomeBody(view, actions)
                }
            }
        }
    }
}

@Composable
private fun ColumnScope.HomeBody(view: SquadHomeView, actions: SquadHomeActions) {
    when (val phase = view.phase) {
        HomePhase.Loading -> LoadingRow(stringResource(R.string.squad_loading_your_squad))
        HomePhase.None -> {
            Text(stringResource(R.string.squad_a_few_friends_one_small_weekly_ritual))
            PrimaryButton(stringResource(R.string.common_start_a_squad), actions.start)
            SecondaryButton(stringResource(R.string.common_join_with_a_code), actions.join)
        }
        HomePhase.Removed -> {
            Text(stringResource(R.string.squad_youre_no_longer_in_this_squad))
            PrimaryButton(stringResource(R.string.common_got_it), actions.removalSeen)
        }
        is HomePhase.Failed -> {
            val offline = phase.error == ch.phish.ungoon.data.squad.SquadError.Offline
            StatusBanner(
                BannerKind.Error,
                stringResource(if (offline) R.string.squad_youre_offline else R.string.squad_couldnt_load_your_squad),
            )
            PrimaryButton(stringResource(R.string.common_try_again), actions.refresh)
        }
        is HomePhase.InSquad -> {
            if (phase.isStale) {
                StatusBanner(BannerKind.Error, stringResource(R.string.squad_youre_offline_this_may_be_out_of))
            }
            if (phase.isActive) Active(phase.overview, view, actions) else Forming(phase.overview, view, actions)
        }
    }
}

@Composable
private fun Forming(overview: SquadOverview, view: SquadHomeView, actions: SquadHomeActions) {
    SectionLabel(stringResource(R.string.squad_of_at_least_people, overview.memberCount, MIN_ACTIVE))
    Members(overview, view, actions)
    LoggoutCard {
        Text(stringResource(R.string.squad_your_squad_starts_at_3))
        if (overview.membersNeeded > 0) {
            PrimaryButton(
                stringResource(R.string.squad_invite_more, overview.membersNeeded),
                actions.invite,
                Modifier.padding(top = Spacing.xs),
            )
        }
    }
}

@Composable
private fun Active(overview: SquadOverview, view: SquadHomeView, actions: SquadHomeActions) {
    val complete = view.weekComplete
    if (complete != null) {
        // SQ-7, no animation at all, so reduced motion has nothing to turn off.
        LoggoutCard(tone = CardTone.Green) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
                Icon(painterResource(R.drawable.ic_ok), null, Modifier.size(24.dp.withText()))
                Column {
                    Text(stringResource(R.string.squad_everyone_checked_in), style = LoggoutType.headline)
                    val weeks = overview.streakWeeks ?: 0
                    Text(pluralStringResource(R.plurals.squad_weeks_in_a_row, weeks, weeks))
                }
            }
            PrimaryButton(stringResource(R.string.squad_nice), { actions.weekCompleteSeen(complete) })
        }
    }
    if (!view.answered) {
        LoggoutCard(onClick = actions.checkIn) {
            Row(Modifier.heightIn(min = Spacing.touch), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    stringResource(R.string.squad_do_your_weekly_check_in),
                    Modifier.weight(1f),
                    style = LoggoutType.headline,
                )
                Icon(painterResource(R.drawable.ic_chevron), null, tint = LoggoutTheme.colors.textSecondary)
            }
        }
    }
    val people = pluralStringResource(R.plurals.squad_n_people, overview.memberCount, overview.memberCount)
    val weeks = overview.streakWeeks ?: 0
    SectionLabel("$people · ${pluralStringResource(R.plurals.squad_squad_streak_weeks, weeks, weeks)}")
    Members(overview, view, actions)
    SecondaryButton(stringResource(R.string.squad_invite), actions.invite)
}

@Composable
private fun Members(overview: SquadOverview, view: SquadHomeView, actions: SquadHomeActions) {
    CardList(memberRows(overview, view.answered).map { row -> { MemberRowView(row, actions.member) } })
}

/** One K1 row: state as a symbol plus words, never colour alone; one TalkBack element with the full sentence. */
@Composable
fun MemberRowView(row: MemberRow, onOpen: (SquadMemberSummary) -> Unit) {
    val spoken = rowSpoken(row)
    val hint = stringResource(R.string.squad_opens_cheer_report_and_block)
    val tap = if (row.member.isMe) {
        Modifier.clearAndSetSemantics { contentDescription = spoken }
    } else {
        Modifier
            .clickable(role = Role.Button) { onOpen(row.member) }
            .clearAndSetSemantics {
                contentDescription = spoken
                role = Role.Button
                onClick(hint) { onOpen(row.member); true }
            }
    }
    val colors = LoggoutTheme.colors
    Column(
        tap.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = Spacing.m, vertical = Spacing.s),
        Arrangement.spacedBy(Spacing.xxs),
    ) {
        Text(rowName(row), style = LoggoutType.headline)
        val detail = rowDetail(row)
        if (detail != null) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.xs), verticalAlignment = Alignment.CenterVertically) {
                val icon = if (row.member.checkedIn == true) R.drawable.ic_ok else R.drawable.ic_unselected
                Icon(painterResource(icon), null, Modifier.size(18.dp.withText()), colors.textSecondary)
                Text(detail, color = colors.textSecondary, style = LoggoutType.subhead)
            }
        }
        if (row.member.needsEncouragement) {
            Text(
                stringResource(R.string.squad_could_use_some_encouragement_this_week),
                color = colors.textSecondary,
                style = LoggoutType.footnote,
            )
        }
    }
}

private const val MIN_ACTIVE = ch.phish.ungoon.core.squads.SquadLimits.MIN_ACTIVE_MEMBERS
