package ch.phish.ungoon.features.unlock

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import androidx.navigation.toRoute
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.slotOf
import kotlinx.serialization.Serializable

/** S8. Also the second button of the block screen at Lockdown. */
@Serializable
data class AskPartner(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/** S9. Also the target of a push. */
@Serializable
data class UnlockStatus(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/**
 * Asking the partner for an opening (map-ios 3.4). S10 and S6 (`PauseToOpen`, `ReasonToOpen`) are drawn here too,
 * by [PauseToOpenScreen] and [ReasonToOpenScreen]; their destinations belong to Get help.
 */
fun NavGraphBuilder.unlockRoutes(context: FeatureContext) {
    composable<AskPartner> { AskPartnerScreen(context, it.toRoute<AskPartner>().slot) }
    composable<UnlockStatus> { UnlockStatusScreen(context, it.toRoute<UnlockStatus>().slot) }
}

/** A slot this build does not know: back to where the person came from, once. */
@Composable
internal fun LeaveAtOnce(context: FeatureContext) {
    LaunchedEffect(Unit) { context.nav.popBackStack() }
}
