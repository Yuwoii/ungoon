package ch.phish.ungoon.features.partner

import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.data.partner.InviteCode
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.squad.InviteLookup
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.features.squad.SquadHome
import ch.phish.ungoon.features.signin.SignInPanel
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.PrePromptTrigger
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CompactButton
import ch.phish.ungoon.ui.components.CompactButtonRow
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.launch

internal sealed interface AcceptStep {
    data object SignIn : AcceptStep
    data object Entry : AcceptStep

    /** P4-Confirm. */
    data class Confirm(val inviter: String) : AcceptStep

    /** P4-Squad: the same field takes squad codes (SQ-3). */
    data class Squad(val inviter: String) : AcceptStep
}

/** Keeps the step over a rotation or process death: kind and inviter name only. */
internal val AcceptStepSaver = Saver<AcceptStep, List<String>>(
    save = { step ->
        when (step) {
            AcceptStep.SignIn -> arrayListOf("signIn")
            AcceptStep.Entry -> arrayListOf("entry")
            is AcceptStep.Confirm -> arrayListOf("confirm", step.inviter)
            is AcceptStep.Squad -> arrayListOf("squad", step.inviter)
        }
    },
    restore = { saved ->
        when (saved.first()) {
            "signIn" -> AcceptStep.SignIn
            "confirm" -> AcceptStep.Confirm(saved[1])
            "squad" -> AcceptStep.Squad(saved[1])
            else -> AcceptStep.Entry
        }
    },
)

/** P4 · Accept invite (PA-2, PA-3, PA-6). The code is typed or pasted here and never leaves this screen's state. */
@Composable
internal fun AcceptScreen(core: AppCore, nav: NavController) {
    PrivateScreen()
    HoldQuestions(core)
    val context = LocalContext.current
    val resources = LocalResources.current
    val account = core.people.collectAsStateWithLifecycle().value.account
    // Saved, so a rotation keeps the typed code and the step. The window is FLAG_SECURE and saved state stays on
    // the phone. `isWorking` is not saved: its coroutine sets the old state, a restored `true` would never clear.
    var step by rememberSaveable(stateSaver = AcceptStepSaver) {
        mutableStateOf(if (account == null || account.needsName) AcceptStep.SignIn else AcceptStep.Entry)
    }
    var code by rememberSaveable { mutableStateOf("") }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    var isWorking by remember { mutableStateOf(false) }
    var showsNoCodeHint by rememberSaveable { mutableStateOf(false) }

    fun work(block: suspend () -> Unit) {
        if (isWorking) return
        isWorking = true
        error = null
        core.services.scope.launch {
            block()
            isWorking = false
        }
    }

    fun lookUp() = work {
        val partnerLookup = core.partners.lookUp(InviteCode.normalise(code))
        val failed = partnerLookup.errorOrNull
        if (failed == null) {
            step = AcceptStep.Confirm(partnerLookup.valueOrNull.orEmpty())
            return@work
        }
        // Wrong, used and expired codes read the same (PA-2); only then can it be a squad's code.
        if (failed == PartnerError.InvalidCode) {
            when (val squad = core.squads.lookUpInvite(InviteCode.normalise(code)).valueOrNull) {
                is InviteLookup.Squad -> step = AcceptStep.Squad(squad.inviterName)
                is InviteLookup.SquadWhileInSquad ->
                    error = resources.getString(R.string.squad_youre_already_in_a_squad_leave_it)
                else -> error = context.partnerErrorText(failed)
            }
        } else {
            error = context.partnerErrorText(failed)
        }
    }

    val title = when (val now = step) {
        AcceptStep.SignIn -> stringResource(R.string.common_sign_in_to_pair)
        AcceptStep.Entry -> stringResource(R.string.common_enter_a_code)
        is AcceptStep.Confirm -> stringResource(R.string.partner_be_s_partner, now.inviter)
        is AcceptStep.Squad -> stringResource(R.string.squad_join_a_squad)
    }
    val working = if (isWorking) stringResource(R.string.partner_saving) else null
    LoggoutScreen(title, helpAction(nav), leave = closeAction(nav)) {
        when (val now = step) {
            AcceptStep.SignIn -> SignInPanel(core) { step = AcceptStep.Entry }
            AcceptStep.Entry -> CodeEntry(code, error, isWorking, onCode = {
                code = it
                error = null
            }, onPaste = {
                context.pastedCode()?.let { pasted ->
                    code = pasted
                    error = null
                }
            }, onContinue = ::lookUp, noCode = NoCode(showsNoCodeHint) { showsNoCodeHint = true })
            is AcceptStep.Confirm -> {
                Text(stringResource(R.string.partner_youll_get_s_unlock_requests_hard_moment, now.inviter))
                error?.let { StatusBanner(BannerKind.Error, it) }
                PrimaryButton(stringResource(R.string.partner_yes_im_in), {
                    work {
                        val failed = core.partners.accept(InviteCode.normalise(code)).errorOrNull
                        if (failed != null) {
                            error = context.partnerErrorText(failed)
                            return@work
                        }
                        // Mutual now: I have a partner too, and my states go out at once (PA-3).
                        core.partners.refresh()
                        core.notifications.offerPrePrompt(PrePromptTrigger.PARTNER)
                        nav.popIfAt<AcceptInvite>()
                    }
                }, enabled = !isWorking, loadingText = working)
                SecondaryButton(stringResource(R.string.common_no), {
                    code = ""
                    step = AcceptStep.Entry
                }, enabled = !isWorking)
            }
            is AcceptStep.Squad -> {
                Text(stringResource(R.string.squad_invites_you_to_their_squad, now.inviter), style = LoggoutType.headline)
                SquadWillSee()
                error?.let { StatusBanner(BannerKind.Error, it) }
                PrimaryButton(stringResource(R.string.squad_join), {
                    work {
                        when (core.squads.join(InviteCode.normalise(code)).errorOrNull) {
                            null -> {
                                core.notifications.offerPrePrompt(PrePromptTrigger.SQUAD)
                                nav.navigate(SquadHome) { popUpTo<AcceptInvite> { inclusive = true } }
                            }
                            SquadError.Offline -> error = resources.getString(R.string.squad_youre_offline_squads_need_a_connection)
                            else -> error = resources.getString(R.string.common_that_code_doesnt_work_ask_for_a)
                        }
                    }
                }, enabled = !isWorking, loadingText = working)
                SecondaryButton(stringResource(R.string.common_no), {
                    code = ""
                    step = AcceptStep.Entry
                }, enabled = !isWorking)
            }
        }
    }
}

/** P4-Entry "I don't have a code yet ›": [isShown] = its hint is on screen. */
internal class NoCode(val isShown: Boolean, val tap: () -> Unit)

/** P4-Entry: shown as `K7P2-XQ9M`; a whole pasted message still gives its code (`InviteCode.extract`). */
@Composable
internal fun ColumnScope.CodeEntry(
    code: String,
    error: String?,
    isWorking: Boolean,
    onCode: (String) -> Unit,
    onPaste: () -> Unit,
    onContinue: () -> Unit,
    noCode: NoCode? = null,
) {
    Text(stringResource(R.string.partner_got_a_code_from_a_friend), style = LoggoutType.headline)
    LoggoutTextField(
        code,
        { onCode(InviteCode.display(InviteCode.extract(it))) },
        stringResource(R.string.common_invite_code_8_characters),
        placeholder = "K7P2-XQ9M",
        error = error,
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false),
    )
    // Read only on this tap, never when the screen opens (ON-8).
    CompactButtonRow { CompactButton(stringResource(R.string.partner_android_paste), onPaste) }
    if (noCode != null) {
        if (noCode.isShown) {
            // Where the code comes from; the field stays, so a code that arrives later can still be typed here.
            StatusBanner(
                BannerKind.Info,
                stringResource(R.string.onboarding_ask_your_friend_to_send_you_their, stringResource(R.string.app_name)),
            )
        } else {
            QuietButton(stringResource(R.string.partner_i_dont_have_a_code_yet) + " ›", noCode.tap)
        }
    }
    val working = if (isWorking) stringResource(R.string.partner_loading) else null
    PrimaryButton(
        stringResource(R.string.common_continue),
        onContinue,
        enabled = InviteCode.isComplete(InviteCode.normalise(code)) && !isWorking,
        loadingText = working,
    )
}

private fun Context.pastedCode(): String? {
    val clip = getSystemService(ClipboardManager::class.java)?.primaryClip ?: return null
    val text = (0 until clip.itemCount).firstNotNullOfOrNull { index ->
        clip.getItemAt(index).coerceToText(this)?.toString()?.takeIf { it.isNotBlank() }
    } ?: return null
    return InviteCode.display(InviteCode.extract(text))
}
