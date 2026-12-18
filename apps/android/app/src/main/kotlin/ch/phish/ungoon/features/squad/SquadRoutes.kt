package ch.phish.ungoon.features.squad

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.PlaceholderScreen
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
 * The squad (map-ios 3.6).
 * Inside a screen: `it.toRoute<…>()` gives the arguments, [context] the rest.
 */
@Suppress("UNUSED_PARAMETER") // until the first real screen
fun NavGraphBuilder.squadRoutes(context: FeatureContext) {
    composable<SquadHome> { PlaceholderScreen() }
    composable<StartSquad> { PlaceholderScreen() }
    composable<JoinSquad> { PlaceholderScreen() }
    composable<InviteToSquad> { PlaceholderScreen() }
    composable<WeeklyCheckIn> { PlaceholderScreen() }
    composable<SquadSettings> { PlaceholderScreen() }
}
