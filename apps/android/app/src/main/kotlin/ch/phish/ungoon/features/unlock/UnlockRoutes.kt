package ch.phish.ungoon.features.unlock

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.PlaceholderScreen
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
 * Asking the partner for an opening (map-ios 3.4).
 * Inside a screen: `it.toRoute<…>()` gives the arguments, [context] the rest.
 */
@Suppress("UNUSED_PARAMETER") // until the first real screen
fun NavGraphBuilder.unlockRoutes(context: FeatureContext) {
    composable<AskPartner> { PlaceholderScreen() }
    composable<UnlockStatus> { PlaceholderScreen() }
}
