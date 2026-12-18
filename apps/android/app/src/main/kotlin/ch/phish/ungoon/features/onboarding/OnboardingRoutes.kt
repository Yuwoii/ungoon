package ch.phish.ungoon.features.onboarding

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.PlaceholderScreen
import ch.phish.ungoon.features.slotOf
import kotlinx.serialization.Serializable

/** O1. Every way out ends on Home. */
@Serializable
data object FirstRun

/** FL-09b: "Supporting a friend?". */
@Serializable
data object SupporterStart

/** O2 / O3: both permissions, just in time. With the module being set up, or without one (repair). */
@Serializable
data class BlockingAccess(val slotCode: String? = null) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/**
 * First run and the two permissions (map-ios 3.1).
 * Inside a screen: `it.toRoute<…>()` gives the arguments, [context] the rest.
 */
@Suppress("UNUSED_PARAMETER") // until the first real screen
fun NavGraphBuilder.onboardingRoutes(context: FeatureContext) {
    composable<FirstRun> { PlaceholderScreen() }
    composable<SupporterStart> { PlaceholderScreen() }
    composable<BlockingAccess> { PlaceholderScreen() }
}
