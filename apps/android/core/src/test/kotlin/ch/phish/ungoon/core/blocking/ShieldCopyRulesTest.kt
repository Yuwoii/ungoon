package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.NudgeSettings
import org.junit.Assert.assertEquals
import org.junit.Test

/** Twins of Swift's `ShieldCopyRulesTests` and `ShieldButtonPolicyTests`. */
class ShieldCopyRulesTest {
    private val pairings = listOf(true, false, null)
    private val special = listOf(
        ShieldSubtitleState.CapReached(TS.now), ShieldSubtitleState.AllowanceUsed(TS.now),
        ShieldSubtitleState.LockedUntil(TS.now), ShieldSubtitleState.RequestPending(TS.now),
    )

    private fun module(level: Level) = TS.module(ModuleSlot.SOCIAL, level)

    private fun button(module: Module?, paired: Boolean?) =
        ShieldCopyRules.secondaryButton(module, paired, ShieldSubtitleState.Plain)

    @Test
    fun pauseAndCommitDoNotDependOnThePartner() {
        for (paired in pairings) {
            assertEquals(ShieldSecondaryButton.OpenAfterPause(8), button(module(Level.NUDGE), paired))
            assertEquals(
                ShieldPlainSubtitle.OpensAfterPause(8, 10),
                ShieldCopyRules.plainSubtitle(module(Level.NUDGE), paired),
            )
            assertEquals(ShieldSecondaryButton.GiveReason, button(module(Level.COMMIT), paired))
            assertEquals(
                ShieldPlainSubtitle.ReasonWhileWaiting(10),
                ShieldCopyRules.plainSubtitle(module(Level.COMMIT), paired),
            )
        }
    }

    /** Android can read the module, so another pause is shown truthfully (map-ios conflict 6). */
    @Test
    fun theModulesOwnPauseIsShown() {
        val slow = module(Level.NUDGE).copy(nudge = NudgeSettings(pauseSeconds = 20))
        assertEquals(ShieldSecondaryButton.OpenAfterPause(20), button(slow, true))
    }

    @Test
    fun lockdownAsksThePartnerOnlyWhenThereIsOne() {
        assertEquals(ShieldSecondaryButton.AskPartner, button(module(Level.LOCKDOWN), true))
        assertEquals(ShieldPlainSubtitle.PartnerOnly, ShieldCopyRules.plainSubtitle(module(Level.LOCKDOWN), true))
        for (paired in listOf(false, null)) {
            assertEquals(ShieldSecondaryButton.OpenApp, button(module(Level.LOCKDOWN), paired))
            assertEquals(
                ShieldPlainSubtitle.OpenAppForHelp,
                ShieldCopyRules.plainSubtitle(module(Level.LOCKDOWN), paired),
            )
        }
    }

    @Test
    fun unknownModuleAndSpecialStatesOpenTheApp() {
        for (paired in pairings) {
            assertEquals(ShieldSecondaryButton.OpenApp, button(null, paired))
            assertEquals(ShieldPlainSubtitle.OpenAppForHelp, ShieldCopyRules.plainSubtitle(null, paired))
            for (state in special) for (level in Level.entries) {
                assertEquals(
                    ShieldSecondaryButton.OpenApp,
                    ShieldCopyRules.secondaryButton(module(level), paired, state),
                )
            }
        }
    }

    @Test
    fun closeAndBackAlwaysGoHomeAndTheSecondButtonDoesWhatItSays() {
        val expected = mapOf(
            ShieldSecondaryButton.OpenAfterPause(8) to ShieldPressOutcome.PAUSE,
            ShieldSecondaryButton.GiveReason to ShieldPressOutcome.REASON,
            ShieldSecondaryButton.AskPartner to ShieldPressOutcome.ASK_PARTNER,
            ShieldSecondaryButton.OpenApp to ShieldPressOutcome.GET_HELP,
        )
        for ((button, outcome) in expected) {
            assertEquals(ShieldPressOutcome.GO_HOME, ShieldButtonPolicy.outcome(ShieldPress.CLOSE, button))
            assertEquals(ShieldPressOutcome.GO_HOME, ShieldButtonPolicy.outcome(ShieldPress.BACK, button))
            assertEquals(outcome, ShieldButtonPolicy.outcome(ShieldPress.SECONDARY, button))
        }
    }
}
