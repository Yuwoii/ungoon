package ch.phish.ungoon.features.partner

import android.content.Context
import android.content.Intent
import android.provider.Settings
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.data.partner.FriendSummary
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.NotificationPermission
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.UiAction
import kotlinx.coroutines.launch

/** P1 · Partner hub: "My partner", "I'm partner for", Squad. Every word from the state layer; nothing decided here. */
@Composable
internal fun PartnerHubScreen(core: AppCore, nav: NavController) {
    val context = LocalContext.current
    val people by core.people.collectAsStateWithLifecycle()
    val lists by core.requests.state.collectAsStateWithLifecycle()
    val squad by core.squads.state.collectAsStateWithLifecycle()
    val permission by core.notifications.permission.collectAsStateWithLifecycle()
    // My own requests live in the stored state: read again when it changes.
    core.stored.collectAsStateWithLifecycle().value
    var isLoading by remember { mutableStateOf(false) }
    // Saved by id, so the open P10 sheet comes back after a rotation (FriendSummary is not saveable).
    var askBackId by rememberSaveable { mutableStateOf<String?>(null) }
    val askBackFriend = people.friends.firstOrNull { it.id.toString() == askBackId }
    var askBackError by rememberSaveable { mutableStateOf<String?>(null) }
    var isAskingBack by remember { mutableStateOf(false) }

    // As the iPhone's `PartnerHubStore.refresh`: who is there, the notification permission, then the requests.
    suspend fun refresh() {
        isLoading = true
        core.partners.refresh()
        core.notifications.permissionMayHaveChanged()
        core.requests.refresh()
        isLoading = false
    }
    LaunchedEffect(Unit) { refresh() }
    // Always: friends' names, alert counts and my own invite code. iOS shields the whole app from the root view.
    PrivateScreen()

    fun askBack(friend: FriendSummary) {
        isAskingBack = true
        core.services.scope.launch {
            askBackError = core.askBackAndRecheck(friend.id)?.let(context::partnerErrorText)
            isAskingBack = false
        }
    }

    RefreshingScreen(stringResource(R.string.common_partner), helpAction(nav), ::refresh) {
        if (isLoading && !people.isKnown) LoadingRow(stringResource(R.string.partner_loading))
        if (people.friends.isNotEmpty() && permission == NotificationPermission.DENIED) {
            StatusBanner(
                BannerKind.Error,
                stringResource(R.string.common_notifications_are_off),
                message = stringResource(R.string.partner_unlock_requests_and_alerts_wont_reach_you),
                action = UiAction(stringResource(R.string.partner_open_settings)) { context.openNotificationSettings() },
            )
        }
        val syncError = people.syncError
        if (!people.isKnown && syncError != null) {
            StatusBanner(BannerKind.Error, context.partnerErrorText(syncError))
        }
        if (core.requests.isShown) {
            val open = lists.toAnswer + core.requests.myUnlocks.size + core.requests.myWeakenings.size +
                (if (lists.outgoingBack != null) 1 else 0)
            RequestsRow(open) { nav.navigate(Requests) }
        }
        MyPartnerSection(
            HubState(people, lists, core.consent.showsKinds),
            isAskingBack = isAskingBack,
            askBackError = askBackError,
            actions = HubActions(
                invite = { nav.navigate(InvitePartner) },
                enterCode = { nav.navigate(AcceptInvite) },
                shareAgain = { invite -> context.shareText(context.inviteMessage(invite, people.account?.displayName)) },
                // As on the iPhone: a failure is not shown, the read that follows says what is true.
                cancelInvite = {
                    core.services.scope.launch {
                        core.partners.cancelInvite()
                        core.partners.refresh()
                    }
                },
                askBack = { askBackId = it.id.toString() },
                cancelAskBack = {
                    isAskingBack = true
                    core.services.scope.launch {
                        askBackError = core.requests.cancelPartnerBack().errorOrNull?.let(context::partnerErrorText)
                        isAskingBack = false
                    }
                },
                openFriend = { nav.navigate(FriendOverview(it.id.toString())) },
                unpair = { nav.navigate(Unpair(MINE)) },
            ),
        )
        SquadSection(squad, nav)
    }

    askBackFriend?.let { friend ->
        KindsAskSheet(core, friend.displayName, onDismiss = { askBackId = null }) {
            askBackId = null
            askBack(friend)
        }
    }
}

/**
 * "Ask back" (PA-7). When the server says we are mutual already or I have a partner of my own, the hub is stale:
 * read who is there again, as iOS `PartnerStores` does (`app.refreshPartner()`), so the button goes away.
 */
internal suspend fun AppCore.askBackAndRecheck(friend: java.util.UUID): PartnerError? {
    val failed = requests.askPartnerBack(friend).errorOrNull
    if (failed == PartnerError.AlreadyMutual || failed == PartnerError.OwnPartnerExists) partners.refresh()
    return failed
}

/** The pairing id of my own partner in [Unpair]: there is only one. */
internal const val MINE = "mine"

internal fun Context.openNotificationSettings() {
    val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    try {
        startActivity(intent)
    } catch (_: android.content.ActivityNotFoundException) {
        // No settings page on this phone: the banner stays and says what to do.
    }
}

@Composable
private fun RequestsRow(open: Int, onClick: () -> Unit) {
    val title = if (open > 0) {
        stringResource(R.string.partner_requests_n, open)
    } else {
        stringResource(R.string.partner_requests)
    }
    CardList(listOf { SettingRow(title, onClick = onClick) })
}
