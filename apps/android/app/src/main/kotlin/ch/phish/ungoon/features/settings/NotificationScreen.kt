package ch.phish.ungoon.features.settings

import android.Manifest
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.blocking.api.SettingsScreen
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.state.NotificationPermission
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.SwitchRow
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.launch

/**
 * T4 · Notifications: the permission and the discreet switch. Discreet (or a partner who may not see kinds) means
 * texts name no module; the preview line shows which version this phone gets (PR-5).
 */
@Composable
internal fun NotificationScreen(context: FeatureContext) {
    val core = context.core
    val nav = context.nav
    val scope = rememberCoroutineScope()
    val permission by core.notifications.permission.collectAsStateWithLifecycle()
    val stored by core.stored.collectAsStateWithLifecycle()
    val settings = rememberSystemSettings(core)
    // Read again after the Android settings or the system question, which both leave this screen for a moment.
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { scope.launch { core.notifications.permissionMayHaveChanged() } }
    LaunchedEffect(Unit) { core.notifications.permissionMayHaveChanged() }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        scope.launch { core.notifications.permissionMayHaveChanged() }
    }
    val isDiscreet = (stored as? StoredState.Ready)?.snapshot?.discreetNotifications == true

    val leave = LeaveAction(stringResource(R.string.common_back)) { nav.popBackStack() }
    LoggoutScreen(stringResource(R.string.settings_notifications), help = helpButton { nav.navigate(GetHelp()) }, leave = leave) {
        when (permission) {
            NotificationPermission.DENIED -> StatusBanner(
                BannerKind.Warning, stringResource(R.string.common_notifications_are_off),
                message = stringResource(R.string.settings_partner_answers_and_alerts_wont_reach_you),
                action = UiAction(stringResource(R.string.settings_open_android_settings)) { settings.open(SettingsScreen.NOTIFICATIONS) },
            )
            NotificationPermission.NOT_ASKED -> StatusBanner(
                BannerKind.Info, stringResource(R.string.settings_notifications_havent_been_turned_on_yet),
                message = stringResource(R.string.android_notifications_why),
                action = UiAction(stringResource(R.string.settings_turn_on)) {
                    // Below Android 13 there is no question to ask: the switch lives in the settings only.
                    if (Build.VERSION.SDK_INT >= 33) ask.launch(Manifest.permission.POST_NOTIFICATIONS) else settings.open(SettingsScreen.NOTIFICATIONS)
                },
            )
            NotificationPermission.ALLOWED -> CardList(
                listOf { SettingRow(stringResource(R.string.settings_notifications), value = stringResource(R.string.settings_allowed)) },
            )
            null -> Unit
        }
        NotOpenedBanner(settings)
        CardList(
            listOf {
                SwitchRow(
                    stringResource(R.string.settings_discreet), isDiscreet,
                    { on -> core.services.scope.launch { core.notifications.setDiscreet(on) } },
                )
            },
        )
        val name = stringResource(R.string.settings_sam)
        val preview = if (isDiscreet || !core.consent.showsKinds) {
            stringResource(R.string.settings_preview_asks_to_unlock_a_module_for, name)
        } else {
            stringResource(R.string.settings_preview_asks_to_unlock_gaming_for_15, name)
        }
        Text(preview, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
    }
}
