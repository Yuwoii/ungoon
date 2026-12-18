package ch.phish.ungoon.state

import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.NudgeSettings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** Opening apps (LV-2 … LV-6): "an open counts only after the platform lifted the block", sessions, waits. */
class OpensTest {
    private val photos = "com.example.photos"
    private val chat = "com.example.chat"
    private val game = "com.example.blocks"
    private val reason = "ranked match with Tim, then bed"

    @Test fun anOpenCountsOnceAndEndsByItself() = protectedApp {
        assertNotNull(blocking.blocking(photos))
        val opened = core.opens.openAfterPause(ModuleSlot.SOCIAL, photos) as OpenResult.Opened
        assertEquals(Duration.ofMinutes(10), Duration.between(core.device.now(), opened.until))
        assertNull(blocking.blocking(photos))
        // Only the app that was opened.
        assertNotNull(blocking.blocking(chat))
        assertEquals(1, today(ModuleSlot.SOCIAL).nudgeOpens)
        pass(Duration.ofMinutes(11))
        assertNotNull(blocking.blocking(photos))
    }

    @Test fun anOpenThatDidNotLiftCostsNothing() = protectedApp {
        blocking.isDiskFull = true
        assertEquals(OpenResult.Failed, core.opens.openAfterPause(ModuleSlot.SOCIAL, photos))
        assertEquals(0, today(ModuleSlot.SOCIAL).nudgeOpens)
        assertTrue(snapshot.sessions.entries.isEmpty())
        assertNotNull(blocking.blocking(photos))
        blocking.isDiskFull = false
        assertTrue(core.opens.openAfterPause(ModuleSlot.SOCIAL, photos) is OpenResult.Opened)
        assertEquals(1, today(ModuleSlot.SOCIAL).nudgeOpens)
    }

    @Test fun theDailyCapHolds() = freshApp {
        app.seedModules(app.standardModules().map { it.copy(nudge = NudgeSettings(openCap = 2)) })
        refresh()
        repeat(2) {
            assertTrue(core.opens.openAfterPause(ModuleSlot.SOCIAL, photos) is OpenResult.Opened)
            pass(Duration.ofMinutes(11))
        }
        assertEquals(OpenResult.CapReached, core.opens.openAfterPause(ModuleSlot.SOCIAL, photos))
        assertNotNull(blocking.blocking(photos))
        assertEquals(2, today(ModuleSlot.SOCIAL).nudgeOpens)
    }

    @Test fun anotherAppOfTheModuleOpensTooUntilTheSameEnd() = protectedApp {
        val first = core.opens.openAfterPause(ModuleSlot.SOCIAL, photos) as OpenResult.Opened
        pass(Duration.ofMinutes(4))
        assertEquals(first.until, core.opens.openTooUntil(ModuleSlot.SOCIAL, chat))
        val second = core.opens.openToo(ModuleSlot.SOCIAL, chat) as OpenResult.Opened
        assertEquals(first.until, second.until)
        assertNull(blocking.blocking(chat))
        assertEquals(1, today(ModuleSlot.SOCIAL).nudgeOpens)
        // Already open, and nothing after the end.
        assertNull(core.opens.openTooUntil(ModuleSlot.SOCIAL, chat))
        pass(Duration.ofMinutes(7))
        assertNull(core.opens.openTooUntil(ModuleSlot.SOCIAL, chat))
        assertEquals(OpenResult.NotAvailable, core.opens.openToo(ModuleSlot.SOCIAL, chat))
    }

    @Test fun anAppThatIsNotInTheModuleNeverOpens() = protectedApp {
        assertEquals(OpenResult.NotAvailable, core.opens.openAfterPause(ModuleSlot.SOCIAL, game))
        assertEquals(OpenResult.NotAvailable, core.opens.openAfterPause(ModuleSlot.PORN, "com.example.browser"))
        assertEquals(OpenResult.NotAvailable, core.opens.openWithReason(ModuleSlot.SOCIAL, photos, reason))
    }

    @Test fun commitNeedsTheWaitAndAReason() = protectedApp {
        assertTrue(core.opens.openWithReason(ModuleSlot.GAMING, game, reason) is OpenResult.WaitNotOver)
        core.opens.startWait(ModuleSlot.GAMING)
        pass(Duration.ofSeconds(10))
        val early = core.opens.openWithReason(ModuleSlot.GAMING, game, reason)
        assertEquals(OpenResult.WaitNotOver(20), early)
        pass(Duration.ofSeconds(21))
        assertEquals(OpenResult.ReasonTooShort, core.opens.openWithReason(ModuleSlot.GAMING, game, "bored"))
        assertTrue(core.opens.openWithReason(ModuleSlot.GAMING, game, reason) is OpenResult.Opened)
        assertNull(blocking.blocking(game))
        assertEquals(reason, snapshot.journal.commitReasons.single().text)
    }

    @Test fun theWaitCountsOnlyWhileTheAppIsInFront() = protectedApp {
        core.opens.startWait(ModuleSlot.GAMING)
        pass(Duration.ofSeconds(10))
        core.lifecycle.wentAway()
        pass(Duration.ofMinutes(5))
        core.opens.startWait(ModuleSlot.GAMING)
        assertEquals(OpenResult.WaitNotOver(20), core.opens.openWithReason(ModuleSlot.GAMING, game, reason))
        core.lifecycle.wentAway()
        pass(Duration.ofMinutes(11))
        core.opens.startWait(ModuleSlot.GAMING)
        assertEquals(OpenResult.WaitNotOver(30), core.opens.openWithReason(ModuleSlot.GAMING, game, reason))
    }

    @Test fun aTypedReasonIsKeptForThisWaitOnly() = protectedApp {
        core.opens.startWait(ModuleSlot.GAMING)
        core.opens.saveReasonDraft(ModuleSlot.GAMING, "ranked")
        app.restart()
        core.device.load()
        assertEquals("ranked", core.opens.reasonDraft(ModuleSlot.GAMING))
        core.lifecycle.wentAway()
        pass(Duration.ofMinutes(11))
        assertNull(core.opens.reasonDraft(ModuleSlot.GAMING))
        core.opens.startWait(ModuleSlot.GAMING)
        assertTrue(snapshot.journal.commitReasonDrafts.isEmpty())
    }

    @Test fun anOpenSurvivesARestartAndStillEnds() = protectedApp {
        core.opens.openAfterPause(ModuleSlot.SOCIAL, photos)
        app.restart()
        refresh()
        assertNull(blocking.blocking(photos))
        // How long the phone was off is not known (SC-6), so the end comes later, but it comes.
        clock.reboot(off = Duration.ofMinutes(12))
        app.restart()
        refresh()
        pass(Duration.ofMinutes(11))
        assertNotNull(blocking.blocking(photos))
    }

    @Test fun theSelfCheckLeavesAnOpenAppAlone() = protectedApp {
        core.opens.openAfterPause(ModuleSlot.SOCIAL, photos)
        refresh()
        assertNull(blocking.blocking(photos))
        assertNull(snapshot.repairNotice)
        // An edit of another module too.
        val gaming = module(ModuleSlot.GAMING)
        core.modules.save(gaming.at(Level.LOCKDOWN), gaming)
        assertNull(blocking.blocking(photos))
    }

    @Test fun closingInsteadIsCounted() = protectedApp {
        core.opens.closedInstead(ModuleSlot.SOCIAL)
        assertEquals(0, today(ModuleSlot.SOCIAL).nudgeOpens)
        assertEquals(1, today(ModuleSlot.SOCIAL).nudgeCloses)
    }
}
