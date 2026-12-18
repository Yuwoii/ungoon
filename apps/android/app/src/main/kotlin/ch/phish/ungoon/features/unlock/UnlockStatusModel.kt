package ch.phish.ungoon.features.unlock

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.state.ApplyResult
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import java.time.Instant

/**
 * S9 · Unlock status (UR-2 … UR-5). The phase comes from the stored request and trusted time; an approval is applied
 * only after the server row was read again (UR-3), never because of a push.
 */
class UnlockStatusModel(private val core: AppCore, val slot: ModuleSlot) {
    enum class Problem {
        /** "Couldn't check with the server. It will try again." What is shown is from before. */
        CHECK_FAILED,

        /** The approval is there but the block did not lift. It stays for its 10 min: "Try again". */
        NOT_OPENED,
        WITHDRAW_OFFLINE,
        WITHDRAW_FAILED,
    }

    var isWorking by mutableStateOf(false)
        private set

    var problem: Problem? by mutableStateOf(null)
        private set

    fun phase(now: Instant): UnlockRequestPhase? = core.unlocks.request(slot)?.phase(now)

    val request get() = core.unlocks.request(slot)

    fun stateId(now: Instant): String = phase(now)?.stateId ?: "S9-Unknown"

    val isLockdown: Boolean get() = core.device.snapshot?.module(slot)?.level == Level.LOCKDOWN

    /** S9-NoAnswer "Lower the level": hidden during a lock period (UR-5) and when the module is gone. */
    fun offersLowerLevel(now: Instant): Boolean {
        val module = core.device.snapshot?.module(slot) ?: return false
        return phase(now) == UnlockRequestPhase.NoAnswer && !module.hasActiveLockPeriod(now)
    }

    /** S9-ApprovalStale "Ask again": only while paired and the module is there. */
    fun offersAskAgain(now: Instant): Boolean =
        phase(now) is UnlockRequestPhase.ApprovalStale && core.people.value.hasPartner &&
            core.device.snapshot?.module(slot) != null

    fun offersGetHelp(now: Instant): Boolean = when (phase(now)) {
        is UnlockRequestPhase.Waiting, UnlockRequestPhase.Denied, UnlockRequestPhase.NoAnswer -> true
        else -> false
    }

    /** "OK" forgets a finished request. */
    fun offersOk(now: Instant): Boolean {
        val phase = phase(now) ?: return true
        return phase.isFinished && !offersGetHelp(now) && !offersAskAgain(now)
    }

    fun offersRetryApply(now: Instant): Boolean =
        phase(now) is UnlockRequestPhase.Approved && problem == Problem.NOT_OPENED && !isWorking

    /** While waiting, every 5 s and on the first show: reads the server row, which also applies an approval. */
    suspend fun refresh() {
        if (isWorking) return
        isWorking = true
        try {
            // Once started, the read and the applying of an approval it finds finish together: the read stores
            // "approved", which ends the polling and may close the screen, and a cancelled apply would leave the
            // module shut until the next return to the app.
            val checked = withContext(NonCancellable) { core.unlocks.check(slot) }
            problem = when {
                checked.errorOrNull != null -> Problem.CHECK_FAILED
                // Still "approved" right after applying: the block did not lift, or the time is not valid yet.
                phase(core.device.now()) is UnlockRequestPhase.Approved -> Problem.NOT_OPENED
                else -> null
            }
        } finally {
            isWorking = false
        }
    }

    suspend fun retryApply() {
        if (isWorking) return
        isWorking = true
        try {
            problem = if (core.unlocks.apply(slot) == ApplyResult.TRY_AGAIN) Problem.NOT_OPENED else null
        } finally {
            isWorking = false
        }
    }

    suspend fun withdraw() {
        if (isWorking || phase(core.device.now()) !is UnlockRequestPhase.Waiting) return
        isWorking = true
        try {
            problem = when (core.unlocks.withdraw(slot)) {
                null -> null
                PartnerError.Offline -> Problem.WITHDRAW_OFFLINE
                else -> Problem.WITHDRAW_FAILED
            }
        } finally {
            isWorking = false
        }
    }

    suspend fun acknowledge() = core.unlocks.acknowledge(slot)

    companion object {
        /** How often S9-Waiting asks the server while it is on screen (a backstop to the push). */
        const val POLL_MILLIS = 5_000L
    }
}
