package ch.phish.ungoon.blocking.api

import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.blocking.SelfCheckResult
import ch.phish.ungoon.core.blocking.ShieldSelfCheck
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import java.time.Instant

/** How far a [change] got. In every case but [DONE] the engine may block more than the truth asks for, never less; the
 * next [selfCheck] settles it. */
enum class ChangeResult {
    DONE,

    /** The engine could not store the stricter plan. `save` did not run: the settings are as before. */
    NOT_TIGHTENED,

    /**
     * `save` failed. Nothing was loosened. `DeviceStateStore.update` may still have the change in memory: undo it
     * there, or show the error and try the whole change again.
     */
    NOT_SAVED,

    /** Saved, but the engine could not loosen: the app is still blocked. Undo an open and its count. */
    NOT_LIFTED,
}

/**
 * Changes the truth and the engine in the safe order (see [BlockingAdapter]): the engine takes what is stricter,
 * [save] writes the snapshot and answers whether it is on the disk, then the engine takes [next].
 *
 * One change at a time: call it under the lock that also guards the snapshot's blocking part. It does not stop half
 * way when the screen that asked for it closes.
 */
suspend fun BlockingAdapter.change(next: BlockingPlan, save: suspend () -> Boolean): ChangeResult =
    withContext(NonCancellable) {
        val held = state().plan
        val strict = held.strictestWith(next)
        when {
            !strict.blocksLike(held) && !apply(strict) -> ChangeResult.NOT_TIGHTENED
            !save() -> ChangeResult.NOT_SAVED
            !apply(next) -> ChangeResult.NOT_LIFTED
            else -> ChangeResult.DONE
        }
    }

/**
 * TA-5: compares the engine with the truth, applies [truth] again when they differ, and compares once more. [truth] =
 * `BlockingPlan.of` the same [modules] and [runtimes]. Only the counts of the result may be shared.
 */
suspend fun BlockingAdapter.selfCheck(
    truth: BlockingPlan,
    modules: List<Module>,
    runtimes: Map<ModuleSlot, ModuleRuntime>,
    authorization: BlockingAuthorization,
    now: Instant,
    calendar: LocalCalendar,
): SelfCheckResult {
    fun report(state: EngineState) = ShieldSelfCheck.check(
        expected = ShieldSelfCheck.expectedShields(modules, runtimes, state.blockableInstalled, now, calendar),
        applied = state.held,
        authorization = authorization,
        lifted = ShieldSelfCheck.liftedSlots(runtimes, now),
    )

    val found = state()
    val before = report(found)
    // A leftover open is no discrepancy for `ShieldSelfCheck`, so the plans are compared too. Without the permissions
    // the plan is still worth storing: blocking starts by itself when they come back.
    if (!before.needsRepair && found.plan.blocksLike(truth)) return SelfCheckResult(now, before, before)
    apply(truth)
    return SelfCheckResult(now, before, report(state()))
}
