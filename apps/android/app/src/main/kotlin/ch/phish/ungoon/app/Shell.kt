package ch.phish.ungoon.app

import androidx.activity.compose.ReportDrawnWhen
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavDestination
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import ch.phish.ungoon.R
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.featureGraph
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.features.onboarding.FirstRun
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.ErrorState
import ch.phish.ungoon.ui.components.GetHelpAction
import ch.phish.ungoon.ui.components.LoggoutDialog
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutTheme
import kotlinx.coroutines.launch

/**
 * The frame of the app: one `NavHost` with three tabs, the wishes of the state layer ([AppCore.presenter]) and its
 * questions. Screens know nothing of it; they navigate with `FeatureContext.nav`.
 */
@Composable
fun LoggoutShell(
    core: AppCore,
    askForNotifications: () -> Unit,
    nav: NavHostController = rememberNavController(),
) {
    val stored by core.stored.collectAsStateWithLifecycle()
    val entry by nav.currentBackStackEntryAsState()
    val here = entry?.destination
    val isSetUp = (stored as? StoredState.Ready)?.snapshot?.onboardingComplete
    ReportDrawnWhen { stored !is StoredState.NotLoaded }

    Box(Modifier.fillMaxSize().background(LoggoutTheme.colors.ground)) {
        // A moment at the start, shorter than a frame or two: an empty page, never "no modules".
        if (stored is StoredState.NotLoaded) return@Box
        val isUnreadable = stored is StoredState.Unreadable && here?.isHelp != true
        Frame(core, nav, here, startsSetUp = isSetUp != false, if (isUnreadable) Modifier.clearAndSetSemantics {} else Modifier)
        if (isUnreadable) UnreadableScreen(core) { nav.navigate(GetHelp()) }
    }

    FollowState(core, nav, here, isSetUp)
    if ((stored as? StoredState.Ready)?.snapshot?.lostEarlierState == true) LossDialog(core)
    AppSheets(core, askForNotifications)
}

@Composable
private fun Frame(
    core: AppCore,
    nav: NavHostController,
    here: NavDestination?,
    startsSetUp: Boolean,
    modifier: Modifier,
) {
    // Kept as it was: another start would throw the open screens away. What comes after the first run: FollowState.
    val isAtHome = rememberSaveable { startsSetUp }
    val context = remember(nav, core) { FeatureContext(nav, core) }
    Column(modifier) {
        val tab = here?.tab
        // The bar stands below, so the screens must not leave room for the system's bar a second time.
        val insets = if (tab != null) Modifier.consumeWindowInsets(WindowInsets.navigationBars) else Modifier
        NavHost(nav, if (isAtHome) Home else FirstRun, Modifier.weight(1f).then(insets)) { featureGraph(context) }
        if (tab != null) TabBar(core, tab, nav::openTab)
    }
}

/** Between the state layer and the open screen, both ways. */
@Composable
private fun FollowState(core: AppCore, nav: NavHostController, here: NavDestination?, isSetUp: Boolean?) {
    val presented by core.presenter.state.collectAsStateWithLifecycle()
    LaunchedEffect(here, isSetUp) {
        if (here == null) return@LaunchedEffect
        when {
            // The first run ends in the state layer; whichever screen finished it, here it goes on.
            isSetUp == true && here.isFirstRun -> nav.navigate(Home) { popUpTo(0) }
            isSetUp == false && here.tab != null -> nav.navigate(FirstRun) { popUpTo(0) }
        }
    }
    LaunchedEffect(here) {
        if (here != null) core.presenter.coverChanged(isOpen = !here.mayBeCovered, isHelp = here.isHelp)
    }
    LaunchedEffect(presented.route, here, isSetUp) {
        val request = presented.route ?: return@LaunchedEffect
        if (nav.follow(request.route, isSetUp == true)) core.presenter.routeDone(request)
    }
}

@Composable
private fun TabBar(core: AppCore, selected: Tab, open: (Tab) -> Unit) {
    val requests by core.requests.state.collectAsStateWithLifecycle()
    val colors = LoggoutTheme.colors
    NavigationBar(containerColor = colors.card, contentColor = colors.text) {
        Tab.entries.forEach { tab ->
            val isSelected = tab == selected
            NavigationBarItem(
                selected = isSelected,
                onClick = { open(tab) },
                icon = {
                    BadgedBox(
                        badge = {
                            if (tab == Tab.PARTNER && requests.toAnswer > 0) Badge { Text("${requests.toAnswer}") }
                        },
                    ) { Icon(painterResource(if (isSelected) tab.filledIcon else tab.icon), contentDescription = null) }
                },
                label = { Text(stringResource(tab.title)) },
                colors = NavigationBarItemDefaults.colors(
                    selectedIconColor = colors.primary.fill,
                    selectedTextColor = colors.text,
                    indicatorColor = colors.tint,
                    unselectedIconColor = colors.textSecondary,
                    unselectedTextColor = colors.textSecondary,
                ),
            )
        }
    }
}

private val Tab.title get() = when (this) {
    Tab.HOME -> R.string.common_home
    Tab.PARTNER -> R.string.common_partner
    Tab.SETTINGS -> R.string.common_settings
}

private val Tab.icon get() = when (this) {
    Tab.HOME -> R.drawable.ic_home
    Tab.PARTNER -> R.drawable.ic_people
    Tab.SETTINGS -> R.drawable.ic_settings
}

private val Tab.filledIcon get() = when (this) {
    Tab.HOME -> R.drawable.ic_home_filled
    Tab.PARTNER -> R.drawable.ic_people_filled
    Tab.SETTINGS -> R.drawable.ic_settings_filled
}

/** The state file is there but cannot be read now. Nothing may be shown as "empty" and nothing is written. */
@Composable
private fun UnreadableScreen(core: AppCore, onHelp: () -> Unit) {
    val scope = rememberCoroutineScope()
    val app = stringResource(R.string.app_name)
    val help = stringResource(R.string.common_get_help)
    LoggoutScreen(app, GetHelpAction(help, help, onHelp)) {
        ErrorState(
            stringResource(R.string.android_state_unreadable_title),
            stringResource(R.string.android_state_unreadable_text, app),
            UiAction(stringResource(R.string.common_try_again)) { scope.launch { core.lifecycle.refresh() } },
        )
    }
}

/** The file was damaged and a new one started. Said once; until then the engine keeps what it had. */
@Composable
private fun LossDialog(core: AppCore) {
    val scope = rememberCoroutineScope()
    val confirm = UiAction(stringResource(R.string.common_got_it)) { scope.launch { core.lifecycle.confirmLossShown() } }
    LoggoutDialog(
        stringResource(R.string.android_state_lost_title), stringResource(R.string.android_state_lost_text),
        confirm = confirm, dismiss = confirm,
    )
}
