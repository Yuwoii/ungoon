package ch.phish.ungoon.state

import ch.phish.ungoon.blocking.api.movedUpTo
import ch.phish.ungoon.core.blocking.AppAccessRules
import ch.phish.ungoon.core.blocking.SessionKind
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.rules.DecisionContext
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.ModuleState
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.ShieldTopCard
import ch.phish.ungoon.data.state.CommitReason
import ch.phish.ungoon.data.state.CommitReasonDraft
import ch.phish.ungoon.data.state.DeviceSnapshot
import java.time.Instant

/** What came of "Open". */
sealed interface OpenResult {
    /** Only now start the app (`launch`). */
    data class Opened(
        val slot: ModuleSlot,
        val until: Instant,
        /** LV-6: "5 min more", the day is not clean any more. */
        val isExtension: Boolean = false,
    ) : OpenResult

    data object CapReached : OpenResult
    data class WaitNotOver(val remainingSeconds: Int) : OpenResult
    data object ReasonTooShort : OpenResult

    /** The module or its level changed, or the app is not (any more) in it. Back to the block screen. */
    data object NotAvailable : OpenResult

    /** Nothing opened and nothing was counted. "Try again". */
    data object Failed : OpenResult
}

/**
 * Opening a blocked app (S6, S10, X1; LV-2 … LV-6) and the wait in front of it.
 *
 * The app's package comes from [Presenter.blockedApp] and stays in memory and in the stored opens. Android counts an
 * open first and lifts then; if the block does not lift, the count is taken back (`DeviceState.changeBlocking`).
 */
class Opens internal constructor(
    private val services: Services,
    private val device: DeviceState,
    private val people: PeopleState,
) {
    /** The card of X1 and what S6 / S10 show. */
    fun topCard(slot: ModuleSlot): ShieldTopCard {
        val context = DecisionContext(device.now(), device.calendar(), people.now.hasPartner)
        return ShieldTopCard.of(device.snapshot?.decision(slot, context))
    }

    /** X1-Shield-OpenToo: until when [pkg] could be opened at no cost. Null = it has to pass its gate. */
    fun openTooUntil(slot: ModuleSlot, pkg: String): Instant? {
        val snapshot = device.snapshot ?: return null
        val module = snapshot.module(slot)?.takeIf { it.isEnabled } ?: return null
        val now = device.now()
        if (snapshot.sessions.isOpen(slot, pkg, now)) return null
        return AppAccessRules.openToo(pkg, ModuleState(module, snapshot.runtime(slot, now, device.calendar())), now)?.until
    }

    /** S10 "Open anyway", after the pause. */
    suspend fun openAfterPause(slot: ModuleSlot, pkg: String): OpenResult {
        var refusal: OpenResult = OpenResult.NotAvailable
        var opened: OpenResult.Opened? = null
        var capReached: ModuleRuntime? = null
        val result = device.changeBlocking(isOpen = true) { snapshot, moment ->
            val module = snapshot.module(slot)
                ?.takeIf { it.isEnabled && it.level == Level.NUDGE && pkg in it.targets.packages }
                ?: return@changeBlocking null
            val attempt = snapshot.runtimeNow(slot, moment).recordNudgeOpen(module, moment.now)
            val until = attempt.state.sessionUntil
            if (attempt.outcome.errorOrNull != null || until == null) {
                if (attempt.outcome.errorOrNull == RuleError.DailyOpenCapReached) {
                    refusal = OpenResult.CapReached
                    capReached = attempt.state
                }
                return@changeBlocking null
            }
            opened = OpenResult.Opened(slot, until)
            snapshot.withOpen(SessionRequest(slot, pkg, until, SessionKind.NUDGE), attempt.state, moment)
        }
        // A cap lowered during the day is noticed only here: the day is marked although nothing opened.
        capReached?.let { day -> device.updateCounts { it, _ -> it.withRuntime(slot, day) } }
        return answer(result, opened, refusal)
    }

    /** S6 "Open for 10 min" / "5 min more": the wait is over and the reason typed. It is kept on this phone only. */
    suspend fun openWithReason(slot: ModuleSlot, pkg: String, reason: String): OpenResult {
        var refusal: OpenResult = OpenResult.NotAvailable
        var opened: OpenResult.Opened? = null
        var openedAt: Instant? = null
        val result = device.changeBlocking(isOpen = true) { snapshot, moment ->
            val module = snapshot.module(slot)
                ?.takeIf { it.isEnabled && it.level == Level.COMMIT && pkg in it.targets.packages }
                ?: return@changeBlocking null
            val before = snapshot.runtimeNow(slot, moment)
            val outcome = before.completeCommitOpen(module, reason, moment.now)
            val after = outcome.valueOrNull
            val until = after?.sessionUntil
            if (until == null) {
                refusal = refusal(outcome.errorOrNull)
                return@changeBlocking null
            }
            openedAt = moment.now
            opened = OpenResult.Opened(slot, until, after.usage.commitExtensions > before.usage.commitExtensions)
            snapshot.withOpen(SessionRequest(slot, pkg, until, SessionKind.COMMIT), after, moment)
        }
        val answer = answer(result, opened, refusal)
        if (answer is OpenResult.Opened) {
            val entry = CommitReason(slot, reason.trim(), openedAt ?: device.now(), answer.isExtension)
            device.update {
                it.copy(
                    journal = it.journal.copy(
                        commitReasons = it.journal.commitReasons + entry,
                        commitReasonDrafts = it.journal.commitReasonDrafts - slot,
                    ),
                )
            }
        }
        return answer
    }

    /** X1-Shield-OpenToo: another app of the module is open, so this one opens until the same end, at no cost. */
    suspend fun openToo(slot: ModuleSlot, pkg: String): OpenResult {
        var opened: OpenResult.Opened? = null
        val result = device.changeBlocking(isOpen = true) { snapshot, moment ->
            val module = snapshot.module(slot)?.takeIf { it.isEnabled } ?: return@changeBlocking null
            val state = ModuleState(module, snapshot.runtimeNow(slot, moment))
            val request = AppAccessRules.openToo(pkg, state, moment.now) ?: return@changeBlocking null
            opened = OpenResult.Opened(slot, request.until)
            snapshot.withOpen(request, state.runtime, moment)
        }
        return answer(result, opened, OpenResult.NotAvailable)
    }

    /** S10 "Close". */
    suspend fun closedInstead(slot: ModuleSlot) {
        device.updateCounts { snapshot, moment ->
            snapshot.withRuntime(slot, snapshot.runtimeNow(slot, moment).recordNudgeClose())
        }
    }

    /** The screen of the app that was just opened. Null when it has none: then say "You can open it now". */
    fun launch(pkg: String) = services.blocking.launchIntent(pkg)

    // The Commit wait (LV-4). It counts only while S6 or M7 has the focus: start in `onResume`, leave in `onPause`.

    /** Starts the wait, or goes on with it. Back within 10 min it continues, later it begins again. */
    suspend fun startWait(slot: ModuleSlot) {
        device.updateCounts { snapshot, moment ->
            val module = snapshot.module(slot)?.takeIf { it.level == Level.COMMIT } ?: return@updateCounts snapshot
            val runtime = snapshot.runtimeNow(slot, moment)
            val draft = snapshot.journal.commitReasonDrafts[slot]
            val isStale = draft != null && !runtime.keepsCommitReasonDraft(draft.step, moment.now)
            snapshot.withRuntime(slot, runtime.startCommitCooldown(module, moment.now)).let {
                if (!isStale) return@let it
                it.copy(journal = it.journal.copy(commitReasonDrafts = it.journal.commitReasonDrafts - slot))
            }
        }
    }

    suspend fun leaveWait(slot: ModuleSlot) = leaveWaits { it == slot }

    /** No screen of the app is in front any more. */
    internal suspend fun leaveAllWaits() = leaveWaits { true }

    private suspend fun leaveWaits(isMeant: (ModuleSlot) -> Boolean) {
        val isRunning = device.snapshot?.runtimes.orEmpty().any { (slot, day) -> isMeant(slot) && day.cooldown != null }
        if (!isRunning) return
        device.updateCounts { snapshot, moment ->
            snapshot.copy(
                runtimes = snapshot.runtimes.mapValues { (slot, runtime) ->
                    if (isMeant(slot)) runtime.leaveCommitCooldown(moment.now) else runtime
                },
            )
        }
    }

    /** What was typed during this wait; null when it belongs to an older one. */
    fun reasonDraft(slot: ModuleSlot): String? {
        val snapshot = device.snapshot ?: return null
        val draft = snapshot.journal.commitReasonDrafts[slot] ?: return null
        val now = device.now()
        return draft.text.takeIf { snapshot.runtime(slot, now, device.calendar()).keepsCommitReasonDraft(draft.step, now) }
    }

    suspend fun saveReasonDraft(slot: ModuleSlot, text: String) {
        device.update {
            val step = it.runtimes[slot]?.usage?.commitOpens ?: 0
            val drafts = it.journal.commitReasonDrafts
            it.copy(
                journal = it.journal.copy(
                    commitReasonDrafts = if (text.isBlank()) drafts - slot else drafts + (slot to CommitReasonDraft(text, step)),
                ),
            )
        }
    }

    /**
     * LV-10, M7-Commit: the wait and a reason before a weakening. Counts as an open, opens nothing, and the reason is
     * not kept. Only after true call `Modules.save(…, hasPassedGate = true)`.
     */
    suspend fun passWeakeningGate(slot: ModuleSlot, reason: String): Boolean {
        var hasPassed = false
        val isSaved = device.updateCounts { snapshot, moment ->
            hasPassed = false
            val module = snapshot.module(slot) ?: return@updateCounts snapshot
            val next = snapshot.runtimeNow(slot, moment).completeWeakeningCooldown(module, reason, moment.now).valueOrNull
                ?: return@updateCounts snapshot
            hasPassed = true
            snapshot.withRuntime(slot, next)
        }
        return hasPassed && isSaved
    }

    private fun answer(result: EditResult, opened: OpenResult.Opened?, refusal: OpenResult): OpenResult = when (result) {
        EditResult.DONE -> opened ?: OpenResult.Failed
        EditResult.REFUSED -> refusal
        EditResult.NOT_SAVED, EditResult.NOT_LIFTED -> OpenResult.Failed
    }

    private fun refusal(error: RuleError?): OpenResult = when (error) {
        is RuleError.CooldownNotFinished -> OpenResult.WaitNotOver(error.remainingSeconds)
        RuleError.CooldownNotStarted -> OpenResult.WaitNotOver(remainingSeconds = 0)
        is RuleError.ReasonTooShort -> OpenResult.ReasonTooShort
        else -> OpenResult.NotAvailable
    }
}

internal fun DeviceSnapshot.runtimeNow(slot: ModuleSlot, moment: Moment): ModuleRuntime =
    runtime(slot, moment.now, moment.calendar)

/** The clock is anchored at the open, or a restart of the phone could make it last longer ([movedUpTo]). */
private fun DeviceSnapshot.withOpen(request: SessionRequest, runtime: ModuleRuntime, moment: Moment): DeviceSnapshot =
    withRuntime(request.slot, runtime)
        .copy(sessions = sessions.adding(request), timeReference = timeReference.movedUpTo(moment.reading))
