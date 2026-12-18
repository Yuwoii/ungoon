package ch.phish.ungoon.features.modules

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.PlaceholderScreen
import ch.phish.ungoon.features.slotOf
import kotlinx.serialization.Serializable

/** M1, the first tab. */
@Serializable
data object Home

/** M1-AddModule-Kind and the steps after it. */
@Serializable
data object AddModule

/** M2. */
@Serializable
data class ModuleDetail(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/** M3. */
@Serializable
data class PickApps(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/** M4. */
@Serializable
data class ChangeLevel(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/** M6. */
@Serializable
data class LockPeriodEditor(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/** M8. */
@Serializable
data class PendingChangeInfo(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/** M9: guidance only, Android blocks no websites. */
@Serializable
data class Websites(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/** M10. */
@Serializable
data class StreakHistory(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/**
 * Home and the modules (map-ios 3.2).
 * Inside a screen: `it.toRoute<…>()` gives the arguments, [context] the rest.
 */
@Suppress("UNUSED_PARAMETER") // until the first real screen
fun NavGraphBuilder.modulesRoutes(context: FeatureContext) {
    composable<Home> { PlaceholderScreen() }
    composable<AddModule> { PlaceholderScreen() }
    composable<ModuleDetail> { PlaceholderScreen() }
    composable<PickApps> { PlaceholderScreen() }
    composable<ChangeLevel> { PlaceholderScreen() }
    composable<LockPeriodEditor> { PlaceholderScreen() }
    composable<PendingChangeInfo> { PlaceholderScreen() }
    composable<Websites> { PlaceholderScreen() }
    composable<StreakHistory> { PlaceholderScreen() }
}
