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

/** FL-09b: "Supporting a friend?". Opened from O1 during the first run and from M1-Start (Home) after it. */
@Serializable
data object SupporterStart

/**
 * O2 / O3: the permissions, just in time. With the module being set up, or without one (repair).
 *
 * The answer goes to the screen that opened it, in its `SavedStateHandle` under [RESULT]: [APPROVED] (go on to M3),
 * [DENIED] (keep the module waiting: `Modules.saveAwaitingAccess`) or [CANCELLED] (nothing asked, save nothing).
 * [DENIED] is written already when O3 first appears, so the module is kept even if the process ends while the person
 * is in the settings (FL-01b step 6b); it may become [APPROVED] afterwards. Openers check
 * `core.access.state.authorization` first: with access approved there is nothing to ask.
 */
@Serializable
data class BlockingAccess(val slotCode: String? = null) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)

    /** The one contract of the answer, for this feature and every opener. */
    companion object {
        /** Key of the answer in the opener's `SavedStateHandle`. */
        const val RESULT = "blocking_access_result"
        const val APPROVED = "approved"
        const val DENIED = "denied"
        const val CANCELLED = "cancelled"
    }
}

/** First run, the supporter path and the permissions (map-ios 3.1). */
fun NavGraphBuilder.onboardingRoutes(context: FeatureContext) {
    composable<FirstRun> { FirstRunRoute(context) }
    composable<SupporterStart> { SupporterRoute(context) }
    composable<BlockingAccess> { BlockingAccessRoute(context, it.toRoute<BlockingAccess>().slot) }
}
