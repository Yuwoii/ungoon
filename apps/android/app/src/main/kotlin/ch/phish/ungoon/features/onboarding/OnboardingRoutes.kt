package ch.phish.ungoon.features.onboarding

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import androidx.navigation.toRoute
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.slotOf
import kotlinx.serialization.Serializable

/** O1. Every way out ends on Home. */
@Serializable
data object FirstRun

/** FL-09b: "Supporting a friend?". Part of the first run: opened from O1. */
@Serializable
data object SupporterStart

/**
 * O2 / O3: the permissions, just in time. With the module being set up, or without one (repair).
 *
 * The answer goes to the screen that opened it, in its `SavedStateHandle` under [BLOCKING_ACCESS_RESULT]:
 * `"approved"` (go on to M3), `"denied"` (keep the module waiting: `Modules.saveAwaitingAccess`) or `"cancelled"`
 * (nothing asked, save nothing). `"denied"` is written already when O3 first appears, so the module is kept even if
 * the process ends while the person is in the settings (FL-01b step 6b); it may become `"approved"` afterwards.
 */
@Serializable
data class BlockingAccess(val slotCode: String? = null) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/** Key of the answer of [BlockingAccess] in the opener's `SavedStateHandle`. */
const val BLOCKING_ACCESS_RESULT = "blocking_access_result"

/** First run, the supporter path and the permissions (map-ios 3.1). */
fun NavGraphBuilder.onboardingRoutes(context: FeatureContext) {
    composable<FirstRun> { FirstRunRoute(context) }
    composable<SupporterStart> { SupporterRoute(context) }
    composable<BlockingAccess> { BlockingAccessRoute(context, it.toRoute<BlockingAccess>().slot) }
}
