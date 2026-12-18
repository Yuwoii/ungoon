package ch.phish.ungoon.state

import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.blocking.api.BlockedApp
import ch.phish.ungoon.core.blocking.ShieldPlainSubtitle
import ch.phish.ungoon.core.blocking.ShieldSecondaryButton
import ch.phish.ungoon.core.blocking.ShieldSubtitleState
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.NudgeSettings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** What the block screen says and where its buttons lead (ShieldHandoffTests, ShieldPairedFlagTests). */
class BlockScreensTest {
    private val photos = BlockedApp("com.example.photos", ModuleSlot.SOCIAL, Level.NUDGE)
    private val game = BlockedApp("com.example.blocks", ModuleSlot.GAMING, Level.COMMIT)
    private val browser = BlockedApp("com.example.browser", ModuleSlot.PORN, Level.LOCKDOWN)
    private val bets = BlockedApp("com.example.bets", ModuleSlot.GAMBLING, Level.LOCKDOWN)
    private fun AppTest.facts(app: BlockedApp) = core.blockScreens.facts(app)

    @Test fun eachLevelHasItsButton() = protectedApp {
        assertTrue(facts(photos).button is ShieldSecondaryButton.OpenAfterPause)
        assertEquals(ShieldSecondaryButton.GiveReason, facts(game).button)
        assertEquals(ShieldSecondaryButton.AskPartner, facts(browser).button)
        assertTrue(facts(bets).state is ShieldSubtitleState.LockedUntil)
    }

    @Test fun withoutAPartnerNothingPromisesOne() = protectedApp(paired = false) {
        assertEquals(ShieldSecondaryButton.OpenApp, facts(browser).button)
        assertEquals(ShieldPlainSubtitle.OpenAppForHelp, facts(browser).plain)
    }

    @Test fun afterARestartOfflineThePartnerOfLastTimeCounts() = protectedApp {
        app.restart()
        core.lifecycle.prepare()
        assertEquals(ShieldSecondaryButton.AskPartner, facts(browser).button)
    }

    @Test fun beforeTheStateIsReadThePlanIsEnough() = protectedApp {
        app.restart()
        val facts = facts(photos)
        assertEquals(Level.NUDGE, facts.level)
        assertEquals(ShieldSecondaryButton.OpenApp, facts.button)
    }

    @Test fun theCapAndASentRequestAreSaid() = freshApp {
        app.pair()
        app.seedModules(app.standardModules().map { it.copy(nudge = NudgeSettings(openCap = 1)) })
        refresh()
        core.opens.openAfterPause(ModuleSlot.SOCIAL, photos.pkg)
        pass(java.time.Duration.ofMinutes(11))
        assertTrue(facts(photos).state is ShieldSubtitleState.CapReached)
        core.unlocks.send(ModuleSlot.PORN, 15, null)
        assertTrue(facts(browser).state is ShieldSubtitleState.RequestPending)
    }

    @Test fun anotherOpenAppMakesThisOneFree() = protectedApp {
        core.opens.openAfterPause(ModuleSlot.SOCIAL, "com.example.chat")
        assertEquals(ShieldSecondaryButton.OpenApp, facts(photos).button)
        core.blockScreens.tapped(BlockScreenTap.Second(ModuleSlot.SOCIAL, photos.pkg))
        assertEquals(AppRoute.GetHelp(ModuleSlot.SOCIAL), core.presenter.state.value.route?.route)
    }

    @Test fun buttonsLeadToTheirScreensAndTheAppStaysInMemory() = protectedApp {
        fun tap(tap: BlockScreenTap) = core.blockScreens.tapped(tap)
        val route = { core.presenter.state.value.route?.route }
        assertFalse(tap(BlockScreenTap.Close(ModuleSlot.SOCIAL, photos.pkg)))
        assertNull(route())
        assertTrue(tap(BlockScreenTap.Second(ModuleSlot.SOCIAL, photos.pkg)))
        assertEquals(AppRoute.PauseToOpen(ModuleSlot.SOCIAL), route())
        assertEquals(photos, core.presenter.blockedApp)
        tap(BlockScreenTap.Second(ModuleSlot.GAMING, game.pkg))
        assertEquals(AppRoute.ReasonToOpen(ModuleSlot.GAMING), route())
        tap(BlockScreenTap.Second(ModuleSlot.PORN, browser.pkg))
        assertEquals(AppRoute.AskPartner(ModuleSlot.PORN), route())
        tap(BlockScreenTap.GetHelp(ModuleSlot.PORN, browser.pkg))
        assertEquals(AppRoute.GetHelp(ModuleSlot.PORN), route())
        assertFalse("com.example" in core.presenter.state.value.toString())
    }

    @Test fun anOldBlockNoLongerDecidesWhichCardHelpShows() = protectedApp {
        assertNull(core.presenter.recentlyBlocked(core.device.now()))
        core.blockScreens.tapped(BlockScreenTap.GetHelp(ModuleSlot.SOCIAL, photos.pkg))
        pass(java.time.Duration.ofMinutes(9))
        assertEquals(photos, core.presenter.recentlyBlocked(core.device.now()))
        pass(java.time.Duration.ofMinutes(1))
        assertNull(core.presenter.recentlyBlocked(core.device.now()))
        // A long Commit wait still knows what it is for.
        assertEquals(photos, core.presenter.blockedApp)
    }
}
