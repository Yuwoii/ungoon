package ch.phish.ungoon.features.settings

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.blocking.api.SettingsScreen
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.StatusBanner

/**
 * Opens an Android settings page the blocking adapter knows. When the phone has no such page (or it refuses), the
 * screen says where to look instead of pretending it opened (`android_settings_not_opened`).
 */
internal class SystemSettings(private val core: AppCore, private val context: Context) {
    var missing by mutableStateOf<SettingsScreen?>(null)
        private set

    /** A page opened and the person has not come back yet: read the permissions again on return. */
    var isAway = false
        private set

    /** On resume: true once after each visit to a settings page. */
    fun cameBack(): Boolean = isAway.also { isAway = false }

    fun open(screen: SettingsScreen) {
        val intent = core.services.blocking.settingsIntent(screen)
        val opened = intent != null &&
            runCatching { context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }.isSuccess
        missing = if (opened) null else screen
        isAway = opened
    }
}

@Composable
internal fun rememberSystemSettings(core: AppCore): SystemSettings {
    val context = LocalContext.current
    return remember(core, context) { SystemSettings(core, context) }
}

/** The name to search for in the settings when a page did not open. */
@Composable
internal fun SettingsScreen.searchWord(): String = when (this) {
    SettingsScreen.USAGE_ACCESS -> stringResource(R.string.android_usage_title)
    SettingsScreen.OVERLAY -> stringResource(R.string.android_overlay_title)
    SettingsScreen.NOTIFICATIONS -> stringResource(R.string.settings_notifications)
    SettingsScreen.APP_INFO, SettingsScreen.BATTERY -> stringResource(R.string.app_name)
}

@Composable
internal fun NotOpenedBanner(settings: SystemSettings) {
    val screen = settings.missing ?: return
    StatusBanner(BannerKind.Warning, stringResource(R.string.android_settings_not_opened, screen.searchWord()))
}
