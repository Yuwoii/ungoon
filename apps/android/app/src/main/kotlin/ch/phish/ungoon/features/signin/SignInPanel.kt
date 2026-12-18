package ch.phish.ungoon.features.signin

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import ch.phish.ungoon.BuildConfig
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.net.SignInError
import ch.phish.ungoon.state.AppCore
import kotlinx.coroutines.launch

/**
 * The one P2 of the app (ON-5), shared by the supporter path (onboarding, FL-09b) and the partner feature (P3, P4 and
 * its `SignIn` route). Neither feature builds its own sign-in; both put [SignInPanel] into their screen.
 */
internal class AccountCalls(private val core: AppCore) : SignInCalls {
    override suspend fun google(idToken: String, rawNonce: String): Outcome<Account, SignInError> =
        core.accounts.signInWithGoogle(idToken, rawNonce)

    override suspend fun sendCode(email: String) = core.accounts.sendEmailCode(email)

    override suspend fun withCode(email: String, code: String) = core.accounts.signInWithEmailCode(email, code)

    override suspend fun setName(name: String) = core.accounts.setDisplayName(name)
}

/** A [SignInFlow] on the app core, beginning where the account is. */
fun signInFlow(core: AppCore): SignInFlow = SignInFlow(AccountCalls(core), startFor(core.people.value.account))

/** The email code: debug builds on the local test stack only (map-ios conflict 5). */
fun showsEmailCode(core: AppCore): Boolean = BuildConfig.DEBUG && core.accounts.supportsEmailCode

/** P2 kept as long as the screen it sits in: a rotation keeps the step and what was typed (never saved to disk). */
internal class SignInHolder(core: AppCore) : ViewModel() {
    val flow = signInFlow(core)
}

/** P2 with its own state, inside a screen of the caller. [onDone]: signed in, with a name. */
@Composable
fun ColumnScope.SignInPanel(core: AppCore, onDone: () -> Unit) {
    val holder = viewModel(key = SIGN_IN_KEY) { SignInHolder(core) }
    SignInPanel(core, holder.flow, onDone = onDone)
}

/** P2 on a [flow] the caller keeps (the supporter path keeps it with its own steps). */
@Composable
fun ColumnScope.SignInPanel(core: AppCore, flow: SignInFlow, google: GoogleSignIn = GoogleNotSetUp, onDone: () -> Unit) {
    val state by flow.state.collectAsStateWithLifecycle()
    val android = LocalContext.current
    val scope = core.services.scope
    val done by rememberUpdatedState(onDone)
    LaunchedEffect(state.step) { if (state.step == SignInStep.DONE) done() }
    SignInContent(
        state,
        SignInLook(isGoogleSetUp = google.isSetUp, showsEmailCode = showsEmailCode(core)),
        SignInActions(
            google = {
                flow.googleStarted()
                scope.launch {
                    val nonce = Nonce.make()
                    flow.google(google.idToken(android, nonce.hashed), nonce)
                }
            },
            email = flow::typeEmail,
            sendCode = { scope.launch { flow.sendCode() } },
            code = flow::typeCode,
            signIn = { scope.launch { flow.signInWithCode() } },
            changeEmail = flow::changeEmail,
            name = flow::typeName,
            saveName = { scope.launch { flow.saveName() } },
        ),
    )
}

private const val SIGN_IN_KEY = "sign_in"
