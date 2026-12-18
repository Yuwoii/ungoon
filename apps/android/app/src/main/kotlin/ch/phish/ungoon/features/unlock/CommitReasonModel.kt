package ch.phish.ungoon.features.unlock

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import ch.phish.ungoon.core.rules.CommitCooldown
import ch.phish.ungoon.core.rules.CooldownRun
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.state.runtime
import ch.phish.ungoon.state.OpenResult
import java.time.Instant

/**
 * S6 · Commit wait + reason (LV-4 … LV-6, PR-2). The wait counts only while this screen has the focus: the screen
 * calls [resumed] in `onResume` and [paused] in `onPause`. The reason can be typed while waiting; the button needs the
 * wait over **and** 15 characters. What is typed stays on this phone, as long as the wait does.
 */
class CommitReasonModel(private val core: AppCore, val slot: ModuleSlot) {
    sealed interface Phase {
        /** S6-Cooling, -Entry, -TooShort: decided by the clock and the text. */
        data object Waiting : Phase

        data object Opening : Phase

        /** S6-Done, or S6-AllowanceUsed when [isExtension]. */
        data class Done(val until: Instant, val isExtension: Boolean) : Phase

        /** Which app is not known any more (process died): nothing can be opened from here. */
        data object AppUnknown : Phase

        /** The module is not at Commit any more. */
        data object NotAvailable : Phase
    }

    var phase: Phase by mutableStateOf(initialPhase())
        private set

    var reason by mutableStateOf("")
        private set

    /** A refused submit: S6-TooShort shows until the text is long enough. */
    private var submitRefused by mutableStateOf(false)

    /** The field was left with something in it: S6-TooShort shows only then, never while typing. */
    private var fieldLeft by mutableStateOf(false)

    var hasFailed by mutableStateOf(false)
        private set

    val pkg: String? get() = core.presenter.blockedApp?.takeIf { it.slot == slot }?.pkg

    private val module get() = core.device.snapshot?.module(slot)

    private fun runtime(now: Instant): ModuleRuntime? =
        core.device.snapshot?.takeIf { it.module(slot) != null }?.runtime(slot, now, core.device.calendar())

    /** The wait for today's next open, when it belongs to the current step. */
    private fun currentRun(now: Instant): CooldownRun? =
        runtime(now)?.let { day -> day.cooldown?.takeIf { it.step == day.usage.commitOpens } }

    /** No run yet: the whole step (it starts when the screen is in front). */
    fun remainingSeconds(now: Instant): Int {
        currentRun(now)?.let { return it.remainingSeconds(now) }
        val settings = module?.commit ?: return 0
        return CommitCooldown.cooldown(runtime(now)?.usage?.commitOpens ?: 0, settings)
    }

    fun isWaitOver(now: Instant): Boolean = currentRun(now) != null && remainingSeconds(now) == 0

    /** "Ready at 14:03" if the screen stays in front. */
    fun readyAt(now: Instant): Instant = currentRun(now)?.readyAt(now) ?: now.plusSeconds(remainingSeconds(now).toLong())

    val characterCount: Int get() = reason.trim().length

    val isLongEnough: Boolean get() = ModuleRuntime.isValidReason(reason)

    val isTooShort: Boolean get() = !isLongEnough && (submitRefused || (fieldLeft && characterCount > 0))

    /** LV-6: the next open is the 5-min extension, and the day is not clean. */
    fun isAllowanceUsed(now: Instant): Boolean {
        val module = module ?: return false
        return runtime(now)?.allowanceRemainingMinutes(module) == 0
    }

    /** `min(minutes left, 10)`, or 5 once they are used. */
    fun openMinutes(now: Instant): Int {
        val module = module ?: return RuleConstants.COMMIT_SESSION_MAX_MINUTES
        val left = runtime(now)?.allowanceRemainingMinutes(module) ?: 0
        return if (left > 0) minOf(left, RuleConstants.COMMIT_SESSION_MAX_MINUTES) else RuleConstants.COMMIT_EXTENSION_MINUTES
    }

    fun canSubmit(now: Instant): Boolean =
        phase == Phase.Waiting && runtime(now)?.canCompleteCommitOpen(reason, now) == true

    fun stateId(now: Instant): String = when (val shown = phase) {
        Phase.Waiting, Phase.Opening -> when {
            isTooShort -> "S6-TooShort"
            !isWaitOver(now) -> if (isLongEnough) "S6-Cooling-Ready" else "S6-Cooling"
            else -> "S6-Entry"
        }
        is Phase.Done -> if (shown.isExtension) "S6-AllowanceUsed" else "S6-Done"
        Phase.AppUnknown -> "S6-AppUnknown"
        Phase.NotAvailable -> "S6-NotAvailable"
    }

    fun type(text: String) {
        // One sentence: a line break from the keyboard or a paste becomes a space.
        reason = text.replace(Regex("[\\r\\n]+"), " ")
        fieldLeft = false
        if (isLongEnough) submitRefused = false
    }

    fun fieldLeft() {
        fieldLeft = characterCount > 0
    }

    /** Set by [paused]: the next [resumed] is a return, not the first show. */
    private var hasBeenAway = false

    /**
     * In front again: within 10 min the wait goes on and the text stays; later both start again.
     *
     * The text in memory is the newest: [paused] saves it in the app's scope, and a quick return (app switcher) can come
     * before that save is done, so the stored draft is read only when nothing is in memory (a new screen for this wait).
     */
    suspend fun resumed() {
        if (phase != Phase.Waiting) return
        val now = core.device.now()
        val goesOn = runtime(now)?.let { it.keepsCommitReasonDraft(it.usage.commitOpens, now) } == true
        val isReturn = hasBeenAway
        hasBeenAway = false
        core.opens.startWait(slot)
        when {
            isReturn && !goesOn -> clearText()
            reason.isEmpty() -> core.opens.reasonDraft(slot)?.let { reason = it }
        }
    }

    /** Not in front any more: the wait stops counting; the text is kept with it, on this phone. */
    suspend fun paused() {
        if (phase != Phase.Waiting) return
        hasBeenAway = true // before the first suspension: a quick return must see it
        core.opens.saveReasonDraft(slot, reason)
        core.opens.leaveWait(slot)
    }

    private fun clearText() {
        reason = ""
        submitRefused = false
        fieldLeft = false
    }

    /** "Open for 10 min". */
    suspend fun submit() {
        val now = core.device.now()
        if (phase != Phase.Waiting || !isWaitOver(now)) return
        if (!isLongEnough) {
            submitRefused = true
            return
        }
        val app = pkg ?: run {
            phase = Phase.AppUnknown
            return
        }
        phase = Phase.Opening
        hasFailed = false
        val result = core.opens.openWithReason(slot, app, reason)
        phase = when (result) {
            is OpenResult.Opened -> {
                reason = ""
                Phase.Done(result.until, result.isExtension)
            }
            OpenResult.ReasonTooShort -> {
                submitRefused = true
                Phase.Waiting
            }
            is OpenResult.WaitNotOver -> Phase.Waiting
            // The module, its level or its apps changed meanwhile: "Try again" could never work.
            OpenResult.NotAvailable -> Phase.NotAvailable
            else -> {
                hasFailed = true
                Phase.Waiting
            }
        }
    }

    private fun initialPhase(): Phase = when {
        module?.takeIf { it.isEnabled }?.level != Level.COMMIT -> Phase.NotAvailable
        pkg == null -> Phase.AppUnknown
        else -> Phase.Waiting
    }
}
