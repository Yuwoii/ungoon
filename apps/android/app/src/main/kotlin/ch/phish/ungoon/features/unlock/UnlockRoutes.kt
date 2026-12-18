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

/** S10: the second button of the block screen at "Pause first"; also the Nudge card in Get help (iOS `NudgePauseView`). */
@Serializable
data class PauseToOpen(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/**
 * S6: the second button at Commit; also the Commit card in Get help (iOS `CommitReasonView`). The wait counts only
 * while this screen has the focus.
 */
@Serializable
data class ReasonToOpen(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/**
 * The ways to open a blocked app (map-ios 3.3, 3.4): S10 pause, S6 reason, S8 ask the partner, S9 its status. An open
 * is counted first and taken back when the block did not lift (`Opens`).
 */
fun NavGraphBuilder.unlockRoutes(context: FeatureContext) {
    composable<PauseToOpen> { PauseToOpenScreen(context, it.toRoute<PauseToOpen>().slot) }
    composable<ReasonToOpen> { ReasonToOpenScreen(context, it.toRoute<ReasonToOpen>().slot) }
    composable<AskPartner> { AskPartnerScreen(context, it.toRoute<AskPartner>().slot) }
    composable<UnlockStatus> { UnlockStatusScreen(context, it.toRoute<UnlockStatus>().slot) }
}

/** A slot this build does not know: back to where the person came from, once. */
@Composable
internal fun LeaveAtOnce(context: FeatureContext) {
    LaunchedEffect(Unit) { context.nav.popBackStack() }
}
