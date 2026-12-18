package ch.phish.ungoon.features.partner

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.navigation.NavController
import androidx.navigation.NavDestination.Companion.hasRoute
import ch.phish.ungoon.R
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.GetHelpAction
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScaffold
import ch.phish.ungoon.ui.components.ScreenTitle
import ch.phish.ungoon.ui.theme.Spacing
import kotlinx.coroutines.launch

/** "Get help" on every partner screen (SO-1): it is never hidden. */
@Composable
internal fun helpAction(nav: NavController): GetHelpAction {
    val label = stringResource(R.string.common_get_help)
    val spoken = stringResource(R.string.common_x_x_2, label, stringResource(R.string.common_tools_for_a_strong_urge_your_partner))
    return GetHelpAction(label, spoken) { nav.navigate(GetHelp()) }
}

@Composable
internal fun backAction(nav: NavController) = LeaveAction(stringResource(R.string.common_back)) { nav.popBackStack() }

@Composable
internal fun closeAction(nav: NavController) =
    LeaveAction(stringResource(R.string.common_close), isClose = true) { nav.popBackStack() }

/**
 * A flow of several steps or its own sheet is open: the app's own questions (O7, P10) wait until it closes
 * (`Presenter.hold`), as the iPhone does with `holdsPartnerConsent()`.
 */
@Composable
internal fun HoldQuestions(core: AppCore, isHeld: Boolean = true) {
    val owner = remember { Any() }
    DisposableEffect(isHeld) {
        if (isHeld) core.presenter.hold(owner)
        onDispose { core.presenter.release(owner) }
    }
}

/**
 * The phone's share sheet with a plain text ("Message Alex", "Share invite"). Only words the screen shows anyway:
 * never a module of the friend beyond its kind, never an app or a site.
 */
internal fun Context.shareText(text: String): Boolean {
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
    return try {
        startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: ActivityNotFoundException) {
        false
    }
}

/** Leaves [T] only if it is still the open screen: an answer that comes late must not close another one. */
internal inline fun <reified T : Any> NavController.popIfAt() {
    if (currentDestination?.hasRoute(T::class) == true) popBackStack()
}

/**
 * `LoggoutScreen` that can be pulled down to read again, as the iPhone's P1, P5, P7 and P9 can (`.refreshable`). There
 * is no live channel (map-ios 4.4): this, the screen appearing and a push are the only reads. TalkBack users lose
 * nothing: every screen reads again when it opens.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun RefreshingScreen(
    title: String,
    help: GetHelpAction?,
    onRefresh: suspend () -> Unit,
    leave: LeaveAction? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    var isRefreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    LoggoutScaffold(title, help, leave = leave) { padding ->
        PullToRefreshBox(
            isRefreshing,
            {
                isRefreshing = true
                scope.launch {
                    onRefresh()
                    isRefreshing = false
                }
            },
            Modifier.fillMaxSize().padding(padding),
        ) {
            // The same column as `LoggoutScreen`, so the screens look alike.
            Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), Alignment.TopCenter) {
                Column(
                    Modifier.widthIn(max = Spacing.contentWidth).fillMaxWidth().padding(Spacing.m),
                    Arrangement.spacedBy(Spacing.m),
                ) {
                    if (leave != null) ScreenTitle(title)
                    content()
                }
            }
        }
    }
}
