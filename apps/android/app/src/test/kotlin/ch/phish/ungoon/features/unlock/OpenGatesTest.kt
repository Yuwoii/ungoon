package ch.phish.ungoon.features.unlock

import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.core.rules.CommitSettings
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.NudgeSettings
import ch.phish.ungoon.core.rules.ShieldTargetSet
import ch.phish.ungoon.state.AppTest
import ch.phish.ungoon.state.freshApp
import ch.phish.ungoon.state.protectedApp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** S10 and S6 on the real state layer: count first, take back when the block did not lift, never a false "open". */
class OpenGatesTest {
    private val photos = "com.example.photos"
    private val game = "com.example.blocks"
    private val reason = "ranked match with Tim, then bed"

    /** The block screen's second button, as the engine hands it over: slot and package in memory. */
    private fun AppTest.blockScreen(slot: ModuleSlot, pkg: String) =
        assertTrue(core.blockScreens.tapped(BlockScreenTap.Second(slot, pkg)))

    @Test fun thePauseComesBeforeTheOpen() = protectedApp {
        blockScreen(ModuleSlot.SOCIAL, photos)
        val pause = NudgePauseModel(core, ModuleSlot.SOCIAL)
        assertEquals("S10-Breathing", pause.stateId(core.device.now()))
        assertEquals(8, pause.secondsLeft(core.device.now()))
        pause.open()
        assertEquals(NudgePauseModel.Phase.Pausing, pause.phase)
        assertEquals(0, today(ModuleSlot.SOCIAL).nudgeOpens)
        pass(Duration.ofSeconds(8))
        assertEquals("S10-Ready", pause.stateId(core.device.now()))
        assertEquals(10, pause.opensRemaining)
        pause.open()
        assertTrue(pause.phase is NudgePauseModel.Phase.Done)
        assertEquals(1, today(ModuleSlot.SOCIAL).nudgeOpens)
        assertNull(blocking.blocking(photos))
    }

    @Test fun anOpenThatDidNotLiftIsTakenBackAndSaidSo() = protectedApp {
        blockScreen(ModuleSlot.SOCIAL, photos)
        val pause = NudgePauseModel(core, ModuleSlot.SOCIAL)
        pass(Duration.ofSeconds(8))
        blocking.isDiskFull = true
        pause.open()
        assertTrue(pause.hasFailed)
        assertEquals(NudgePauseModel.Phase.Pausing, pause.phase)
        assertEquals(0, today(ModuleSlot.SOCIAL).nudgeOpens)
        assertNotNull(blocking.blocking(photos))
    }

    @Test fun noOpensLeftShowsTheCap() = freshApp {
        app.seedModules(app.standardModules().map { if (it.id == ModuleSlot.SOCIAL) it.copy(nudge = NudgeSettings(openCap = 1)) else it })
        refresh()
        blockScreen(ModuleSlot.SOCIAL, photos)
        val first = NudgePauseModel(core, ModuleSlot.SOCIAL)
        pass(Duration.ofSeconds(8))
        first.open()
        pass(Duration.ofMinutes(11))
        blockScreen(ModuleSlot.SOCIAL, photos)
        assertEquals(NudgePauseModel.Phase.CapReached, NudgePauseModel(core, ModuleSlot.SOCIAL).phase)
    }

    @Test fun withoutTheBlockScreenInMemoryNothingOpens() = protectedApp {
        val pause = NudgePauseModel(core, ModuleSlot.SOCIAL)
        assertEquals(NudgePauseModel.Phase.AppUnknown, pause.phase)
        assertEquals(CommitReasonModel.Phase.AppUnknown, CommitReasonModel(core, ModuleSlot.GAMING).phase)
    }

    @Test fun notNowIsCountedAsAClose() = protectedApp {
        blockScreen(ModuleSlot.SOCIAL, photos)
        NudgePauseModel(core, ModuleSlot.SOCIAL).notNow()
        assertEquals(1, today(ModuleSlot.SOCIAL).nudgeCloses)
        assertEquals(0, today(ModuleSlot.SOCIAL).nudgeOpens)
    }

    @Test fun leavingDuringThePauseStartsItAgain() = protectedApp {
        blockScreen(ModuleSlot.SOCIAL, photos)
        val pause = NudgePauseModel(core, ModuleSlot.SOCIAL)
        pass(Duration.ofSeconds(5))
        pause.wentAway(core.device.now())
        pass(Duration.ofSeconds(30))
        pause.cameBack(core.device.now())
        assertEquals(8, pause.secondsLeft(core.device.now()))
        assertFalse(pause.canOpen(core.device.now()))
    }

    @Test fun commitNeedsTheWaitAndFifteenCharacters() = protectedApp {
        blockScreen(ModuleSlot.GAMING, game)
        val gate = CommitReasonModel(core, ModuleSlot.GAMING)
        gate.resumed()
        assertEquals(30, gate.remainingSeconds(core.device.now()))
        gate.type(reason)
        assertEquals("S6-Cooling-Ready", gate.stateId(core.device.now()))
        assertFalse(gate.canSubmit(core.device.now()))
        pass(Duration.ofSeconds(30))
        assertTrue(gate.canSubmit(core.device.now()))
        assertEquals(10, gate.openMinutes(core.device.now()))
        gate.submit()
        val done = gate.phase as CommitReasonModel.Phase.Done
        assertFalse(done.isExtension)
        assertNull(blocking.blocking(game))
        assertEquals(reason, snapshot.journal.commitReasons.single().text)
    }

    @Test fun tooShortShowsOnlyAfterTheFieldWasLeft() = protectedApp {
        blockScreen(ModuleSlot.GAMING, game)
        val gate = CommitReasonModel(core, ModuleSlot.GAMING)
        gate.type("bored")
        assertFalse(gate.isTooShort)
        gate.fieldLeft()
        assertTrue(gate.isTooShort)
        assertEquals("S6-TooShort", gate.stateId(core.device.now()))
    }

    @Test fun theWaitAndTheTextSurviveAShortAbsence() = protectedApp {
        blockScreen(ModuleSlot.GAMING, game)
        val gate = CommitReasonModel(core, ModuleSlot.GAMING)
        gate.resumed()
        gate.type("ranked match")
        pass(Duration.ofSeconds(10))
        gate.paused()
        pass(Duration.ofMinutes(5))
        gate.type("")
        gate.resumed()
        assertEquals("ranked match", gate.reason)
        assertEquals(20, gate.remainingSeconds(core.device.now()))
    }

    @Test fun usedMinutesGiveTheExtensionAndAreSaid() = freshApp {
        app.seedModules(
            app.standardModules().map { if (it.id == ModuleSlot.GAMING) it.copy(commit = CommitSettings(allowanceMinutes = 0)) else it },
        )
        refresh()
        blockScreen(ModuleSlot.GAMING, game)
        val gate = CommitReasonModel(core, ModuleSlot.GAMING)
        gate.resumed()
        assertTrue(gate.isAllowanceUsed(core.device.now()))
        assertEquals(5, gate.openMinutes(core.device.now()))
        gate.type(reason)
        pass(Duration.ofSeconds(30))
        gate.submit()
        assertTrue((gate.phase as CommitReasonModel.Phase.Done).isExtension)
        assertEquals("S6-AllowanceUsed", gate.stateId(core.device.now()))
    }

    @Test fun aFailedCommitOpenCostsNothing() = protectedApp {
        blockScreen(ModuleSlot.GAMING, game)
        val gate = CommitReasonModel(core, ModuleSlot.GAMING)
        gate.resumed()
        gate.type(reason)
        pass(Duration.ofSeconds(30))
        blocking.isDiskFull = true
        gate.submit()
        assertTrue(gate.hasFailed)
        assertEquals(CommitReasonModel.Phase.Waiting, gate.phase)
        assertEquals(0, today(ModuleSlot.GAMING).commitOpens)
        assertNotNull(blocking.blocking(game))
    }

    @Test fun aModuleNotAtCommitHasNoReasonGate() = protectedApp {
        blockScreen(ModuleSlot.SOCIAL, photos)
        assertEquals(CommitReasonModel.Phase.NotAvailable, CommitReasonModel(core, ModuleSlot.SOCIAL).phase)
    }

    /** The app was moved out of the module after the block screen: the open is refused for good, not "Try again". */
    private suspend fun AppTest.takeOut(slot: ModuleSlot) = core.device.update { snapshot ->
        snapshot.copy(modules = snapshot.modules.map { if (it.id == slot) it.copy(targets = ShieldTargetSet.empty) else it })
    }

    @Test fun aQuickReturnKeepsTheNewestText() = protectedApp {
        blockScreen(ModuleSlot.GAMING, game)
        val gate = CommitReasonModel(core, ModuleSlot.GAMING)
        gate.resumed()
        gate.type("bored")
        gate.fieldLeft()
        // Back before the draft was saved (app switcher): what is typed and the hint stay.
        gate.resumed()
        assertEquals("bored", gate.reason)
        assertTrue(gate.isTooShort)
    }

    @Test fun aLongAbsenceStartsTheTextAgain() = protectedApp {
        blockScreen(ModuleSlot.GAMING, game)
        val gate = CommitReasonModel(core, ModuleSlot.GAMING)
        gate.resumed()
        gate.type("ranked match")
        pass(Duration.ofSeconds(10))
        gate.paused()
        pass(Duration.ofMinutes(11))
        gate.resumed()
        assertEquals("", gate.reason)
        assertEquals(30, gate.remainingSeconds(core.device.now()))
    }

    @Test fun aCommitOpenForAChangedModuleSaysTheWayChanged() = protectedApp {
        blockScreen(ModuleSlot.GAMING, game)
        val gate = CommitReasonModel(core, ModuleSlot.GAMING)
        gate.resumed()
        gate.type(reason)
        pass(Duration.ofSeconds(30))
        takeOut(ModuleSlot.GAMING)
        gate.submit()
        assertFalse(gate.hasFailed)
        assertEquals(CommitReasonModel.Phase.NotAvailable, gate.phase)
    }

    @Test fun aPauseOpenForAChangedModuleSaysTheWayChanged() = protectedApp {
        blockScreen(ModuleSlot.SOCIAL, photos)
        val pause = NudgePauseModel(core, ModuleSlot.SOCIAL)
        pass(Duration.ofSeconds(8))
        takeOut(ModuleSlot.SOCIAL)
        pause.open()
        assertFalse(pause.hasFailed)
        assertEquals("S10-NotAvailable", pause.stateId(core.device.now()))
        assertEquals(0, today(ModuleSlot.SOCIAL).nudgeOpens)
    }
}
