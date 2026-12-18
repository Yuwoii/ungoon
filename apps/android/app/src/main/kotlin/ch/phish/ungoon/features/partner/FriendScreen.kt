package ch.phish.ungoon.features.partner

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.data.partner.FriendOverview
import ch.phish.ungoon.data.partner.FriendSharing
import ch.phish.ungoon.data.partner.FriendSummary
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.DestructiveButton
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.LoggoutDialog
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.ProtectionLabel
import ch.phish.ungoon.ui.components.ProtectionLook
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutTheme
import java.time.Duration
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.launch

/** P5 variants (wireframes): which one follows from the overview and the time. */
internal enum class FriendVariant { LOADED, STALE, OVERALL_ONLY, EMPTY }

internal fun FriendOverview.variant(now: Instant): FriendVariant {
    val shared = sharing
    return when {
        shared is FriendSharing.OverallOnly -> FriendVariant.OVERALL_ONLY
        isStale(now) -> FriendVariant.STALE
        shared is FriendSharing.PerModule && shared.modules.none { it.isEnabled } -> FriendVariant.EMPTY
        else -> FriendVariant.LOADED
    }
}

/** TA-3: silent for longer than the alert threshold. */
internal fun FriendOverview.isStale(now: Instant): Boolean =
    lastCheckIn?.let { Duration.between(it, now) > Duration.ofHours(thresholdHours.toLong()) } == true

/** P5 · Friend overview: only names, kinds, levels, states, counts and times (PA-4). */
@Composable
internal fun FriendScreen(core: AppCore, nav: NavController, friendId: UUID?) {
    PrivateScreen() // a friend's kinds, levels and lock dates
    val context = LocalContext.current
    val resources = LocalResources.current
    val people by core.people.collectAsStateWithLifecycle()
    val lists by core.requests.state.collectAsStateWithLifecycle()
    val friend = people.friends.firstOrNull { it.id == friendId }
    var overview by remember { mutableStateOf<FriendOverview?>(null) }
    var loadError by remember { mutableStateOf<PartnerError?>(null) }
    // The open sheet, the open question and what went wrong outlive a rotation; "working" never does.
    var askingKinds by rememberSaveable { mutableStateOf(false) }
    var askBackError by rememberSaveable { mutableStateOf<String?>(null) }
    var confirmStop by rememberSaveable { mutableStateOf(false) }
    var isStopping by remember { mutableStateOf(false) }
    var stopError by rememberSaveable { mutableStateOf<String?>(null) }

    // A failed read keeps the last overview (P5 offline) and says why above it.
    suspend fun load() {
        if (friendId == null) return
        val outcome = core.requests.overview(friendId)
        overview = outcome.valueOrNull ?: overview
        loadError = outcome.errorOrNull
    }
    LaunchedEffect(friendId) { load() }
    // The friend ended it, or I did on another phone: nothing left to show.
    if (friend == null) {
        LaunchedEffect(people.isKnown) { if (people.isKnown) nav.popIfAt<ch.phish.ungoon.features.partner.FriendOverview>() }
        LoggoutScreen(stringResource(R.string.common_partner), helpAction(nav), leave = backAction(nav)) {
            LoadingRow(stringResource(R.string.partner_loading))
        }
        return
    }

    RefreshingScreen(friend.displayName, helpAction(nav), ::load, backAction(nav)) {
        val shown = overview
        val error = loadError
        if (error != null) StatusBanner(BannerKind.Error, context.partnerErrorText(error))
        if (shown == null) {
            if (error == null) LoadingRow(stringResource(R.string.partner_loading))
        } else {
            Overview(shown, core.device.now(), friend)
            AskBack(core, friend, lists.outgoingBack?.takeIf { it.displayName == friend.displayName }, askBackError) {
                askingKinds = true
            }
            shown.openRequest?.let { request ->
                CardList(listOf { SettingRow(context.requestLine(request), onClick = { nav.navigate(AnswerRequest(request.id.toString())) }) })
            }
            CardList(listOf { SettingRow(stringResource(R.string.partner_alerts), onClick = { nav.navigate(FriendAlerts(friend.id.toString())) }) })
            LoggoutCard {
                Text(
                    stringResource(
                        R.string.partner_30_days_requests_approved_denied, shown.counts30Days.requests.toString(),
                        shown.counts30Days.approvals.toString(), shown.counts30Days.denials.toString(),
                    ),
                )
                Text(stringResource(R.string.partner_hard_moments, shown.hardMoments30Days.toString()))
            }
        }
        SecondaryButton(stringResource(R.string.common_message_x, friend.displayName), {
            context.shareText(resources.getString(R.string.partner_hey_how_are_you_doing))
        })
        stopError?.let { StatusBanner(BannerKind.Error, it) }
        QuietButton(stringResource(R.string.common_report_a_problem), { stopError = context.reportFriend(friend.id) })
        DestructiveButton(
            stringResource(R.string.partner_stop_being_s_partner, friend.displayName), { confirmStop = true },
            enabled = !isStopping,
        )
    }

    if (askingKinds) {
        KindsAskSheet(core, friend.displayName, onDismiss = { askingKinds = false }) {
            askingKinds = false
            core.services.scope.launch {
                askBackError = core.askBackAndRecheck(friend.id)?.let(context::partnerErrorText)
            }
        }
    }
    if (confirmStop) {
        LoggoutDialog(
            stringResource(R.string.partner_stop_being_s_partner, friend.displayName),
            stringResource(R.string.partner_will_be_told_you_wont_get_their, friend.displayName),
            confirm = UiAction(stringResource(R.string.partner_unpair)) {
                confirmStop = false
                isStopping = true
                core.services.scope.launch {
                    val failed = core.partners.stopSupporting(friend.id).errorOrNull
                    isStopping = false
                    // On success the friend leaves the list and this screen says so; Back leads to P1.
                    if (failed != null) stopError = context.partnerErrorText(failed) else nav.popIfAt<ch.phish.ungoon.features.partner.FriendOverview>()
                }
            },
            dismiss = UiAction(stringResource(R.string.common_cancel)) { confirmStop = false },
            destructive = true,
        )
    }
}

@Composable
private fun ColumnScope.Overview(overview: FriendOverview, now: Instant, friend: FriendSummary) {
    val context = LocalContext.current
    val variant = overview.variant(now)
    val muted = LoggoutTheme.colors.textSecondary
    if (variant == FriendVariant.STALE) {
        val hours = overview.lastCheckIn?.let { Duration.between(it, now).toHours() } ?: 0
        StatusBanner(
            BannerKind.Warning,
            stringResource(R.string.partner_no_check_in_for_h, hours.toString()),
            message = stringResource(R.string.partner_the_phone_may_be_off_or_offline),
        )
    }
    LoggoutCard {
        Text(
            overview.lastCheckIn?.let { stringResource(R.string.common_last_check_in, context.ago(it, now)) }
                ?: stringResource(R.string.common_no_check_in_yet),
        )
        // TA-3: no alert is sent while no module is on, so the line would promise one that never comes.
        if (overview.hasModulesOn) {
            Text(stringResource(R.string.common_youre_alerted_if_theres_no_check_in, overview.thresholdHours.toString()), color = muted)
        }
    }
    when (val sharing = overview.sharing) {
        is FriendSharing.OverallOnly -> LoggoutCard {
            ProtectionLabel(
                if (sharing.isProtected) ProtectionLook.Protected else ProtectionLook.NotProtected,
                stringResource(if (sharing.isProtected) R.string.common_protected else R.string.common_not_protected),
            )
            Text(pluralStringResource(R.plurals.partner_modules_on_best_streak_d, sharing.modulesOn, sharing.modulesOn, sharing.bestStreak.toString()))
            Text(stringResource(R.string.partner_shares_only_an_overall_state, friend.displayName), color = muted)
        }
        is FriendSharing.PerModule -> if (variant == FriendVariant.EMPTY) {
            LoggoutCard { Text(stringResource(R.string.common_hasnt_turned_on_any_modules_yet, friend.displayName)) }
        } else {
            FriendModules(sharing, isStale = variant == FriendVariant.STALE)
        }
    }
}

/** Opens the mail app with opaque ids only (App Review 1.2); nothing goes to our server. Null = it opened. */
internal fun Context.reportFriend(friend: UUID): String? {
    val uri = Uri.Builder().scheme("mailto").opaquePart(CONTACT).build()
    val intent = Intent(Intent.ACTION_SENDTO, uri)
        .putExtra(Intent.EXTRA_EMAIL, arrayOf(CONTACT))
        .putExtra(Intent.EXTRA_SUBJECT, getString(R.string.partner_partner_report))
        .putExtra(Intent.EXTRA_TEXT, "member: $friend")
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    return runCatching { startActivity(intent) }.fold({ null }, { getString(R.string.squad_couldnt_open_a_mail_app_write_to, CONTACT) })
}

/** The same public address as the iPhone app's `AppBrand.contactEmail`. */
private const val CONTACT = "support@loggout.com"

@Composable
private fun ColumnScope.AskBack(
    core: AppCore,
    friend: FriendSummary,
    asked: ch.phish.ungoon.data.partner.PartnerBackRequest?,
    error: String?,
    onAsk: () -> Unit,
) {
    val context = LocalContext.current
    if (asked != null) {
        Text(
            stringResource(R.string.partner_waiting_for_ends, asked.displayName, context.dayTime(asked.expiresAt)),
            color = LoggoutTheme.colors.textSecondary,
        )
    } else if (core.requests.offersPartnerBack(friend)) {
        SecondaryButton(stringResource(R.string.partner_ask_to_be_my_partner_too, friend.displayName), onAsk)
    }
    if (error != null) StatusBanner(BannerKind.Error, error)
}
