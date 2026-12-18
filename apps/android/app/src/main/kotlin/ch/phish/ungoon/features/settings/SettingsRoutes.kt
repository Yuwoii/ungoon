package ch.phish.ungoon.features.settings

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.PlaceholderScreen
import kotlinx.serialization.Serializable

/** T1, the third tab. */
@Serializable
data object SettingsHome

/** T2. */
@Serializable
data object Account

/** T4. */
@Serializable
data object NotificationSettings

/** T5. */
@Serializable
data object ProtectionStatusInfo

/** T6: no close button, but "Not now" and "Get help". */
@Serializable
data object AccessLost

/** T7. */
@Serializable
data object PrivacyInfo

/**
 * Settings (map-ios 3.7).
 * Inside a screen: `it.toRoute<…>()` gives the arguments, [context] the rest.
 */
@Suppress("UNUSED_PARAMETER") // until the first real screen
fun NavGraphBuilder.settingsRoutes(context: FeatureContext) {
    composable<SettingsHome> { PlaceholderScreen() }
    composable<Account> { PlaceholderScreen() }
    composable<NotificationSettings> { PlaceholderScreen() }
    composable<ProtectionStatusInfo> { PlaceholderScreen() }
    composable<AccessLost> { PlaceholderScreen() }
    composable<PrivacyInfo> { PlaceholderScreen() }
}
