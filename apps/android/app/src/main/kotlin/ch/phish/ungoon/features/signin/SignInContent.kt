package ch.phish.ungoon.features.signin

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.FieldCounter
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType

/** [isGoogleSetUp] false: the button stays disabled and says why. [showsEmailCode]: debug builds on the test stack. */
data class SignInLook(val isGoogleSetUp: Boolean, val showsEmailCode: Boolean)

class SignInActions(
    val google: () -> Unit = {},
    val email: (String) -> Unit = {},
    val sendCode: () -> Unit = {},
    val code: (String) -> Unit = {},
    val signIn: () -> Unit = {},
    val changeEmail: () -> Unit = {},
    val name: (String) -> Unit = {},
    val saveName: () -> Unit = {},
)

/**
 * P2 for Android, inside a screen of the caller: Google first, the email code only in debug builds (conflict 5).
 * Stateless; [SignInPanel] wires it to a [SignInFlow].
 */
@Composable
fun ColumnScope.SignInContent(state: SignInState, look: SignInLook, actions: SignInActions) {
    val working = if (state.isWorking) stringResource(R.string.onboarding_signing_in) else null
    when (state.step) {
        SignInStep.CHOOSE, SignInStep.DONE -> {
            Text(stringResource(R.string.partner_pairing_needs_an_account_so_your_partner), style = LoggoutType.headline)
            Text(stringResource(R.string.partner_our_server_stores_for_pairing), color = LoggoutTheme.colors.textSecondary)
            PrimaryButton(
                stringResource(R.string.android_google_continue), actions.google,
                enabled = look.isGoogleSetUp && !state.isWorking,
            )
            if (!look.isGoogleSetUp) {
                Text(stringResource(R.string.onboarding_google_not_set_up), color = LoggoutTheme.colors.textSecondary)
            } else {
                Text(
                    stringResource(R.string.android_google_other_account, stringResource(R.string.app_name)),
                    color = LoggoutTheme.colors.textSecondary, style = LoggoutType.subhead,
                )
            }
            if (look.showsEmailCode) {
                Text(stringResource(R.string.partner_or), color = LoggoutTheme.colors.textSecondary)
                Text(stringResource(R.string.onboarding_email_debug_note), style = LoggoutType.subhead)
                LoggoutTextField(
                    state.email, actions.email, stringResource(R.string.partner_email),
                    placeholder = stringResource(R.string.partner_you_example_com),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
                )
                SecondaryButton(
                    stringResource(R.string.onboarding_email_send_code), actions.sendCode,
                    enabled = state.canSendCode, loadingText = working,
                )
            }
        }
        SignInStep.CODE_SENT -> {
            Text(stringResource(R.string.onboarding_email_code_sent, state.email.trim()))
            LoggoutTextField(
                state.code, actions.code, stringResource(R.string.onboarding_email_code_label),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
            )
            PrimaryButton(
                stringResource(R.string.onboarding_sign_in), actions.signIn,
                enabled = state.canSignInWithCode, loadingText = working,
            )
            QuietButton(stringResource(R.string.onboarding_email_change), actions.changeEmail)
        }
        SignInStep.NAME -> {
            Text(stringResource(R.string.partner_what_should_your_partner_see), style = LoggoutType.headline)
            val count = state.name.trim().codePointCount(0, state.name.trim().length)
            LoggoutTextField(
                state.name, actions.name, stringResource(R.string.partner_your_name),
                counter = FieldCounter("$count/$MAX_NAME", stringResource(R.string.common_of_characters, count, MAX_NAME)),
                error = if (count > MAX_NAME) stringResource(R.string.common_that_name_cant_be_used_pick_another) else null,
            )
            Text(
                stringResource(R.string.partner_this_is_the_name_others_see_use),
                color = LoggoutTheme.colors.textSecondary,
            )
            PrimaryButton(
                stringResource(R.string.common_continue), actions.saveName,
                enabled = state.canSaveName, loadingText = working,
            )
        }
    }
    state.problem?.let { StatusBanner(BannerKind.Error, problemText(it)) }
}

@Composable
private fun problemText(problem: SignInProblem): String = when (problem) {
    SignInProblem.CANCELLED -> stringResource(R.string.android_google_cancelled)
    SignInProblem.NO_ACCOUNT -> stringResource(R.string.android_google_no_account)
    SignInProblem.GOOGLE_UNAVAILABLE -> stringResource(R.string.android_google_unavailable)
    SignInProblem.GOOGLE_FAILED -> stringResource(R.string.android_google_failed)
    SignInProblem.OFFLINE, SignInProblem.FAILED ->
        stringResource(R.string.partner_couldnt_sign_in_check_your_connection_and)
    SignInProblem.CODE_REFUSED -> stringResource(R.string.onboarding_code_refused)
    SignInProblem.TOO_MANY -> stringResource(R.string.onboarding_too_many_tries)
    SignInProblem.NAME_REFUSED -> stringResource(R.string.common_that_name_cant_be_used_pick_another)
}

/** The server's limit for a display name (`isDisplayName`). */
private const val MAX_NAME = 30
