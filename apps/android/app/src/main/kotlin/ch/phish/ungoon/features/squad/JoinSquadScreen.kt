package ch.phish.ungoon.features.squad

import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import ch.phish.ungoon.R
import ch.phish.ungoon.data.partner.InviteCode
import ch.phish.ungoon.data.squad.InviteLookup
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CompactButton
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import java.time.ZoneId

/** Join with a code from K1-None: P4-Entry, P4-Squad, P4-InSquad, P4-Error (one error for every bad code, D13). */
class JoinFlow(
    private val core: AppCore?,
    private val session: SquadSession?,
    phase: Phase = Phase.Entry,
    code: String = "",
) {
    sealed interface Phase {
        data object Entry : Phase
        data object Checking : Phase
        data class Confirm(val inviter: String) : Phase
        data class Joining(val inviter: String) : Phase

        /** P4-InSquad, decided on the phone first when it can be (SQ-3). */
        data object InSquad : Phase

        /** A partner code typed here: it belongs to Partner, "I have a code". */
        data class PartnerCode(val inviter: String) : Phase
        data class Failed(val error: SquadError) : Phase

        /** Joined, or "No": the screen closes. */
        data object Done : Phase
    }

    var phase by mutableStateOf(phase)
        private set

    /** As shown: "K7P2-XQ9M". */
    var code by mutableStateOf(code)
        private set

    val canContinue: Boolean
        get() = InviteCode.isComplete(InviteCode.normalise(code)) && (phase == Phase.Entry || phase is Phase.Failed)

    /** Typed or pasted: only the code is kept, whatever came around it. */
    fun input(text: String) {
        code = InviteCode.display(InviteCode.extract(text))
        if (phase is Phase.Failed) phase = Phase.Entry
    }

    suspend fun continueTapped() {
        if (!canContinue) return
        if (core?.squads?.state?.value?.isIn == true) {
            phase = Phase.InSquad
            return
        }
        phase = Phase.Checking
        val found = core?.squads?.lookUpInvite(InviteCode.normalise(code))
        phase = when (val value = found?.valueOrNull) {
            is InviteLookup.Squad -> Phase.Confirm(value.inviterName)
            is InviteLookup.SquadWhileInSquad -> Phase.InSquad
            is InviteLookup.Partner -> Phase.PartnerCode(value.inviterName)
            null -> Phase.Failed(found?.errorOrNull ?: SquadError.Server)
        }
    }

    suspend fun join() {
        val inviter = (phase as? Phase.Confirm)?.inviter ?: return
        phase = Phase.Joining(inviter)
        phase = when (val error = session?.join(InviteCode.normalise(code))) {
            null -> Phase.Done
            SquadError.AlreadyInSquad -> Phase.InSquad
            else -> Phase.Failed(error)
        }
    }

    fun decline() {
        phase = Phase.Done
    }
}

class JoinActions(
    val onContinue: () -> Unit = {},
    val onPaste: () -> Unit = {},
    val onJoin: () -> Unit = {},
    val onSignIn: () -> Unit = {},
)

@Composable
fun JoinSquadContent(flow: JoinFlow, isSignedIn: Boolean, zone: ZoneId, frame: SquadFrame, actions: JoinActions) {
    val phase = flow.phase
    val title = if (phase is JoinFlow.Phase.Confirm || phase is JoinFlow.Phase.Joining) {
        stringResource(R.string.squad_join_a_squad)
    } else {
        stringResource(R.string.common_join_with_a_code)
    }
    SquadScreen(title, frame, isClose = true) {
        if (!isSignedIn) {
            Text(stringResource(R.string.common_a_squad_needs_an_account_so_your))
            PrimaryButton(stringResource(R.string.squad_sign_in_to_continue), actions.onSignIn)
            return@SquadScreen
        }
        when (phase) {
            JoinFlow.Phase.Entry, JoinFlow.Phase.Checking, is JoinFlow.Phase.Failed -> {
                Text(stringResource(R.string.squad_got_a_squad_code_from_a_friend))
                LoggoutTextField(
                    flow.code,
                    flow::input,
                    stringResource(R.string.common_invite_code),
                    placeholder = "K7P2-XQ9M",
                    error = (phase as? JoinFlow.Phase.Failed)?.let { squadErrorText(it.error, zone) },
                    keyboardOptions = KeyboardOptions(
                        capitalization = KeyboardCapitalization.Characters,
                        autoCorrectEnabled = false,
                        keyboardType = KeyboardType.Ascii,
                    ),
                )
                // The clipboard is read only on this tap (ON-8).
                CompactButton(stringResource(R.string.squad_android_paste), actions.onPaste)
                PrimaryButton(
                    stringResource(R.string.common_continue),
                    actions.onContinue,
                    enabled = flow.canContinue,
                    loadingText = if (phase == JoinFlow.Phase.Checking) stringResource(R.string.squad_android_working) else null,
                )
            }
            is JoinFlow.Phase.Confirm, is JoinFlow.Phase.Joining -> {
                val inviter = (phase as? JoinFlow.Phase.Confirm)?.inviter ?: (phase as JoinFlow.Phase.Joining).inviter
                Text(
                    stringResource(R.string.squad_invites_you_to_their_squad, inviter),
                    style = ch.phish.ungoon.ui.theme.LoggoutType.headline,
                )
                SquadSharedList(stringResource(R.string.squad_your_squad_will_see))
                SquadHonestLines()
                PrimaryButton(
                    stringResource(R.string.squad_join),
                    actions.onJoin,
                    loadingText = if (phase is JoinFlow.Phase.Joining) stringResource(R.string.squad_android_working) else null,
                )
                SecondaryButton(stringResource(R.string.common_no), flow::decline)
            }
            JoinFlow.Phase.InSquad ->
                StatusBanner(BannerKind.Error, stringResource(R.string.squad_youre_already_in_a_squad_leave_it))
            is JoinFlow.Phase.PartnerCode -> StatusBanner(
                BannerKind.Info,
                stringResource(R.string.squad_this_is_a_partner_code_from, phase.inviter),
                message = stringResource(R.string.squad_open_it_in_partner_with_i_have),
            )
            JoinFlow.Phase.Done -> Unit
        }
    }
}
