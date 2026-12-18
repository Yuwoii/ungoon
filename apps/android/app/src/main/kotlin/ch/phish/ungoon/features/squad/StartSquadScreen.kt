package ch.phish.ungoon.features.squad

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import java.time.ZoneId

/** K2 · Start a squad: Explain, NeedsAccount, Creating (+ the failure). The account is read from the app state. */
class StartFlow(private val session: SquadSession?, phase: Phase = Phase.Explain) {
    sealed interface Phase {
        data object Explain : Phase
        data object Creating : Phase
        data class Failed(val error: SquadError) : Phase

        /** Created: the screen closes onto K1-Forming. */
        data object Done : Phase
    }

    var phase by mutableStateOf(phase)
        private set

    suspend fun start() {
        if (phase == Phase.Creating) return
        phase = Phase.Creating
        val error = session?.create()
        phase = if (error == null) Phase.Done else Phase.Failed(error)
    }
}

@Composable
fun StartSquadContent(
    flow: StartFlow,
    isSignedIn: Boolean,
    zone: ZoneId,
    frame: SquadFrame,
    onStart: () -> Unit,
    onSignIn: () -> Unit,
) {
    SquadScreen(stringResource(R.string.common_start_a_squad), frame, isClose = true) {
        val phase = flow.phase
        when {
            // K2-NeedsAccount → P2, then back here (ON-5).
            !isSignedIn -> {
                Text(stringResource(R.string.common_a_squad_needs_an_account_so_your))
                PrimaryButton(stringResource(R.string.squad_sign_in_to_continue), onSignIn)
            }
            phase == StartFlow.Phase.Creating || phase == StartFlow.Phase.Done ->
                LoadingRow(stringResource(R.string.squad_starting_your_squad))
            else -> {
                SquadSharedList(stringResource(R.string.squad_your_squad_sees))
                SquadHonestLines()
                if (phase is StartFlow.Phase.Failed) StatusBanner(BannerKind.Error, squadErrorText(phase.error, zone))
                PrimaryButton(stringResource(R.string.common_start_a_squad), onStart)
            }
        }
    }
}
