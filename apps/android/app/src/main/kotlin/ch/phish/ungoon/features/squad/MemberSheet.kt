package ch.phish.ungoon.features.squad

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.squad.SquadMemberSummary
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.DestructiveButton
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import java.time.ZoneId

/** K5 · Member sheet: Default, CheerSent, CheerLimit, ConfirmRemove, ConfirmBlock, then Leave after a block. */
class MemberFlow(
    private val core: AppCore?,
    private val session: SquadSession?,
    val member: SquadMemberSummary,
    val overview: SquadOverview?,
    phase: Phase = Phase.Actions,
    notice: Notice? = null,
) {
    enum class Phase { Actions, ConfirmRemove, ConfirmBlock, Blocked, ConfirmLeave, Closed }

    sealed interface Notice {
        data object CheerSent : Notice
        data object CheerLimit : Notice
        data class Failed(val error: SquadError) : Notice
        data object MailFailed : Notice
    }

    var phase by mutableStateOf(phase)
        private set
    var notice by mutableStateOf(notice ?: if (session?.canCheer(member) == false) Notice.CheerLimit else null)
    var isWorking by mutableStateOf(false)
        private set

    /** "Remove" only for the owner (SQ-11). */
    val canRemove: Boolean get() = overview?.me?.role == ch.phish.ungoon.core.squads.SquadRole.OWNER && !member.isMe
    val canCheer: Boolean get() = notice != Notice.CheerSent && notice != Notice.CheerLimit

    suspend fun cheer() = work {
        val error = session?.cheer(member)
        notice = when {
            error == null -> Notice.CheerSent
            error == SquadError.CheerLimit && !session.canCheer(member) -> Notice.CheerLimit
            else -> Notice.Failed(error)
        }
    }

    fun askRemove() { if (canRemove) phase = Phase.ConfirmRemove }
    fun askBlock() { phase = Phase.ConfirmBlock }
    fun cancel() { phase = if (phase == Phase.ConfirmLeave) Phase.Blocked else Phase.Actions }
    fun askLeave() { if (phase == Phase.Blocked) phase = Phase.ConfirmLeave }
    fun mailFailed() { notice = Notice.MailFailed }

    suspend fun confirmRemove() = work {
        val error = core?.squads?.remove(member.id)?.errorOrNull
        if (error == null) phase = Phase.Closed else fail(Phase.Actions, error)
    }

    /** SQ-12: the blocked person is not told; then the sheet offers leaving. */
    suspend fun confirmBlock() = work {
        val error = core?.squads?.block(member.id)?.errorOrNull
        if (error == null) phase = Phase.Blocked else fail(Phase.Actions, error)
    }

    suspend fun leave() = work {
        val error = session?.leave()
        if (error == null) phase = Phase.Closed else fail(Phase.Blocked, error)
    }

    private fun fail(back: Phase, error: SquadError) {
        phase = back
        notice = Notice.Failed(error)
    }

    private suspend fun work(action: suspend () -> Unit) {
        if (isWorking) return
        isWorking = true
        try {
            action()
        } finally {
            isWorking = false
        }
    }
}

/** What K5's buttons do; each starts its work outside the sheet ([MemberFlow] holds the result). */
class MemberActions(
    val cheer: () -> Unit = {},
    val report: () -> Unit = {},
    val confirmRemove: () -> Unit = {},
    val confirmBlock: () -> Unit = {},
    val leave: () -> Unit = {},
)

@Composable
fun memberSheetTitle(flow: MemberFlow): String = when (flow.phase) {
    MemberFlow.Phase.ConfirmRemove -> stringResource(R.string.squad_remove_x, flow.member.displayName)
    MemberFlow.Phase.ConfirmBlock -> stringResource(R.string.squad_block_x, flow.member.displayName)
    MemberFlow.Phase.ConfirmLeave -> leaveTitle(flow.overview)
    else -> flow.member.displayName
}

/** The inside of the K5 sheet, below its title. */
@Composable
fun ColumnScope.MemberSheetBody(flow: MemberFlow, zone: ZoneId, actions: MemberActions) {
    val name = flow.member.displayName
    val working = if (flow.isWorking) stringResource(R.string.squad_android_working) else null
    val notice = flow.notice?.let { noticeText(it, name, zone) }
    when (flow.phase) {
        MemberFlow.Phase.Actions, MemberFlow.Phase.Closed -> {
            if (notice != null) {
                val kind = if (flow.notice == MemberFlow.Notice.CheerSent) BannerKind.Success else BannerKind.Info
                StatusBanner(kind, notice)
            }
            PrimaryButton(stringResource(R.string.squad_cheer), actions.cheer, enabled = flow.canCheer, loadingText = working)
            SecondaryButton(stringResource(R.string.squad_report), actions.report)
            DestructiveButton(stringResource(R.string.squad_block), flow::askBlock)
            if (flow.canRemove) DestructiveButton(stringResource(R.string.squad_remove), flow::askRemove)
        }
        MemberFlow.Phase.ConfirmRemove -> {
            Text(stringResource(R.string.squad_cant_rejoin_this_squad_for_30_days, name))
            DestructiveButton(
                stringResource(R.string.squad_remove), actions.confirmRemove, prominent = true, loadingText = working,
            )
            SecondaryButton(stringResource(R.string.common_cancel), flow::cancel)
        }
        MemberFlow.Phase.ConfirmBlock -> {
            Text(stringResource(R.string.squad_you_cant_join_a_squad_together_any, name))
            DestructiveButton(
                stringResource(R.string.squad_block), actions.confirmBlock, prominent = true, loadingText = working,
            )
            SecondaryButton(stringResource(R.string.common_cancel), flow::cancel)
        }
        MemberFlow.Phase.Blocked -> {
            StatusBanner(BannerKind.Info, stringResource(R.string.squad_is_blocked, name))
            if (notice != null) StatusBanner(BannerKind.Error, notice)
            DestructiveButton(stringResource(R.string.squad_leave_the_squad), flow::askLeave)
        }
        MemberFlow.Phase.ConfirmLeave -> {
            Text(leaveMessage(flow.overview))
            if (notice != null) StatusBanner(BannerKind.Error, notice)
            DestructiveButton(stringResource(R.string.squad_leave), actions.leave, prominent = true, loadingText = working)
            SecondaryButton(stringResource(R.string.common_cancel), flow::cancel)
        }
    }
}

@Composable
private fun noticeText(notice: MemberFlow.Notice, name: String, zone: ZoneId): String = when (notice) {
    MemberFlow.Notice.CheerSent -> stringResource(R.string.squad_cheer_sent_gets_it_this_evening, name)
    MemberFlow.Notice.CheerLimit -> stringResource(R.string.squad_you_already_cheered_today, name)
    is MemberFlow.Notice.Failed -> squadErrorText(notice.error, zone)
    MemberFlow.Notice.MailFailed -> stringResource(R.string.squad_couldnt_open_a_mail_app_write_to, SquadReport.ADDRESS)
}
