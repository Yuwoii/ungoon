package ch.phish.ungoon.features.modules

import ch.phish.ungoon.core.rules.ChangeGate
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.EditResult
import ch.phish.ungoon.state.module

/** An edit that has to pass M7 first. [current] is the module the screen showed; the gate is priced by its level. */
internal data class GateRequest(
    val current: Module,
    val proposed: Module,
    val gate: ChangeGate,
    val isDelete: Boolean = false,
)

/** Where an edit of a module went (map-ios 3.2: every edit takes one path). */
internal sealed interface EditStep {
    /** Saved and applied. NOT_LIFTED counts here too: saved, the engine follows a little later, nothing claims "open". */
    data object Saved : EditStep

    /** Nothing changed: "Try again". */
    data object NotSaved : EditStep

    /** Another edit came first: the screen shows the new state. */
    data object Moved : EditStep

    data class Gate(val request: GateRequest) : EditStep

    data class Rejected(val error: RuleError) : EditStep
}

internal fun EditResult.asStep(): EditStep = when (this) {
    EditResult.DONE, EditResult.NOT_LIFTED -> EditStep.Saved
    EditResult.NOT_SAVED -> EditStep.NotSaved
    EditResult.REFUSED -> EditStep.Moved
}

/**
 * The AppCore gate path: stricter or equal applies now (LV-9); a weakening goes to M7 at the current level's price
 * (LV-10, LV-11); a running lock period is shown in M7 too (M7-LockActive), so it says why and offers help.
 */
internal suspend fun AppCore.propose(current: Module, proposed: Module): EditStep {
    val gate = modules.gate(proposed) ?: return EditStep.NotSaved
    return when (gate) {
        ChangeGate.ApplyNow -> modules.save(proposed, current).asStep()
        is ChangeGate.Rejected ->
            if (gate.error is RuleError.LockPeriodActive) {
                EditStep.Gate(GateRequest(current, proposed, gate))
            } else {
                EditStep.Rejected(gate.error)
            }
        else -> EditStep.Gate(GateRequest(current, proposed, gate))
    }
}

/**
 * MO-5: deleting costs what switching off costs. Null = no gate, ask "Delete?" and then [deleteNow]. The M7 request
 * proposes the module switched off, which is what the 24 h wait does at Lockdown.
 */
internal fun AppCore.deleteRequest(current: Module): GateRequest? {
    val gate = modules.deleteGate(current.id) ?: return null
    if (gate == ChangeGate.ApplyNow) return null
    return GateRequest(current, current.copy(isEnabled = false), gate, isDelete = true)
}

internal suspend fun AppCore.deleteNow(current: Module): EditStep {
    if (device.snapshot?.module(current.id) != current) return EditStep.Moved
    return modules.delete(current.id, hasPassedGate = false).asStep()
}
