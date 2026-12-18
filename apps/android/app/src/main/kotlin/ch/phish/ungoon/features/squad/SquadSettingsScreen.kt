package ch.phish.ungoon.features.squad

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import ch.phish.ungoon.R
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.data.squad.SquadSharing
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.LoggoutDialog
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.SwitchRow
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.Spacing
import java.time.ZoneId

/** K6 · Squad settings: Default, ConfirmLeave, ConfirmLeaveOwner. The switches come from [SquadSession.sharing]. */
class SettingsFlow(private val session: SquadSession?, phase: Phase = Phase.Settings) {
    enum class Phase { Settings, ConfirmLeave, Left }

    var phase by mutableStateOf(phase)
        private set
    var error by mutableStateOf<SquadError?>(null)
    var mailFailed by mutableStateOf(false)
    var isWorking by mutableStateOf(false)
        private set

    suspend fun appear() {
        if (session == null || session.sharing.value != null) return
        error = session.loadSharing()
    }

    suspend fun setStreak(on: Boolean) = work { session?.setSharing(streak = on) }

    /** Off clears my stored mood of this and last week at once (SQ-8, on the server). */
    suspend fun setAnswer(on: Boolean) = work { session?.setSharing(answer = on) }

    fun askLeave() {
        phase = Phase.ConfirmLeave
    }

    fun cancelLeave() {
        phase = Phase.Settings
    }

    /** SQ-10: silent and immediate. */
    suspend fun leave() = work {
        session?.leave().also { if (it == null) phase = Phase.Left else phase = Phase.Settings }
    }

    private suspend fun work(action: suspend () -> SquadError?) {
        if (isWorking) return
        isWorking = true
        try {
            error = action()
        } finally {
            isWorking = false
        }
    }
}

class SettingsActions(
    val setStreak: (Boolean) -> Unit = {},
    val setAnswer: (Boolean) -> Unit = {},
    val report: () -> Unit = {},
    val leave: () -> Unit = {},
)

@Composable
fun SquadSettingsContent(
    flow: SettingsFlow,
    sharing: SquadSharing?,
    overview: SquadOverview?,
    zone: ZoneId,
    frame: SquadFrame,
    actions: SettingsActions,
) {
    var showsList by rememberSaveable { mutableStateOf(false) }
    SquadScreen(stringResource(R.string.squad_squad_settings), frame) {
        flow.error?.let { StatusBanner(BannerKind.Error, squadErrorText(it, zone)) }
        if (flow.mailFailed) {
            StatusBanner(BannerKind.Error, stringResource(R.string.squad_couldnt_open_a_mail_app_write_to, SquadReport.ADDRESS))
        }
        // Unknown switches show the server's default and stay off-limits until read: never a guessed write.
        val enabled = sharing != null && !flow.isWorking
        CardList(
            listOf(
                {
                    SwitchRow(
                        stringResource(R.string.squad_share_my_streak),
                        sharing?.shareStreak ?: true,
                        actions.setStreak,
                        enabled = enabled,
                    )
                },
                {
                    SwitchRow(
                        stringResource(R.string.squad_let_my_squad_see_my_weekly_answer),
                        sharing?.shareAnswer ?: false,
                        actions.setAnswer,
                        enabled = enabled,
                    )
                },
            ),
        )
        val expanded = stringResource(if (showsList) R.string.squad_android_expanded else R.string.squad_android_collapsed)
        CardList(
            listOfNotNull(
                {
                    SettingRow(
                        stringResource(R.string.squad_what_your_squad_sees),
                        Modifier.semantics { stateDescription = expanded },
                        onClick = { showsList = !showsList },
                    )
                },
                if (showsList) {
                    { SquadSharedList(null, Modifier.padding(Spacing.m)) }
                } else {
                    null
                },
            ),
        )
        CardList(
            listOf(
                { SettingRow(stringResource(R.string.common_report_a_problem), onClick = actions.report) },
                {
                    SettingRow(
                        stringResource(R.string.squad_leave_the_squad),
                        destructive = true,
                        onClick = flow::askLeave,
                    )
                },
            ),
        )
    }
    if (flow.phase == SettingsFlow.Phase.ConfirmLeave) {
        // K6-ConfirmLeave / -LeaveOwner: nobody is told (SQ-10).
        LoggoutDialog(
            leaveTitle(overview),
            leaveMessage(overview),
            confirm = UiAction(stringResource(R.string.squad_leave), actions.leave),
            dismiss = UiAction(stringResource(R.string.common_cancel), flow::cancelLeave),
            destructive = true,
        )
    }
}
