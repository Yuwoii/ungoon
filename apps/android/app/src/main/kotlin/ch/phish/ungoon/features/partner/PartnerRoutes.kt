package ch.phish.ungoon.features.partner

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import ch.phish.ungoon.features.FeatureContext
import androidx.navigation.toRoute
import kotlinx.serialization.Serializable
import java.util.UUID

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

/** P5. [pairingId]: the friend's id. */
@Serializable
data class FriendOverview(val pairingId: String)

/** P6. Also the target of a push. */
@Serializable
data class AnswerRequest(val requestId: String)

/** P7. [pairingId]: the friend's id. */
@Serializable
data class FriendAlerts(val pairingId: String)

/** P8. My own partner: there is only one, so [pairingId] is not read. */
@Serializable
data class Unpair(val pairingId: String)

/** P9. */
@Serializable
data object Requests

/**
 * Partner and friends (map-ios 3.5).
 * Inside a screen: `it.toRoute<…>()` gives the arguments, [context] the rest.
 */
fun NavGraphBuilder.partnerRoutes(context: FeatureContext) {
    val core = context.core
    val nav = context.nav
    composable<PartnerHub> { PartnerHubScreen(core, nav) }
    composable<SignIn> { SignInScreen(core, nav) }
    composable<InvitePartner> { InviteScreen(core, nav) }
    composable<AcceptInvite> { AcceptScreen(core, nav) }
    composable<FriendOverview> { FriendScreen(core, nav, uuidOf(it.toRoute<FriendOverview>().pairingId)) }
    composable<AnswerRequest> { AnswerScreen(core, nav, uuidOf(it.toRoute<AnswerRequest>().requestId)) }
    composable<FriendAlerts> { AlertsScreen(core, nav, uuidOf(it.toRoute<FriendAlerts>().pairingId)) }
    composable<Unpair> { UnpairScreen(core, nav) }
    composable<Requests> { RequestsScreen(core, nav) }
}

/** An id as it travels in a destination. Null for anything else: the screen then says it is gone. */
internal fun uuidOf(text: String): UUID? = runCatching { UUID.fromString(text) }.getOrNull()
