package ch.phish.ungoon.features.help

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import androidx.navigation.toRoute
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.slotOf
import kotlinx.serialization.Serializable

/**
 * X1. With a slot: opened from a block screen or a module page. [isGate]: opened from M7, the weakening gate; block 0
 * then says how the level can be lowered.
 */
@Serializable
data class GetHelp(val slotCode: String? = null, val isGate: Boolean = false) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)

    companion object {
        /**
         * "Ask {partner}" on the M7 card: Get help closes and leaves the slot code under this key in the
         * `savedStateHandle` of the screen it was opened from (M7). M7 reads it once (`remove`) and sends the request
         * itself, because only M7 knows the proposed level. iOS: `AppModel.requestGateAsk` / `takeGateAsk`.
         */
        const val GATE_ASK = "help.gateAsk"
    }
}

/** X2, then X3. */
@Serializable
data object UrgeGuide

/** X4. */
@Serializable
data object MyWhy

/** X4-Viewer, opened on one item; it pages through the items of the same why. Only the item's id travels. */
@Serializable
data class WhyViewer(val mediaId: String)

/**
 * Get help, the urge guide and the why (map-ios 3.3). The gates before an opening (S10 `PauseToOpen`, S6
 * `ReasonToOpen`) are opened from here but drawn and registered by the unlock feature.
 * Inside a screen: `it.toRoute<…>()` gives the arguments, [context] the rest.
 */
fun NavGraphBuilder.helpRoutes(context: FeatureContext) {
    composable<GetHelp> { GetHelpScreen(context, it.toRoute()) }
    composable<UrgeGuide> { UrgeGuideScreen(context) }
    composable<MyWhy> { WhyScreen(context) }
    composable<WhyViewer> { WhyViewerScreen(context, it.toRoute()) }
}
