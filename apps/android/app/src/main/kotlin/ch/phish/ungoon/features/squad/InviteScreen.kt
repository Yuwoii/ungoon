package ch.phish.ungoon.features.squad

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.squad.SquadInvite
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CodeDisplay
import ch.phish.ungoon.ui.components.IconAction
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.ReflowRow
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import java.time.ZoneId

/** K3 · Squad invite (a clone of P3): Ready, Expired, Full, the 3-open-codes limit, Offline, Error. */
class InviteFlow(private val core: AppCore?, private val session: SquadSession?, phase: Phase = Phase.Creating) {
    sealed interface Phase {
        data object Creating : Phase
        data class Ready(val invite: SquadInvite) : Phase
        data object Expired : Phase
        data object Full : Phase
        data object Limit : Phase
        data object Offline : Phase
        data object Error : Phase
    }

    var phase by mutableStateOf(phase)
        private set
    var didCopy by mutableStateOf(false)
    private var hasAppeared = false

    /**
     * K3 opens: the code of this process while it works and nobody joined since; else a new one, because each open
     * code takes one of the 3 places (D2). K1 may be old, so it is read again first when a code could be reused.
     */
    suspend fun appear() {
        // The flow outlives a rotation (RetainedFlow): a second appear must not make a second code.
        if (hasAppeared || phase != Phase.Creating) return
        hasAppeared = true
        if (session?.invite != null) core?.squads?.refresh()
        val reusable = session?.reusableInvite(core?.squads?.state?.value?.overview)
        if (reusable != null) phase = Phase.Ready(reusable) else create()
    }

    /** "New code". */
    suspend fun create() {
        val session = session ?: return
        phase = Phase.Creating
        didCopy = false
        val made = session.createInvite()
        val invite = made.valueOrNull
        phase = when {
            invite != null -> if (invite.expiresAt > session.now) Phase.Ready(invite) else Phase.Expired
            else -> when (made.errorOrNull) {
                SquadError.SquadFull -> Phase.Full
                SquadError.InviteLimit -> Phase.Limit
                SquadError.Offline -> Phase.Offline
                else -> Phase.Error
            }
        }
    }

    /** K3-Ready turns into K3-Expired when the code runs out while the screen is open. */
    fun checkExpiry() {
        val ready = phase as? Phase.Ready ?: return
        val now = session?.now ?: return
        if (ready.invite.expiresAt <= now) phase = Phase.Expired
    }
}

class InviteActions(
    val copy: (SquadInvite) -> Unit = {},
    val share: (SquadInvite) -> Unit = {},
    val newCode: () -> Unit = {},
)

@Composable
fun InviteContent(flow: InviteFlow, zone: ZoneId, frame: SquadFrame, actions: InviteActions) {
    SquadScreen(stringResource(R.string.squad_invite_to_the_squad), frame) {
        when (val phase = flow.phase) {
            InviteFlow.Phase.Creating -> LoadingRow(stringResource(R.string.common_making_your_invite))
            is InviteFlow.Phase.Ready -> {
                CodeDisplay(phase.invite.displayCode)
                ReflowRow(
                    leading = {
                        Text(
                            stringResource(R.string.common_works_once_until, dayTime(phase.invite.expiresAt, zone)),
                            color = LoggoutTheme.colors.textSecondary,
                        )
                    },
                    trailing = {
                        val label = stringResource(if (flow.didCopy) R.string.squad_copied else R.string.common_copy_code)
                        val icon = if (flow.didCopy) R.drawable.ic_check else R.drawable.ic_copy
                        IconAction(icon, label, { actions.copy(phase.invite) })
                    },
                )
                PrimaryButton(stringResource(R.string.squad_share), { actions.share(phase.invite) })
                // A fresh code, e.g. when this one was already used (codes work once, SQ-2).
                SecondaryButton(stringResource(R.string.squad_new_code), actions.newCode)
            }
            InviteFlow.Phase.Expired -> {
                Text(stringResource(R.string.squad_this_code_has_expired))
                PrimaryButton(stringResource(R.string.squad_new_code), actions.newCode)
            }
            InviteFlow.Phase.Full -> Text(squadErrorText(SquadError.SquadFull, zone))
            InviteFlow.Phase.Limit -> Text(squadErrorText(SquadError.InviteLimit, zone))
            InviteFlow.Phase.Offline, InviteFlow.Phase.Error -> {
                val text = if (phase == InviteFlow.Phase.Offline) {
                    R.string.squad_youre_offline
                } else {
                    R.string.squad_couldnt_make_an_invite_try_again
                }
                StatusBanner(BannerKind.Error, stringResource(text))
                PrimaryButton(stringResource(R.string.common_try_again), actions.newCode)
            }
        }
    }
}
