package ch.phish.ungoon.features.partner

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.data.account.isDisplayName
import ch.phish.ungoon.data.net.SignInError
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.FieldCounter
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.launch

/** P2 on its own (other features open it): signs in, then goes back. */
@Composable
internal fun SignInScreen(core: AppCore, nav: NavController) {
    HoldQuestions(core)
    LoggoutScreen(stringResource(R.string.common_sign_in_to_pair), helpAction(nav), leave = closeAction(nav)) {
        SignInStep(core) { nav.popBackStack() }
    }
}

private enum class SignInPhase { CHOOSE, CODE_SENT, NAME }

/**
 * P2 · Sign in at pairing (ON-5): an account only when pairing starts, then a display name (1-30 characters).
 * Android signs in with Google (map-ios conflict 5); the email code exists only on the local test stack.
 */
@Composable
internal fun ColumnScope.SignInStep(core: AppCore, onDone: () -> Unit) {
    val account = core.people.collectAsStateWithLifecycle().value.account
    val start = when {
        account?.needsName == true -> SignInPhase.NAME
        else -> SignInPhase.CHOOSE
    }
    var phase by rememberSaveable { mutableStateOf(start) }
    var email by rememberSaveable { mutableStateOf("") }
    var code by rememberSaveable { mutableStateOf("") }
    var name by rememberSaveable { mutableStateOf(core.people.value.account?.displayName.orEmpty()) }
    // Not saved: the coroutine sets this state object, so a restored `true` would keep the buttons off for good.
    var isWorking by remember { mutableStateOf(false) }
    var error by rememberSaveable { mutableStateOf<SignInError?>(null) }
    var nameError by rememberSaveable { mutableStateOf(false) }

    fun signedIn() {
        if (core.people.value.account?.needsName == true) phase = SignInPhase.NAME else onDone()
    }

    fun work(block: suspend () -> Unit) {
        if (isWorking) return
        isWorking = true
        error = null
        core.services.scope.launch {
            block()
            isWorking = false
        }
    }

    val working = if (isWorking) stringResource(R.string.partner_saving) else null
    when (phase) {
        SignInPhase.CHOOSE, SignInPhase.CODE_SENT -> {
            Text(stringResource(R.string.partner_pairing_needs_an_account_so_your_partner), style = LoggoutType.headline)
            Text(stringResource(R.string.partner_our_server_stores_for_pairing), color = LoggoutTheme.colors.textSecondary)
            error?.let { StatusBanner(BannerKind.Error, signInErrorText(it)) }
            // CORE GAP: no Google ID token source in this build (Credential Manager); never a fake sign-in.
            PrimaryButton(stringResource(R.string.android_google_continue), {}, enabled = false)
            Text(stringResource(R.string.partner_android_google_not_ready), color = LoggoutTheme.colors.textSecondary)
            if (core.accounts.supportsEmailCode) {
                Text(stringResource(R.string.partner_or), color = LoggoutTheme.colors.textSecondary)
                LoggoutTextField(
                    email, { email = it.trim() }, stringResource(R.string.partner_email),
                    placeholder = stringResource(R.string.partner_you_example_com),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
                )
                if (phase == SignInPhase.CHOOSE) {
                    SecondaryButton(stringResource(R.string.partner_android_send_code), {
                        work {
                            val failed = core.accounts.sendEmailCode(email).errorOrNull
                            if (failed == null) phase = SignInPhase.CODE_SENT else error = failed
                        }
                    }, enabled = '@' in email && !isWorking, loadingText = working)
                } else {
                    Text(stringResource(R.string.partner_android_code_sent, email))
                    LoggoutTextField(
                        code, { code = it.filter(Char::isDigit) }, stringResource(R.string.partner_android_code_label),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
                    )
                    PrimaryButton(stringResource(R.string.partner_android_sign_in), {
                        work {
                            val failed = core.accounts.signInWithEmailCode(email, code).errorOrNull
                            if (failed == null) signedIn() else error = failed
                        }
                    }, enabled = code.isNotEmpty() && !isWorking, loadingText = working)
                }
            }
        }
        SignInPhase.NAME -> {
            Text(stringResource(R.string.partner_what_should_your_partner_see), style = LoggoutType.headline)
            val length = name.trim().codePointCount(0, name.trim().length)
            LoggoutTextField(
                name, { name = it.take(MAX_NAME + 10) }, stringResource(R.string.partner_your_name),
                counter = FieldCounter(
                    stringResource(R.string.common_x_x_3, length.toString(), MAX_NAME.toString()),
                    stringResource(R.string.partner_android_name_count, length, MAX_NAME),
                ),
                error = if (nameError) stringResource(R.string.common_that_name_cant_be_used_pick_another) else null,
            )
            Text(stringResource(R.string.partner_this_is_the_name_others_see_use), color = LoggoutTheme.colors.textSecondary)
            error?.let { StatusBanner(BannerKind.Error, signInErrorText(it)) }
            PrimaryButton(stringResource(R.string.common_continue), {
                work {
                    when (val failed = core.accounts.setDisplayName(name.trim()).errorOrNull) {
                        null -> onDone()
                        PartnerError.NameNotAllowed -> nameError = true
                        else -> error = if (failed == PartnerError.Offline) SignInError.OFFLINE else SignInError.FAILED
                    }
                }
            }, enabled = isDisplayName(name.trim()) && !isWorking, loadingText = working)
        }
    }
}

private const val MAX_NAME = 30

/** P2-Error. A wrong code has its own words; offline and the rest say the same, as the iPhone does. */
@Composable
private fun signInErrorText(error: SignInError): String = when (error) {
    SignInError.CODE_REFUSED -> stringResource(R.string.common_that_code_doesnt_work_ask_for_a)
    SignInError.OFFLINE, SignInError.TOO_MANY_TRIES, SignInError.FAILED ->
        stringResource(R.string.partner_couldnt_sign_in_check_your_connection_and)
}
