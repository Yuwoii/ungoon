package ch.phish.ungoon.features.settings

import android.content.Context
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.BuildConfig
import ch.phish.ungoon.R
import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.blocking.BlockingNotice
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.features.help.MyWhy
import ch.phish.ungoon.features.squad.SquadHome
import ch.phish.ungoon.state.NotificationPermission
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.GetHelpAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType

/** T1 · Settings home, the third tab. */
@Composable
internal fun SettingsHomeScreen(context: FeatureContext) {
    val core = context.core
    val nav = context.nav
    val people by core.people.collectAsStateWithLifecycle()
    val permission by core.notifications.permission.collectAsStateWithLifecycle()
    val access by core.access.state.collectAsStateWithLifecycle()
    val squad by core.squads.state.collectAsStateWithLifecycle()
    LaunchedEffect(Unit) { core.notifications.permissionMayHaveChanged() }

    val account = people.account?.let { it.displayName?.takeIf(String::isNotBlank) ?: stringResource(R.string.settings_signed_in) }
        ?: stringResource(R.string.settings_not_signed_in)
    val notifications = when (permission) {
        NotificationPermission.ALLOWED -> stringResource(R.string.common_on)
        NotificationPermission.DENIED -> stringResource(R.string.common_off)
        NotificationPermission.NOT_ASKED -> stringResource(R.string.settings_not_asked)
        null -> null
    }
    val protection = when {
        access.authorization == null -> null
        access.authorization != BlockingAuthorization.APPROVED -> stringResource(R.string.common_off)
        access.lastCheck == null -> stringResource(R.string.settings_not_checked)
        access.lastCheck?.after?.isHealthy == true && access.notice.isQuiet -> stringResource(R.string.common_ok)
        else -> stringResource(R.string.settings_problem)
    }
    val owner = squad.overview?.ownerName
    val squadValue = when (squad.isIn) {
        true -> owner?.let { stringResource(R.string.squad_s_squad, it) }
        false -> stringResource(R.string.squad_start_or_join)
        null -> null
    }
    LoggoutScreen(stringResource(R.string.common_settings), help = helpButton { nav.navigate(GetHelp()) }) {
        CardList(
            listOf(
                { SettingRow(stringResource(R.string.settings_account), value = account, onClick = { nav.navigate(Account) }) },
                {
                    SettingRow(
                        stringResource(R.string.settings_notifications), value = notifications,
                        onClick = { nav.navigate(NotificationSettings) },
                    )
                },
                {
                    SettingRow(
                        stringResource(R.string.settings_protection_status), value = protection,
                        onClick = { nav.navigate(ProtectionStatusInfo) },
                    )
                },
                { SettingRow(stringResource(R.string.common_your_why), onClick = { nav.navigate(MyWhy) }) },
            ),
        )
        val squadSpoken = if (squad.isIn == false) stringResource(R.string.squad_squad_start_or_join) else null
        CardList(
            listOf {
                SettingRow(
                    stringResource(R.string.common_squad),
                    if (squadSpoken != null) Modifier.semantics { contentDescription = squadSpoken } else Modifier,
                    value = squadValue,
                    onClick = { nav.navigate(SquadHome) },
                )
            },
        )
        CardList(listOf { SettingRow(stringResource(R.string.settings_privacy_and_about), onClick = { nav.navigate(PrivacyInfo) }) })
        val android = LocalContext.current
        Text(android.versionLine(), color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
        // The package name helps testers tell builds apart; release builds leave it out.
        if (BuildConfig.DEBUG) Text(android.packageName, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
    }
}

/** "Loggout 0.1 (1)", from the build itself: no package query needed. */
private fun Context.versionLine(): String =
    "${getString(R.string.app_name)} ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})"

/** "Get help" with the words TalkBack reads everywhere. */
@Composable
internal fun helpButton(onClick: () -> Unit): GetHelpAction {
    val label = stringResource(R.string.common_get_help)
    val spoken = stringResource(R.string.common_x_x_2, label, stringResource(R.string.common_tools_for_a_strong_urge_your_partner))
    return GetHelpAction(label, spoken, onClick)
}

/** Notices that do not take anything away from the blocking. */
internal val BlockingNotice.isQuiet: Boolean
    get() = this == BlockingNotice.NONE || this == BlockingNotice.KEEP_LAST || this == BlockingNotice.REPAIRED_AFTER_FORCE_STOP
