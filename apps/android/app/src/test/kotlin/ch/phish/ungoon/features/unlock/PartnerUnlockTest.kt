package ch.phish.ungoon.features.unlock

import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.UnlockRequestLimit
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.state.protectedApp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** S8 and S9 on the real state layer and the fake server. */
class PartnerUnlockTest {
    private val porn = ModuleSlot.PORN
    private val browser = "com.example.browser"

    @Test fun onlyMinutesAndAPresetReasonGoOut() = protectedApp {
        val ask = AskPartnerModel(core, porn)
        assertEquals("S8-Compose", ask.stateId)
        assertEquals(15, ask.minutes)
        ask.choose(30)
        ask.choose(7) // not offered
        ask.toggle(UnlockPresetReason.WORK)
        assertTrue(ask.send())
        val sent = partners.unlockPayloads.single()
        assertEquals(30, sent.requestedMinutes)
        assertEquals(UnlockPresetReason.WORK, sent.reasonCode)
        assertTrue(core.unlocks.phase(porn) is UnlockRequestPhase.Waiting)
    }

    @Test fun offlineIsNotSentAndNeverQueued() = protectedApp {
        partners.isOffline = true
        val ask = AskPartnerModel(core, porn)
        assertFalse(ask.send())
        assertEquals(AskPartnerModel.Phase.Offline, ask.phase)
        assertTrue(partners.unlockPayloads.isEmpty())
        assertNull(core.unlocks.request(porn))
        // Coming back online sends nothing by itself.
        partners.isOffline = false
        refresh()
        assertTrue(partners.unlockPayloads.isEmpty())
        assertTrue(ask.send())
        assertEquals(1, partners.unlockPayloads.size)
    }

    @Test fun aSecondAskSoonAfterShowsWhenItIsPossibleAgain() = protectedApp {
        assertTrue(AskPartnerModel(core, porn).send())
        core.unlocks.withdraw(porn)
        val again = AskPartnerModel(core, porn)
        val limit = (again.phase as AskPartnerModel.Phase.LimitReached).limit
        assertTrue(limit is UnlockRequestLimit.TooSoon)
        assertFalse(again.send())
    }

    @Test fun withoutAPartnerNothingIsSent() = protectedApp(paired = false) {
        val ask = AskPartnerModel(core, porn)
        assertFalse(ask.send())
        assertEquals(AskPartnerModel.Phase.Failed, ask.phase)
    }

    @Test fun anApprovalIsCheckedWithTheServerAndOpens() = protectedApp {
        AskPartnerModel(core, porn).send()
        val status = UnlockStatusModel(core, porn)
        status.refresh()
        assertEquals("S9-Waiting", status.stateId(core.device.now()))
        assertTrue(status.offersGetHelp(core.device.now()))
        partners.answerMine(core.unlocks.request(porn)!!.id, isApproved = true, minutes = 15)
        status.refresh()
        assertEquals("S9-Active", status.stateId(core.device.now()))
        assertNull(blocking.blocking(browser))
        pass(Duration.ofMinutes(16))
        assertEquals("S9-Ended", status.stateId(core.device.now()))
        assertTrue(status.offersOk(core.device.now()))
        status.acknowledge()
        assertNull(core.unlocks.request(porn))
    }

    @Test fun anApprovalThatDidNotLiftOffersTryAgain() = protectedApp {
        AskPartnerModel(core, porn).send()
        partners.answerMine(core.unlocks.request(porn)!!.id, isApproved = true)
        blocking.isDiskFull = true
        val status = UnlockStatusModel(core, porn)
        status.refresh()
        assertEquals(UnlockStatusModel.Problem.NOT_OPENED, status.problem)
        assertTrue(status.offersRetryApply(core.device.now()))
        assertNotNull(blocking.blocking(browser))
        blocking.isDiskFull = false
        status.retryApply()
        assertNull(status.problem)
        assertEquals("S9-Active", status.stateId(core.device.now()))
    }

    @Test fun noAnswerOffersToLowerTheLevelOutsideALockPeriod() = protectedApp {
        AskPartnerModel(core, porn).send()
        pass(Duration.ofMinutes(31))
        val status = UnlockStatusModel(core, porn)
        assertEquals("S9-NoAnswer", status.stateId(core.device.now()))
        assertTrue(status.offersLowerLevel(core.device.now()))
        assertNotNull(blocking.blocking(browser))
    }

    @Test fun duringALockPeriodLoweringIsNotOffered() = protectedApp {
        AskPartnerModel(core, ModuleSlot.GAMBLING).send()
        pass(Duration.ofMinutes(31))
        assertFalse(UnlockStatusModel(core, ModuleSlot.GAMBLING).offersLowerLevel(core.device.now()))
    }

    @Test fun withdrawingOfflineKeepsTheRequestAndSaysSo() = protectedApp {
        AskPartnerModel(core, porn).send()
        val status = UnlockStatusModel(core, porn)
        partners.isOffline = true
        status.withdraw()
        assertEquals(UnlockStatusModel.Problem.WITHDRAW_OFFLINE, status.problem)
        assertEquals("S9-Waiting", status.stateId(core.device.now()))
        partners.isOffline = false
        status.withdraw()
        assertNull(status.problem)
        assertEquals("S9-Withdrawn", status.stateId(core.device.now()))
    }
}
