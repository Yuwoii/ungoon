package ch.phish.ungoon.features.settings

import androidx.activity.compose.BackHandler
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.blocking.api.SettingsScreen
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.state.TakeoverPhase
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.launch

/** The first permission that is off, in the order onboarding asks for them. Null: both are on (or unknown). */
internal fun BlockingPermissions.firstMissing(): SettingsScreen? = when {
    usageAccess == false -> SettingsScreen.USAGE_ACCESS
    overlay == false -> SettingsScreen.OVERLAY
    else -> null
}

/**
 * T6 · Access lost, the takeover (map-ios 5: settings owns it). "Turn back on" opens the page of the permission that
 * is off; coming back reads the permissions again. "Not now" only closes the takeover: Home keeps its banner.
 */
@Composable
internal fun AccessLostScreen(context: FeatureContext) {
    val core = context.core
    val nav = context.nav
    val scope = rememberCoroutineScope()
    val access by core.access.state.collectAsStateWithLifecycle()
    val people by core.people.collectAsStateWithLifecycle()
    val stored by core.stored.collectAsStateWithLifecycle()
    val settings = rememberSystemSettings(core)
    // Only after a visit to the Android settings: reading the permissions settles for a while, and the person should
    // not see "Putting your shields back…" each time the screen merely comes back.
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { if (settings.cameBack()) scope.launch { core.access.confirmPermissions() } }
    val app = stringResource(R.string.app_name)
    fun close() {
        core.access.dismissTakeover()
        if (!nav.popBackStack()) nav.navigate(Home) { popUpTo(0) }
    }

    // No close button (T6), but Back must not leave the takeover owed: it is "Not now" (or "Go to Home" once
    // restored). While the shields are being put back it does nothing, so the answer is not lost.
    BackHandler { if (access.takeover != TakeoverPhase.RESTORING) close() }
    LoggoutScreen(
        stringResource(R.string.settings_protection_is_off),
        help = helpButton { nav.navigate(GetHelp()) },
        focusTitle = true, // T6: TalkBack starts on the title
    ) {
        when (access.takeover) {
            TakeoverPhase.RESTORING -> LoadingRow(stringResource(R.string.settings_putting_your_shields_back))
            TakeoverPhase.RESTORED -> {
                val modules = (stored as? StoredState.Ready)?.snapshot?.modules.orEmpty()
                val count = modules.count { core.access.protection(it) == ProtectionStatus.PROTECTED }
                val partner = people.partnerName
                StatusBanner(
                    BannerKind.Success, stringResource(R.string.settings_protection_is_back_on),
                    // "was told" only when a report really went out: a short switch-off is not reported.
                    message = if (partner != null && access.isPartnerTold) {
                        pluralStringResource(R.plurals.settings_modules_protected_was_told, count, count, partner)
                    } else {
                        pluralStringResource(R.plurals.settings_modules_protected, count, count)
                    },
                )
                PrimaryButton(stringResource(R.string.common_go_to_home), ::close)
            }
            // REVOKED, or opened after the takeover was dismissed elsewhere: the same honest words.
            else -> {
                val partner = people.partnerName
                Text(
                    when {
                        partner == null -> stringResource(R.string.settings_access_lost, app)
                        access.isPartnerTold -> stringResource(R.string.settings_access_lost_partner_told, app, partner)
                        // Before the second check nobody was told and the streaks still run: say what will happen.
                        else -> stringResource(R.string.settings_android_access_lost_partner_not_yet, app, partner)
                    },
                    style = LoggoutType.body,
                )
                val missing = access.permissions.firstMissing()
                missing?.let {
                    Text(
                        // Only which one: the sentence above already says that nothing is blocked (Gate 2).
                        stringResource(if (it == SettingsScreen.USAGE_ACCESS) R.string.settings_android_usage_is_off else R.string.settings_android_overlay_is_off),
                        color = LoggoutTheme.colors.textSecondary,
                    )
                }
                NotOpenedBanner(settings)
                PrimaryButton(
                    stringResource(R.string.common_turn_back_on),
                    {
                        if (missing == null) {
                            // Both look on again (or are not read yet): check now instead of opening a page.
                            scope.launch { core.access.confirmPermissions() }
                        } else {
                            settings.open(missing)
                        }
                    },
                )
                QuietButton(stringResource(R.string.common_not_now), ::close)
            }
        }
    }
}
