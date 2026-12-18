package ch.phish.ungoon.features.modules

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.navigation.NavBackStackEntry
import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import androidx.navigation.toRoute
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.app.Tab
import ch.phish.ungoon.app.openTab
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.features.help.MyWhy
import ch.phish.ungoon.features.onboarding.BlockingAccess
import ch.phish.ungoon.features.onboarding.SupporterStart
import ch.phish.ungoon.features.partner.AnswerRequest
import ch.phish.ungoon.features.partner.FriendOverview
import ch.phish.ungoon.features.settings.ProtectionStatusInfo
import ch.phish.ungoon.features.slotOf
import ch.phish.ungoon.features.unlock.UnlockStatus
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

/** Key of M3-Saved's count in M2's `SavedStateHandle`. */
internal const val SAVED_COUNT_KEY = "modules_saved_count"

/** M10. */
@Serializable
data class StreakHistory(val slotCode: String) {
    constructor(slot: ModuleSlot) : this(slot.code)

    val slot: ModuleSlot? get() = slotOf(slotCode)
}

/**
 * Home and the modules (map-ios 3.2). Routes carry slots only; names, apps and drafts stay in the screens.
 * M7 (the weakening gate) is drawn inside the screen that asked for it, so the proposed module never sits in a route;
 * its Get help and the "Ask {partner}" hand-over come through [LocalGateHelp].
 */
fun NavGraphBuilder.modulesRoutes(context: FeatureContext) {
    val nav = context.nav
    val core = context.core
    fun help(slot: ModuleSlot?) = { nav.navigate(GetHelp(slot?.code)) }
    fun back() = { nav.popBackStack(); Unit }

    composable<Home> { entry ->
        // N1: O2 / O3 opened from M1-NeedsAccess answers here. "Continue with X" (approved) goes on to M3 for the
        // module that waited, as the add flow does; any other answer leaves Home as it is.
        val accessAnswer by entry.savedStateHandle.getStateFlow<String?>(BlockingAccess.RESULT, null)
            .collectAsStateWithLifecycle()
        LaunchedEffect(accessAnswer) {
            val answer = accessAnswer ?: return@LaunchedEffect
            entry.savedStateHandle.remove<String>(BlockingAccess.RESULT)
            HomeRules.slotAfterAccess(answer, core.device.snapshot)?.let { nav.navigate(PickApps(it)) }
        }
        HomeScreen(
            core,
            HomeActions(
                help = help(null),
                add = { nav.navigate(AddModule) },
                module = { nav.navigate(ModuleDetail(it)) },
                streak = { nav.navigate(StreakHistory(it)) },
                pickApps = { nav.navigate(PickApps(it)) },
                access = { nav.navigate(BlockingAccess(it?.code)) },
                protectionInfo = { nav.navigate(ProtectionStatusInfo) },
                partnerTab = { nav.openTab(Tab.PARTNER) },
                friend = { nav.navigate(FriendOverview(it)) },
                request = { nav.navigate(AnswerRequest(it)) },
                supporterStart = { nav.navigate(SupporterStart) },
                unlockStatus = { nav.navigate(UnlockStatus(it)) },
                why = { nav.navigate(MyWhy) },
            ),
        )
    }
    composable<AddModule> { entry ->
        AddModuleScreen(
            core,
            onHelp = help(null),
            // The flow stays under O2 / O3 and gets its answer in this entry's SavedStateHandle.
            onAccess = { slot -> nav.navigate(BlockingAccess(slot)) },
            onAddPartner = {
                // "Add a partner first" saves nothing and ends the flow (AddModuleFlowStore.addPartnerFirst).
                nav.popBackStack()
                nav.openTab(Tab.PARTNER)
            },
            onDone = back(),
            onLeave = back(),
            accessAnswers = entry.savedStateHandle.getStateFlow<String?>(BlockingAccess.RESULT, null),
            // O6-Partial "Re-pick": the module is saved, so M3 edits it; the add flow is over.
            onRepick = { slot -> nav.navigate(PickApps(slot)) { popUpTo<AddModule> { inclusive = true } } },
        )
    }
    slotScreen<ModuleDetail>(nav, { it.slot }) { slot, entry ->
        ModuleDetailScreen(
            core,
            slot,
            DetailActions(
                help = help(slot),
                back = back(),
                pickApps = { nav.navigate(PickApps(slot)) },
                websites = { nav.navigate(Websites(slot)) },
                level = { nav.navigate(ChangeLevel(slot)) },
                lockPeriod = { nav.navigate(LockPeriodEditor(slot)) },
                pending = { nav.navigate(PendingChangeInfo(slot)) },
                streak = { nav.navigate(StreakHistory(slot)) },
                protectionInfo = { nav.navigate(ProtectionStatusInfo) },
            ),
            savedCount = entry.savedStateHandle.getStateFlow<Int?>(SAVED_COUNT_KEY, null),
        )
    }
    slotScreen<PickApps>(nav, { it.slot }) { slot, _ ->
        PickAppsScreen(core, slot, help(slot), onSaved = { count ->
            // M3-Saved: only a count goes back to M2, never a package.
            nav.previousBackStackEntry?.savedStateHandle?.set(SAVED_COUNT_KEY, count)
            nav.popBackStack()
        }, onBack = back())
    }
    slotScreen<ChangeLevel>(nav, { it.slot }) { slot, _ ->
        LevelScreen(core, slot, help(slot), onLockPeriod = {
            nav.navigate(LockPeriodEditor(slot)) { popUpTo<ChangeLevel> { inclusive = true } }
        }, onAddPartner = {
            // N3: "Add a partner first" ends M4 (as the add flow does), so M4 is not left under Home.
            nav.popBackStack()
            nav.openTab(Tab.PARTNER)
        }, onBack = back())
    }
    slotScreen<LockPeriodEditor>(nav, { it.slot }) { slot, _ ->
        LockPeriodScreen(core, slot, help(slot), onChangeLevel = { nav.navigate(ChangeLevel(slot)) }, onBack = back())
    }
    slotScreen<PendingChangeInfo>(nav, { it.slot }) { slot, _ -> PendingChangeScreen(core, slot, help(slot), back()) }
    slotScreen<Websites>(nav, { it.slot }) { slot, _ ->
        WebsitesScreen(core, slot, help(slot), onPickBrowsers = { nav.navigate(PickApps(slot)) }, onBack = back())
    }
    slotScreen<StreakHistory>(nav, { it.slot }) { slot, _ -> StreakHistoryScreen(core, slot, help(slot), back()) }
}

/** A screen of one module. A route whose slot is unknown (an old link) goes back instead of showing nothing. */
private inline fun <reified T : Any> NavGraphBuilder.slotScreen(
    nav: NavController,
    crossinline slotOf: (T) -> ModuleSlot?,
    crossinline content: @Composable (ModuleSlot, NavBackStackEntry) -> Unit,
) {
    composable<T> { entry ->
        val slot = slotOf(entry.toRoute<T>())
        if (slot == null) {
            LaunchedEffect(Unit) { nav.popBackStack() }
        } else {
            val handle = entry.savedStateHandle
            val gateHelp = remember(entry, slot) {
                GateHelp(
                    open = { nav.navigate(GetHelp(slot.code, isGate = true)) },
                    asks = handle.getStateFlow<String?>(GetHelp.GATE_ASK, null),
                    take = { handle.remove<String>(GetHelp.GATE_ASK) },
                )
            }
            CompositionLocalProvider(LocalGateHelp provides gateHelp) { content(slot, entry) }
        }
    }
}
