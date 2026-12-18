package ch.phish.ungoon.features.squad

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import ch.phish.ungoon.R
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.SquadState
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import java.time.ZoneId

/** K4 · Weekly check-in: Ask, Confirm, Done with the one-time share offer (D5). Always "Weekly check-in". */
class CheckInFlow(private val core: AppCore?, private val session: SquadSession?, phase: Phase = Phase.Ask) {
    sealed interface Phase {
        data object Ask : Phase
        data class Confirm(val answer: SquadCheckInAnswer) : Phase
        data class Saving(val answer: SquadCheckInAnswer) : Phase
        data class Failed(val answer: SquadCheckInAnswer, val error: SquadError) : Phase

        /** [offersShare]: "Let your squad see how your week went?", once ever. */
        data class Done(val answer: SquadCheckInAnswer, val offersShare: Boolean) : Phase

        /** "Yes" failed; the answer itself is saved. */
        data class ShareFailed(val answer: SquadCheckInAnswer, val error: SquadError) : Phase
        data object Sharing : Phase

        /** The screen closes. */
        data object Finished : Phase
    }

    var phase by mutableStateOf(phase)
        private set

    fun choose(answer: SquadCheckInAnswer) {
        phase = Phase.Confirm(answer)
    }

    fun back() {
        phase = Phase.Ask
    }

    fun finish() {
        phase = Phase.Finished
    }

    /** K4 opens: the confirm line needs my switch. */
    suspend fun appear() {
        if (session != null && session.sharing.value == null) session.loadSharing()
    }

    suspend fun save() {
        val answer = when (val now = phase) {
            is Phase.Confirm -> now.answer
            is Phase.Failed -> now.answer
            else -> return
        }
        phase = Phase.Saving(answer)
        val error = session?.checkIn(answer)
        if (error != null) {
            phase = Phase.Failed(answer, error)
            return
        }
        val offers = session?.sharing?.value?.shareAnswer == false && answer.mood != null &&
            core?.device?.snapshot?.squad?.shareOfferShown != true
        // Marked as shown only once the person answers it or closes K4 ([offerSeen]): a screen re-created by the
        // system before that must not lose the one offer for good.
        isOfferPending = offers
        phase = Phase.Done(answer, offers)
    }

    /** The offer is on screen and not answered yet. */
    var isOfferPending = false
        private set

    /** "Yes", "Not now" or K4 closed: the offer counts as shown (once ever, D5). */
    suspend fun offerSeen() {
        if (!isOfferPending) return
        isOfferPending = false
        core?.squads?.shareOfferShown()
    }

    /** "Yes": a failure of either step stays here; "Try again" repeats both (the switch call is idempotent). */
    suspend fun acceptShare() {
        val answer = when (val now = phase) {
            is Phase.Done -> now.answer
            is Phase.ShareFailed -> now.answer
            else -> return
        }
        offerSeen()
        phase = Phase.Sharing
        val error = session?.shareFromNowOn(answer)
        phase = if (error == null) Phase.Finished else Phase.ShareFailed(answer, error)
    }
}

/** Whether K4 can take an answer, from what the app knows of my squad. */
sealed interface CheckInAccess {
    /** Active, or not read yet (the read is under way and K4 asks meanwhile). */
    data object Open : CheckInAccess

    /** Known: no squad, or one still forming (a reminder tapped after leaving). */
    data object NotOpen : CheckInAccess

    /** The squad could not be read (offline, server): say that, never "not open" (wireframes 2.1). */
    data class Unreadable(val error: SquadError) : CheckInAccess
}

fun checkInAccess(state: SquadState): CheckInAccess {
    val overview = state.overview
    val error = state.error
    return when {
        overview != null -> if (overview.phase == SquadPhase.ACTIVE) CheckInAccess.Open else CheckInAccess.NotOpen
        // Signed out counts as no squad, as on K1 (homePhase).
        state.isIn == false || error == SquadError.NotSignedIn -> CheckInAccess.NotOpen
        error != null -> CheckInAccess.Unreadable(error)
        else -> CheckInAccess.Open
    }
}

class CheckInActions(
    val save: () -> Unit = {},
    val acceptShare: () -> Unit = {},
    val openSquad: () -> Unit = {},
    val retry: () -> Unit = {},
)

/** [access] other than Open: no answer can be given here; [isRetrying] while the squad is read again. */
@Composable
fun CheckInContent(
    flow: CheckInFlow,
    sharesAnswer: Boolean?,
    access: CheckInAccess,
    zone: ZoneId,
    frame: SquadFrame,
    actions: CheckInActions,
    isRetrying: Boolean = false,
) {
    SquadScreen(stringResource(R.string.squad_weekly_check_in), frame, isClose = true) {
        val working = stringResource(R.string.squad_android_working)
        when (access) {
            CheckInAccess.Open -> Unit
            CheckInAccess.NotOpen -> {
                Text(stringResource(R.string.squad_android_check_in_not_open))
                PrimaryButton(stringResource(R.string.common_squad), actions.openSquad)
                return@SquadScreen
            }
            is CheckInAccess.Unreadable -> {
                StatusBanner(BannerKind.Error, squadErrorText(access.error, zone))
                PrimaryButton(
                    stringResource(R.string.common_try_again),
                    actions.retry,
                    loadingText = if (isRetrying) working else null,
                )
                SecondaryButton(stringResource(R.string.common_squad), actions.openSquad)
                return@SquadScreen
            }
        }
        when (val phase = flow.phase) {
            CheckInFlow.Phase.Ask -> {
                Text(
                    stringResource(R.string.squad_how_was_your_week),
                    Modifier.semantics { heading() },
                    style = LoggoutType.title,
                )
                SquadCheckInAnswer.entries.forEach { answer ->
                    val spoken = answerSpoken(answer)
                    SecondaryButton(
                        answerTitle(answer),
                        { flow.choose(answer) },
                        Modifier.semantics { contentDescription = spoken },
                    )
                }
            }
            is CheckInFlow.Phase.Confirm, is CheckInFlow.Phase.Saving, is CheckInFlow.Phase.Failed -> {
                val answer = when (phase) {
                    is CheckInFlow.Phase.Confirm -> phase.answer
                    is CheckInFlow.Phase.Saving -> phase.answer
                    else -> (phase as CheckInFlow.Phase.Failed).answer
                }
                Text(answerTitle(answer), style = LoggoutType.title)
                // Read before Save (wireframes K4).
                val mood = answer.mood
                if (sharesAnswer == true && mood != null) {
                    Text(stringResource(R.string.squad_your_squad_will_see_you_checked_in_2, moodName(mood)))
                } else {
                    Text(stringResource(R.string.squad_your_squad_will_see_you_checked_in))
                }
                if (sharesAnswer == true && answer == SquadCheckInAnswer.ROUGH) {
                    Text(
                        stringResource(R.string.squad_theyll_see_it_on_the_squad_screen),
                        color = LoggoutTheme.colors.textSecondary,
                    )
                }
                if (phase is CheckInFlow.Phase.Failed) StatusBanner(BannerKind.Error, squadErrorText(phase.error, zone))
                PrimaryButton(
                    stringResource(R.string.common_save),
                    actions.save,
                    loadingText = if (phase is CheckInFlow.Phase.Saving) working else null,
                )
                SecondaryButton(stringResource(R.string.squad_change_answer), flow::back)
            }
            is CheckInFlow.Phase.Done -> {
                StatusBanner(BannerKind.Success, stringResource(R.string.squad_done_for_this_week))
                if (phase.offersShare) {
                    Text(stringResource(R.string.squad_let_your_squad_see_how_your_week))
                    PrimaryButton(stringResource(R.string.squad_yes), actions.acceptShare)
                    SecondaryButton(stringResource(R.string.common_not_now), flow::finish)
                } else {
                    PrimaryButton(stringResource(R.string.common_done), flow::finish)
                }
            }
            is CheckInFlow.Phase.ShareFailed, CheckInFlow.Phase.Sharing -> {
                StatusBanner(BannerKind.Success, stringResource(R.string.squad_done_for_this_week))
                if (phase is CheckInFlow.Phase.ShareFailed) {
                    StatusBanner(BannerKind.Error, squadErrorText(phase.error, zone))
                }
                PrimaryButton(
                    stringResource(R.string.common_try_again),
                    actions.acceptShare,
                    loadingText = if (phase == CheckInFlow.Phase.Sharing) working else null,
                )
                SecondaryButton(stringResource(R.string.common_not_now), flow::finish)
            }
            CheckInFlow.Phase.Finished -> Unit
        }
    }
}
