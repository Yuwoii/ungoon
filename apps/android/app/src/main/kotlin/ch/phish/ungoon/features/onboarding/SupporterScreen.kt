package ch.phish.ungoon.features.onboarding

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardCapitalization
import ch.phish.ungoon.R
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

class SupporterActions(
    val type: (String) -> Unit = {},
    val paste: () -> Unit = {},
    val next: () -> Unit = {},
    val noCode: () -> Unit = {},
    val haveCode: () -> Unit = {},
    val accept: () -> Unit = {},
    val decline: () -> Unit = {},
    val retryFinish: () -> Unit = {},
    /** "No code yet?" -> "Back to Home": ends the first run and shows Home. */
    val backToHome: () -> Unit = {},
    val leave: () -> Unit = {},
)

/**
 * FL-09b: P4-Entry (field + Paste + "I don't have a code yet"), P2 when signed out ([signIn]), P4-Confirm, and the
 * no-code page. Never asks for an Android permission (ON-8). Sign-in screens carry no "Get help" (component rule).
 */
@Composable
fun SupporterScreen(state: SupporterState, actions: SupporterActions, signIn: @Composable ColumnScope.() -> Unit) {
    val title = when (state.step) {
        SupporterStep.SIGN_IN -> stringResource(R.string.common_sign_in_to_pair)
        SupporterStep.CONFIRM -> stringResource(R.string.partner_be_s_partner, state.inviter.orEmpty())
        else -> stringResource(R.string.common_enter_a_code)
    }
    LoggoutScreen(title, help = null, leave = LeaveAction(stringResource(R.string.common_back), onClick = actions.leave)) {
        when (state.step) {
            SupporterStep.ENTRY, SupporterStep.DONE -> Entry(state, actions)
            SupporterStep.NO_CODE -> NoCode(state, actions)
            SupporterStep.SIGN_IN -> signIn()
            SupporterStep.CONFIRM -> Confirm(state, actions)
        }
    }
}

@Composable
private fun ColumnScope.Entry(state: SupporterState, actions: SupporterActions) {
    // A neutral "Loading…" while the code is looked up; there is no unlock request here.
    val checking = if (state.isWorking) stringResource(R.string.partner_loading) else null
    Text(stringResource(R.string.partner_got_a_code_from_a_friend))
    LoggoutTextField(
        state.code, actions.type, stringResource(R.string.common_invite_code_8_characters),
        placeholder = "K7P2-XQ9M",
        error = state.error?.let { partnerErrorText(it) },
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false),
    )
    // Reads the clipboard only on this tap (Android shows its own note).
    SecondaryButton(stringResource(R.string.onboarding_paste), actions.paste)
    QuietButton(stringResource(R.string.partner_i_dont_have_a_code_yet), actions.noCode)
    PrimaryButton(stringResource(R.string.common_continue), actions.next, enabled = state.canContinue, loadingText = checking)
}

@Composable
private fun ColumnScope.Confirm(state: SupporterState, actions: SupporterActions) {
    val name = state.inviter.orEmpty()
    Text(stringResource(R.string.partner_youll_get_s_unlock_requests_hard_moment, name))
    if (state.notStored) {
        StatusBanner(BannerKind.Error, stringResource(R.string.common_couldnt_save_it_try_again))
        PrimaryButton(stringResource(R.string.common_try_again), actions.retryFinish)
        return
    }
    val joining = if (state.isWorking) stringResource(R.string.partner_yes_im_in) else null
    PrimaryButton(stringResource(R.string.partner_yes_im_in), actions.accept, loadingText = joining)
    SecondaryButton(stringResource(R.string.common_no), actions.decline, enabled = !state.isWorking)
}

@Composable
private fun ColumnScope.NoCode(state: SupporterState, actions: SupporterActions) {
    Text(stringResource(R.string.onboarding_no_code_yet), style = ch.phish.ungoon.ui.theme.LoggoutType.headline)
    Text(stringResource(R.string.onboarding_ask_your_friend_to_send_you_their, stringResource(R.string.app_name)))
    Text(
        stringResource(R.string.onboarding_the_code_has_8_characters_and_works),
        color = LoggoutTheme.colors.textSecondary,
    )
    if (state.notStored) StatusBanner(BannerKind.Error, stringResource(R.string.common_couldnt_save_it_try_again))
    val going = if (state.isWorking) stringResource(R.string.partner_loading) else null
    PrimaryButton(stringResource(R.string.onboarding_back_to_home), actions.backToHome, loadingText = going)
    SecondaryButton(stringResource(R.string.onboarding_i_have_a_code_now), actions.haveCode, enabled = !state.isWorking)
}

/** P4's errors in the words of the iPhone app. A raw code is never shown. */
@Composable
internal fun partnerErrorText(error: PartnerError): String = when (error) {
    PartnerError.InvalidCode -> stringResource(R.string.common_that_code_doesnt_work_ask_for_a)
    PartnerError.OwnInvite -> stringResource(R.string.common_thats_your_own_invite_send_it_to)
    is PartnerError.AlreadyPaired -> stringResource(R.string.common_already_has_a_partner_they_can_unpair, error.name)
    PartnerError.PartnerCap -> stringResource(R.string.common_youre_already_partner_for_5_people_the)
    PartnerError.AlreadyMutual -> stringResource(R.string.common_you_already_look_out_for_each_other)
    PartnerError.Offline -> stringResource(R.string.common_youre_offline_partner_features_need_a_connection)
    PartnerError.NotSignedIn -> stringResource(R.string.common_sign_in_to_pair_first)
    is PartnerError.RateLimited -> stringResource(R.string.common_too_many_tries_try_again_at, timeOf(error.retryAt))
    else -> stringResource(R.string.common_that_didnt_work_try_again_in_a)
}

private fun timeOf(at: Instant): String =
    DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).format(at.atZone(ZoneId.systemDefault()))
