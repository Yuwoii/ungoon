package ch.phish.ungoon.features.unlock

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.UnlockRequestLimit
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.SendProblem

/**
 * S8 · Ask the partner to unlock (UR-1, UR-4, UR-5, PR-1, PR-2). Only the module, its level, the minutes and a preset
 * reason go out; there is no free text. A request that cannot go out now is **never kept for later**: offline means
 * "not sent", and "Try again" sends once more.
 */
class AskPartnerModel(private val core: AppCore, val slot: ModuleSlot) {
    sealed interface Phase {
        data object Compose : Phase
        data object Sending : Phase
        data class LimitReached(val limit: UnlockRequestLimit) : Phase
        data object Offline : Phase
        data object Failed : Phase

        /** Gone on to S9. */
        data object Sent : Phase
    }

    var phase: Phase by mutableStateOf(core.unlocks.limit?.let(Phase::LimitReached) ?: Phase.Compose)
        private set

    var minutes by mutableStateOf(RuleConstants.UNLOCK_DEFAULT_MINUTES)
        private set

    var reason: UnlockPresetReason? by mutableStateOf(null)
        private set

    val durations: List<Int> = RuleConstants.unlockDurationsMinutes

    val stateId: String
        get() = when (phase) {
            Phase.Compose -> "S8-Compose"
            Phase.Sending -> "S8-Sending"
            is Phase.LimitReached -> "S8-LimitReached"
            Phase.Offline -> "S8-Offline"
            Phase.Failed -> "S8-Error"
            Phase.Sent -> "S9-Waiting"
        }

    val canSend: Boolean get() = phase == Phase.Compose && minutes in durations

    /** The partner sees the module only with my consent (PA-8); otherwise "a module". */
    val showsKind: Boolean get() = core.consent.showsKinds

    fun choose(value: Int) {
        if (phase == Phase.Compose && value in durations) minutes = value
    }

    fun toggle(value: UnlockPresetReason) {
        if (phase == Phase.Compose) reason = if (reason == value) null else value
    }

    /** "Send", and "Try again" after Offline or Failed. True: sent, show S9. */
    suspend fun send(): Boolean {
        if (phase != Phase.Compose && phase != Phase.Offline && phase != Phase.Failed) return false
        phase = Phase.Sending
        phase = when (val result = core.unlocks.send(slot, minutes, reason)) {
            is Outcome.Success -> Phase.Sent
            is Outcome.Refused -> when (val problem = result.error) {
                is SendProblem.LimitReached -> Phase.LimitReached(problem.limit)
                SendProblem.Offline -> Phase.Offline
                SendProblem.Failed, SendProblem.NotAvailable -> Phase.Failed
            }
        }
        return phase == Phase.Sent
    }
}
