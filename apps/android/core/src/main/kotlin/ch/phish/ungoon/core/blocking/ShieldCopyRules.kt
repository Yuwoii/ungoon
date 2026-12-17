package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.RuleConstants

/** The second button of the block screen: each level names what the tap leads to (owner 2026-12-09). */
sealed interface ShieldSecondaryButton {
    /** "Open after 8 seconds". */
    data class OpenAfterPause(val seconds: Int) : ShieldSecondaryButton

    /** "Give a reason to open". */
    data object GiveReason : ShieldSecondaryButton

    /** "Ask partner to open". */
    data object AskPartner : ShieldSecondaryButton

    /** "Open Loggout": everything else. */
    data object OpenApp : ShieldSecondaryButton
}

/** The line below the title while there is nothing special to say ([ShieldSubtitleState.Plain]). */
sealed interface ShieldPlainSubtitle {
    /** "Opens for 10 min after an 8-second pause." */
    data class OpensAfterPause(val seconds: Int, val sessionMinutes: Int) : ShieldPlainSubtitle

    /** "Write a reason while you wait. Then it opens for 10 min." */
    data class ReasonWhileWaiting(val sessionMinutes: Int) : ShieldPlainSubtitle

    /** "Only your partner can open it." */
    data object PartnerOnly : ShieldPlainSubtitle

    /** A neutral line that names our app. */
    data object OpenAppForHelp : ShieldPlainSubtitle
}

/**
 * Button and subtitle for level, partner and state. With a state like "No opens left today" the level's own label
 * would promise something that does not happen, so the button becomes "Open Loggout".
 *
 * Unlike the iPhone's block screen, Android's can read the module, so the pause shown is the module's own.
 * `paired` null = not known = not paired.
 */
object ShieldCopyRules {
    fun secondaryButton(module: Module?, paired: Boolean?, state: ShieldSubtitleState): ShieldSecondaryButton = when {
        module == null || state != ShieldSubtitleState.Plain -> ShieldSecondaryButton.OpenApp
        module.level == Level.NUDGE -> ShieldSecondaryButton.OpenAfterPause(module.nudge.pauseSeconds)
        module.level == Level.COMMIT -> ShieldSecondaryButton.GiveReason
        paired == true -> ShieldSecondaryButton.AskPartner
        else -> ShieldSecondaryButton.OpenApp
    }

    fun plainSubtitle(module: Module?, paired: Boolean?): ShieldPlainSubtitle = when (module?.level) {
        null -> ShieldPlainSubtitle.OpenAppForHelp
        Level.NUDGE ->
            ShieldPlainSubtitle.OpensAfterPause(module.nudge.pauseSeconds, RuleConstants.NUDGE_SESSION_MINUTES)
        Level.COMMIT -> ShieldPlainSubtitle.ReasonWhileWaiting(RuleConstants.COMMIT_SESSION_MAX_MINUTES)
        Level.LOCKDOWN ->
            if (paired == true) ShieldPlainSubtitle.PartnerOnly else ShieldPlainSubtitle.OpenAppForHelp
    }
}

/** A press on the block screen. */
enum class ShieldPress { CLOSE, BACK, SECONDARY }

/** Where a press leads. */
enum class ShieldPressOutcome {
    /** To the home screen; the safe main action. */
    GO_HOME,

    /** S10. */
    PAUSE,

    /** S6. */
    REASON,

    /** S8. */
    ASK_PARTNER,

    /** X1, Get help. */
    GET_HELP,
}

/**
 * The iPhone's block screen can only close or open the app; Android's is our own activity, so the second button goes
 * straight to the screen its label names. Back always means Close.
 */
object ShieldButtonPolicy {
    fun outcome(press: ShieldPress, button: ShieldSecondaryButton): ShieldPressOutcome = when (press) {
        ShieldPress.CLOSE, ShieldPress.BACK -> ShieldPressOutcome.GO_HOME
        ShieldPress.SECONDARY -> when (button) {
            is ShieldSecondaryButton.OpenAfterPause -> ShieldPressOutcome.PAUSE
            ShieldSecondaryButton.GiveReason -> ShieldPressOutcome.REASON
            ShieldSecondaryButton.AskPartner -> ShieldPressOutcome.ASK_PARTNER
            ShieldSecondaryButton.OpenApp -> ShieldPressOutcome.GET_HELP
        }
    }
}
