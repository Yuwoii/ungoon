package ch.phish.ungoon.features.help

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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

/** X4-Viewer, opened on one item; it pages through the items of the same why. Only the item's id travels. */
@Serializable
data class WhyViewer(val mediaId: String)

/**
 * Get help, and the gates before an opening (map-ios 3.3).
 * Inside a screen: `it.toRoute<…>()` gives the arguments, [context] the rest.
 */
fun NavGraphBuilder.helpRoutes(context: FeatureContext) {
    composable<GetHelp> { GetHelpScreen(context, it.toRoute()) }
    // A slot word this build does not know: back to where it came from.
    composable<PauseToOpen> { entry -> entry.toRoute<PauseToOpen>().slot?.let { PauseScreen(context, it) } ?: Leave(context) }
    composable<ReasonToOpen> { entry -> entry.toRoute<ReasonToOpen>().slot?.let { ReasonScreen(context, it) } ?: Leave(context) }
    composable<UrgeGuide> { UrgeGuideScreen(context) }
    composable<MyWhy> { WhyScreen(context) }
    composable<WhyViewer> { WhyViewerScreen(context, it.toRoute()) }
}

@Composable
private fun Leave(context: FeatureContext) = LaunchedEffect(Unit) { context.nav.leave() }
