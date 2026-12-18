package ch.phish.ungoon.features.help

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.PlaceholderScreen
import ch.phish.ungoon.features.slotOf
import kotlinx.serialization.Serializable

/** X1. With a slot: opened from a block screen or a module page. */
@Serializable
data class GetHelp(val slotCode: String? = null) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/** S10: the second button of the block screen at "Pause first". */
@Serializable
data class PauseToOpen(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/** S6: the second button at Commit. The wait counts only while this screen has the focus. */
@Serializable
data class ReasonToOpen(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/** X2, then X3. */
@Serializable
data object UrgeGuide

/** X4. */
@Serializable
data object MyWhy

/**
 * Get help, and the gates before an opening (map-ios 3.3).
 * Inside a screen: `it.toRoute<…>()` gives the arguments, [context] the rest.
 */
@Suppress("UNUSED_PARAMETER") // until the first real screen
fun NavGraphBuilder.helpRoutes(context: FeatureContext) {
    composable<GetHelp> { PlaceholderScreen() }
    composable<PauseToOpen> { PlaceholderScreen() }
    composable<ReasonToOpen> { PlaceholderScreen() }
    composable<UrgeGuide> { PlaceholderScreen() }
    composable<MyWhy> { PlaceholderScreen() }
}
