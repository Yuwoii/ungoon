package ch.phish.ungoon.features.settings

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import ch.phish.ungoon.features.FeatureContext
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

/** T7 · Licence texts. */
@Serializable
data object Licences

/**
 * Settings (map-ios 3.7).
 * Inside a screen: `it.toRoute<…>()` gives the arguments, [context] the rest.
 */
fun NavGraphBuilder.settingsRoutes(context: FeatureContext) {
    composable<SettingsHome> { SettingsHomeScreen(context) }
    composable<Account> { AccountScreen(context) }
    composable<NotificationSettings> { NotificationScreen(context) }
    composable<ProtectionStatusInfo> { ProtectionScreen(context) }
    composable<AccessLost> { AccessLostScreen(context) }
    composable<PrivacyInfo> { PrivacyScreen(context) }
    composable<Licences> { LicencesScreen(context) }
}
