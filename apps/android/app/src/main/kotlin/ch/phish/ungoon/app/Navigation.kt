package ch.phish.ungoon.app

import androidx.navigation.NavController
import androidx.navigation.NavDestination
import androidx.navigation.NavDestination.Companion.hasRoute
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.features.help.UrgeGuide
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.features.modules.ModuleDetail
import ch.phish.ungoon.features.modules.StreakHistory
import ch.phish.ungoon.features.onboarding.FirstRun
import ch.phish.ungoon.features.partner.AnswerRequest
import ch.phish.ungoon.features.partner.FriendAlerts
import ch.phish.ungoon.features.partner.FriendOverview
import ch.phish.ungoon.features.partner.PartnerHub
import ch.phish.ungoon.features.partner.Requests
import ch.phish.ungoon.features.settings.AccessLost
import ch.phish.ungoon.features.settings.SettingsHome
import ch.phish.ungoon.features.squad.SquadHome
import ch.phish.ungoon.features.squad.WeeklyCheckIn
import ch.phish.ungoon.features.unlock.AskPartner
import ch.phish.ungoon.features.unlock.PauseToOpen
import ch.phish.ungoon.features.unlock.ReasonToOpen
import ch.phish.ungoon.features.unlock.UnlockStatus
import ch.phish.ungoon.state.AppRoute

/** The three tabs, each the root of its own stack. */
enum class Tab(val root: Any) { HOME(Home), PARTNER(PartnerHub), SETTINGS(SettingsHome) }

internal fun NavDestination.isAny(vararg screens: Any) = screens.any { hasRoute(it::class) }

internal val NavDestination.tab: Tab? get() = Tab.entries.firstOrNull { hasRoute(it.root::class) }

internal val NavDestination.isHelp get() = hasRoute(GetHelp::class) || hasRoute(UrgeGuide::class)

internal val NavDestination.isTakeover get() = hasRoute(AccessLost::class)

/**
 * O1 only. The supporter path (`SupporterStart`) is not part of it: it is also opened from Home after the first run
 * (M1-Start "Supporting a friend?", as on iPhone) and leaves for Home by itself when it ends.
 */
internal val NavDestination.isFirstRun get() = isAny(FirstRun)

/**
 * Only over these may a question of the app come. Everything else is a gate, a flow of several steps, help or T6: a
 * sheet there would interrupt it, so it waits. A new screen is on the safe side until it is added here.
 */
internal val NavDestination.mayBeCovered: Boolean
    get() = tab != null || isAny(SquadHome, Requests) ||
        listOf(ModuleDetail::class, StreakHistory::class, FriendOverview::class, FriendAlerts::class).any { hasRoute(it) }

/** Like tapping the tab: each keeps its stack. */
internal fun NavController.openTab(tab: Tab) = navigate(tab.root) {
    popUpTo<Home> { saveState = true }
    launchSingleTop = true
    restoreState = true
}

/** [tab] with nothing over it, whatever was open. */
private fun NavController.startFrom(tab: Tab) {
    // After a first run that ended in a tab other than Home there is no Home to go back to.
    if (!popBackStack<Home>(inclusive = false)) navigate(Home) { popUpTo(0) }
    if (tab != Tab.HOME) navigate(tab.root) { launchSingleTop = true }
}

/** False: not now, because T6 is open or the first run is not finished. The wish stays until then. */
internal fun NavController.follow(route: AppRoute, isSetUp: Boolean): Boolean {
    val here = currentDestination ?: return false
    if (route is AppRoute.GetHelp) {
        // A second tap on the block screen: one help, about the newest app.
        navigate(GetHelp(route.slot?.code)) { popUpTo<GetHelp> { inclusive = true } }
        return true
    }
    if (!isSetUp) return false
    if (route == AppRoute.Takeover) {
        navigate(AccessLost) { launchSingleTop = true }
        return true
    }
    if (here.isTakeover) return false
    when (route) {
        is AppRoute.PauseToOpen -> gate(PauseToOpen(route.slot))
        is AppRoute.ReasonToOpen -> gate(ReasonToOpen(route.slot))
        is AppRoute.AskPartner -> gate(AskPartner(route.slot))
        AppRoute.Home -> startFrom(Tab.HOME)
        is AppRoute.ModulePage -> over(Tab.HOME, ModuleDetail(route.slot))
        is AppRoute.UnlockStatus -> over(Tab.HOME, UnlockStatus(route.slot))
        AppRoute.PartnerTab -> startFrom(Tab.PARTNER)
        is AppRoute.FriendAlerts -> over(Tab.PARTNER, FriendAlerts(route.friend.toString()))
        is AppRoute.AnswerRequest -> over(Tab.PARTNER, AnswerRequest(route.request.toString()))
        AppRoute.Requests -> over(Tab.PARTNER, Requests)
        is AppRoute.Squad -> {
            over(Tab.PARTNER, SquadHome)
            if (route.opensCheckIn) navigate(WeeklyCheckIn)
        }
        is AppRoute.GetHelp, AppRoute.Takeover -> Unit
    }
    return true
}

private fun NavController.over(tab: Tab, screen: Any) {
    startFrom(tab)
    navigate(screen)
}

/** From the block screen: Back leads to Home, never into the gate of another app. */
private fun NavController.gate(screen: Any) = over(Tab.HOME, screen)
