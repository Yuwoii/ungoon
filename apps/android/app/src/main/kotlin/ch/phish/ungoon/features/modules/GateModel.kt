package ch.phish.ungoon.features.modules

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import ch.phish.ungoon.core.rules.ChangeGate
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.state.OpenWeakeningRequest
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.EditResult
import ch.phish.ungoon.state.WeakeningAnswer
import ch.phish.ungoon.state.runtime
import java.time.Instant

/** The states of M7 and the end of the 24 h path (M8). */
internal sealed interface GatePhase {
    data class Nudge(val readyAt: Instant) : GatePhase

    /** [readyAt] is null until the wait has been started (it only runs while M7 is in front). */
    data class Commit(val readyAt: Instant?) : GatePhase

    data class LockdownChoice(val canAsk: Boolean, val delayUntil: Instant) : GatePhase

    data class LockActive(val until: Instant) : GatePhase

    data class Sent(val at: Instant, val checkedAt: Instant? = null) : GatePhase

    data object Denied : GatePhase

    data object Expired : GatePhase

    /** The 24 h started; [replaced] = an older waiting change of this module was replaced (M8-Replaced). */
    data class Scheduled(val replaced: Boolean) : GatePhase

    /** Applied: the screen closes the gate. */
    data object Done : GatePhase

    data class Refused(val error: RuleError) : GatePhase
}

/** Why the last step of M7 failed. Texts are chosen by the screen. */
internal sealed interface GateProblem {
    data object NotSaved : GateProblem

    /** The module changed meanwhile: close and look again. */
    data object Moved : GateProblem

    data object WaitNotOver : GateProblem

    data class Partner(val error: PartnerError) : GateProblem
}

/**
 * M7 for one edit (LV-10, LV-11, MO-5). The price is set by the module's **current** level; nothing is saved until the
 * pause, the wait and reason, the partner's yes or the 24 h are done, and then only through `Modules`.
 */
@Stable
internal class GateModel(private val core: AppCore, val request: GateRequest) {
    private val slot = request.current.id

    var phase: GatePhase by mutableStateOf(start())
        private set
    var reason: String by mutableStateOf("")
    var isWorking: Boolean by mutableStateOf(false)
        private set
    var problem: GateProblem? by mutableStateOf(null)
        private set

    val isReasonValid: Boolean get() = ModuleRuntime.isValidReason(reason)

    private fun start(): GatePhase {
        val open = core.modules.requests.open(request.current, request.proposed, request.isDelete)
        return when (open?.state) {
            OpenWeakeningRequest.State.PENDING -> GatePhase.Sent(open.sentAt)
            OpenWeakeningRequest.State.DENIED -> GatePhase.Denied
            OpenWeakeningRequest.State.EXPIRED -> GatePhase.Expired
            null -> first(request.gate, core.device.now())
        }
    }

    private fun first(gate: ChangeGate, now: Instant): GatePhase = when (gate) {
        ChangeGate.ApplyNow -> GatePhase.Done
        is ChangeGate.NudgePause -> GatePhase.Nudge(now.plusSeconds(gate.seconds.toLong()))
        is ChangeGate.CommitWait -> GatePhase.Commit(null)
        is ChangeGate.PartnerApprovalOrDelay -> GatePhase.LockdownChoice(canAsk = true, gate.delayUntil)
        is ChangeGate.DelayOnly -> GatePhase.LockdownChoice(canAsk = false, gate.delayUntil)
        is ChangeGate.Rejected -> (gate.error as? RuleError.LockPeriodActive)?.let { GatePhase.LockActive(it.until) }
            ?: GatePhase.Refused(gate.error)
    }

    /** M7 came to the front: a Commit wait (re)starts and counts only from now; an answer seen is acknowledged. */
    suspend fun resumed() {
        when (phase) {
            is GatePhase.Commit -> {
                core.opens.startWait(slot)
                val now = core.device.now()
                val left = core.device.snapshot?.runtime(slot, now, core.device.calendar())?.cooldown
                    ?.remainingSeconds(now) ?: 0
                phase = GatePhase.Commit(now.plusSeconds(left.toLong()))
            }
            GatePhase.Denied, GatePhase.Expired -> core.modules.requests.acknowledge(slot)
            else -> Unit
        }
    }

    /** M7 left the front: the Commit wait pauses (≤ 10 min away it goes on, later it begins again). */
    suspend fun paused() {
        // The reason stays in this screen only: S6 keeps its own drafts, and this one is never stored.
        if (phase is GatePhase.Commit) core.opens.leaveWait(slot)
    }

    fun secondsLeft(now: Instant): Long {
        val readyAt = when (val shown = phase) {
            is GatePhase.Nudge -> shown.readyAt
            is GatePhase.Commit -> shown.readyAt ?: return Long.MAX_VALUE
            else -> return 0
        }
        val millis = readyAt.toEpochMilli() - now.toEpochMilli()
        return if (millis <= 0) 0 else (millis + 999) / 1000
    }

    fun canConfirm(now: Instant): Boolean = when (phase) {
        is GatePhase.Nudge -> secondsLeft(now) == 0L
        is GatePhase.Commit -> secondsLeft(now) == 0L && isReasonValid
        else -> false
    }

    /** After the pause, or the wait and a reason. The Commit wait counts as an open (LV-10). */
    suspend fun confirm() = working {
        if (!canConfirm(core.device.now())) return@working
        if (phase is GatePhase.Commit) {
            if (!core.opens.passWeakeningGate(slot, reason)) {
                problem = GateProblem.WaitNotOver
                return@working
            }
        }
        val result = if (request.isDelete) {
            core.modules.delete(slot, hasPassedGate = true)
        } else {
            core.modules.save(request.proposed, request.current, hasPassedGate = true)
        }
        settle(result)
    }

    /** LV-11 "Ask partner". Never queued: offline it fails and can be tried again. */
    suspend fun ask() = working {
        when (val answer = core.modules.requests.ask(request.current, request.proposed, request.isDelete)) {
            is Outcome.Success -> phase = GatePhase.Sent(answer.value.sentAt)
            is Outcome.Refused -> problem = GateProblem.Partner(answer.error)
        }
    }

    /** Whether "Ask {partner}" is offered now (LockdownChoice with a partner, or "Ask again" after no answer). */
    val canAsk: Boolean
        get() = when (val now = phase) {
            is GatePhase.LockdownChoice -> now.canAsk
            GatePhase.Expired -> true
            else -> false
        }

    /**
     * "Ask {partner}" chosen in Get help opened from this gate (X1 block 0, [ch.phish.ungoon.features.help.GetHelp.GATE_ASK]):
     * the same ask as the button here, for this gate's slot only, and only while the gate offers it.
     * iOS: `AppModel.takeGateAsk` in `M7WeakeningGateView`.
     */
    suspend fun askFromHelp(askedSlot: String) {
        if (askedSlot == slot.code && canAsk) ask()
    }

    suspend fun check() = working {
        val sent = phase as? GatePhase.Sent ?: return@working
        when (val answer = core.modules.requests.check(slot)) {
            is Outcome.Refused -> problem = GateProblem.Partner(answer.error)
            is Outcome.Success -> when (answer.value) {
                WeakeningAnswer.APPLIED -> phase = GatePhase.Done
                WeakeningAnswer.NOT_APPLIED -> problem = GateProblem.NotSaved
                WeakeningAnswer.PENDING -> phase = sent.copy(checkedAt = core.device.now())
                WeakeningAnswer.DENIED -> {
                    core.modules.requests.acknowledge(slot)
                    phase = GatePhase.Denied
                }
                WeakeningAnswer.EXPIRED -> {
                    core.modules.requests.acknowledge(slot)
                    phase = GatePhase.Expired
                }
                WeakeningAnswer.NONE -> phase = choice()
            }
        }
    }

    suspend fun withdraw() = working {
        core.modules.requests.close(slot)
        phase = choice()
    }

    /** "Wait 24 hours (instead)": withdraws an open request in the same save (LV-11). */
    suspend fun waitInstead() = working {
        val replaced = core.device.snapshot?.pending?.bySlot?.containsKey(slot) == true
        if (core.modules.startWaiting(request.proposed) == null) {
            problem = GateProblem.NotSaved
        } else {
            phase = GatePhase.Scheduled(replaced)
        }
    }

    private fun choice(): GatePhase {
        val gate = if (request.isDelete) core.modules.deleteGate(slot) else core.modules.gate(request.proposed)
        return when (gate) {
            null -> GatePhase.Refused(RuleError.NotAllowedNow)
            else -> first(gate, core.device.now())
        }
    }

    private fun settle(result: EditResult) {
        when (result) {
            EditResult.DONE, EditResult.NOT_LIFTED -> phase = GatePhase.Done
            EditResult.NOT_SAVED -> problem = GateProblem.NotSaved
            EditResult.REFUSED -> problem = GateProblem.Moved
        }
    }

    private suspend fun working(work: suspend () -> Unit) {
        if (isWorking) return
        isWorking = true
        problem = null
        try {
            work()
        } finally {
            isWorking = false
        }
    }
}
