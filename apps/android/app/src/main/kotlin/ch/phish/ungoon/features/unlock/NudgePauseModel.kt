package ch.phish.ungoon.features.unlock

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.ShieldTopCard
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.state.OpenResult
import java.time.Instant

/**
 * S10 · Pause first (LV-2, LV-3). The pause runs from [start]; "Open for 10 min" works only after it. Opening counts
 * first and lifts then; when the block does not lift, the count is taken back by the state layer and this screen says
 * "Couldn't open … Try again." (`OpenResult.Failed`), never "open".
 *
 * The app stays in memory ([ch.phish.ungoon.state.Presenter.blockedApp]); after the process died it is gone, and the
 * person has to open the app once more to come back here ([Phase.AppUnknown]).
 */
class NudgePauseModel(private val core: AppCore, val slot: ModuleSlot, start: Instant = core.device.now()) {
    sealed interface Phase {
        /** S10-Breathing, then S10-Ready: decided by the clock. */
        data object Pausing : Phase

        data object Opening : Phase

        /** S10-Done. */
        data class Done(val until: Instant) : Phase

        /** X1-Shield-CapReached: no opens left (another open may have used the last one meanwhile). */
        data object CapReached : Phase

        /** The block screen was too long ago or the process died: which app is not known any more. */
        data object AppUnknown : Phase

        /** The module, its level or its apps changed meanwhile: back to the block screen, no "Try again". */
        data object NotAvailable : Phase
    }

    var phase: Phase by mutableStateOf(initialPhase())
        private set

    /** "Couldn't open Social. Try again." Nothing was counted. */
    var hasFailed by mutableStateOf(false)
        private set

    var pauseEndsAt: Instant = start.plusSeconds(pauseSeconds.toLong())
        private set

    /** Set when the screen went to the background before the pause was over: it starts again on return. */
    private var leftDuringPause = false

    val pauseSeconds: Int
        get() = core.device.snapshot?.module(slot)?.nudge?.pauseSeconds ?: RuleConstants.NUDGE_PAUSE_DEFAULT_SECONDS

    /** LV-3, from the same rules as the card in Get help. */
    val opensRemaining: Int
        get() = (core.opens.topCard(slot) as? ShieldTopCard.Nudge)?.opensRemaining ?: 0

    val sessionMinutes: Int get() = RuleConstants.NUDGE_SESSION_MINUTES

    /** The app being opened, only while it is the one of this module. Memory only, never shown. */
    val pkg: String? get() = core.presenter.blockedApp?.takeIf { it.slot == slot }?.pkg

    fun secondsLeft(now: Instant): Int {
        val left = pauseEndsAt.epochSecond - now.epochSecond + if (pauseEndsAt.nano > now.nano) 1 else 0
        return left.toInt().coerceAtLeast(0)
    }

    fun isPauseOver(now: Instant): Boolean = !now.isBefore(pauseEndsAt)

    fun canOpen(now: Instant): Boolean = phase == Phase.Pausing && isPauseOver(now) && opensRemaining > 0

    /** The wireframe name, for tests and previews. */
    fun stateId(now: Instant): String = when (phase) {
        Phase.Pausing, Phase.Opening -> if (isPauseOver(now)) "S10-Ready" else "S10-Breathing"
        is Phase.Done -> "S10-Done"
        Phase.CapReached -> "X1-Shield-CapReached"
        Phase.AppUnknown -> "S10-AppUnknown"
        Phase.NotAvailable -> "S10-NotAvailable"
    }

    /** "Open for 10 min". Refused until the pause is over. */
    suspend fun open() {
        val app = pkg
        if (app == null) {
            phase = Phase.AppUnknown
            return
        }
        if (!canOpen(core.device.now())) return
        phase = Phase.Opening
        hasFailed = false
        phase = when (val result = core.opens.openAfterPause(slot, app)) {
            is OpenResult.Opened -> Phase.Done(result.until)
            OpenResult.CapReached -> Phase.CapReached
            OpenResult.NotAvailable -> Phase.NotAvailable
            else -> {
                hasFailed = true
                Phase.Pausing
            }
        }
    }

    /** "Not now": counted on the phone as a close (LV-2), the opens stay. */
    suspend fun notNow() {
        if (phase == Phase.Pausing || phase == Phase.Opening) core.opens.closedInstead(slot)
    }

    /** Leaving during the pause makes it start again (the pause only works when it is sat through). */
    fun wentAway(now: Instant) {
        leftDuringPause = phase == Phase.Pausing && !isPauseOver(now)
    }

    fun cameBack(now: Instant) {
        if (!leftDuringPause) return
        leftDuringPause = false
        pauseEndsAt = now.plusSeconds(pauseSeconds.toLong())
    }

    private fun initialPhase(): Phase = when {
        pkg == null -> Phase.AppUnknown
        core.opens.topCard(slot) == ShieldTopCard.CapReached -> Phase.CapReached
        else -> Phase.Pausing
    }
}
