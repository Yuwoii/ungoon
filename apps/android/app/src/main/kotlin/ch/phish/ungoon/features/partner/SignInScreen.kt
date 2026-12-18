package ch.phish.ungoon.features.partner

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.features.signin.SignInPanel
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.LoggoutScreen

/** P2 on its own (other features open it): the shared sign-in ([SignInPanel]), then back. */
@Composable
internal fun SignInScreen(core: AppCore, nav: NavController) {
    HoldQuestions(core)
    LoggoutScreen(stringResource(R.string.common_sign_in_to_pair), helpAction(nav), leave = closeAction(nav)) {
        SignInPanel(core) { nav.popBackStack() }
    }
}
