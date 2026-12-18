package ch.phish.ungoon.features.squad

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import ch.phish.ungoon.features.FeatureContext
import kotlinx.serialization.Serializable

/** K1. */
@Serializable
data object SquadHome

/** K2. */
@Serializable
data object StartSquad

/** P4-Squad. */
@Serializable
data object JoinSquad

/** K3. */
@Serializable
data object InviteToSquad

/** K4. */
@Serializable
data object WeeklyCheckIn

/** K6. */
@Serializable
data object SquadSettings

/**
 * The squad (map-ios 3.6). K5 is a sheet of K1 and has no destination. The screens are in `SquadScreens.kt`; what
 * they share across destinations is in [SquadSession].
 */
fun NavGraphBuilder.squadRoutes(context: FeatureContext) {
    composable<SquadHome> { SquadHomeRoute(context) }
    composable<StartSquad> { StartSquadRoute(context) }
    composable<JoinSquad> { JoinSquadRoute(context) }
    composable<InviteToSquad> { InviteRoute(context) }
    composable<WeeklyCheckIn> { CheckInRoute(context) }
    composable<SquadSettings> { SquadSettingsRoute(context) }
}
