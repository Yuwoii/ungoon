package ch.phish.ungoon.features.partner

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.PlaceholderScreen
import kotlinx.serialization.Serializable

/** P1, the second tab. */
@Serializable
data object PartnerHub

/** P2. */
@Serializable
data object SignIn

/** P3. */
@Serializable
data object InvitePartner

/** P4. The code is typed or pasted there, never handed over. */
@Serializable
data object AcceptInvite

/** P5. */
@Serializable
data class FriendOverview(val pairingId: String)

/** P6. Also the target of a push. */
@Serializable
data class AnswerRequest(val requestId: String)

/** P7. */
@Serializable
data class FriendAlerts(val pairingId: String)

/** P8. */
@Serializable
data class Unpair(val pairingId: String)

/** P9. */
@Serializable
data object Requests

/**
 * Partner and friends (map-ios 3.5).
 * Inside a screen: `it.toRoute<…>()` gives the arguments, [context] the rest.
 */
@Suppress("UNUSED_PARAMETER") // until the first real screen
fun NavGraphBuilder.partnerRoutes(context: FeatureContext) {
    composable<PartnerHub> { PlaceholderScreen() }
    composable<SignIn> { PlaceholderScreen() }
    composable<InvitePartner> { PlaceholderScreen() }
    composable<AcceptInvite> { PlaceholderScreen() }
    composable<FriendOverview> { PlaceholderScreen() }
    composable<AnswerRequest> { PlaceholderScreen() }
    composable<FriendAlerts> { PlaceholderScreen() }
    composable<Unpair> { PlaceholderScreen() }
    composable<Requests> { PlaceholderScreen() }
}
