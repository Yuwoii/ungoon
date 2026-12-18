package ch.phish.ungoon.state

import ch.phish.ungoon.core.privacy.TamperEventKind
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.WeakeningRequestStatus
import ch.phish.ungoon.data.state.OpenWeakeningRequest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** Ports of UnlockRequestTests (UR-1 … UR-6), the state part of S8 and S9. */
class UnlockRequestsTest {
    private val slot = ModuleSlot.PORN
    private val browser = "com.example.browser"

    private suspend fun AppTest.ask(minutes: Int = 30) =
        core.unlocks.send(slot, minutes, UnlockPresetReason.WORK).valueOrNull!!

    @Test fun onlySlotLevelMinutesAndReasonAreSent() = protectedApp {
        ask()
        val sent = partners.unlockPayloads.single()
        assertEquals(slot, sent.module.slot)
        assertEquals(30, sent.requestedMinutes)
        assertTrue(core.unlocks.phase(slot) is UnlockRequestPhase.Waiting)
        assertNotNull(blocking.blocking(browser))
    }

    @Test fun anApprovalOpensForTheGrantedMinutesAndEnds() = protectedApp {
        val request = ask()
        assertTrue(core.unlocks.check(slot).valueOrNull is UnlockRequestPhase.Waiting)
        partners.answerMine(request.id, isApproved = true, minutes = 15)
        val active = core.unlocks.check(slot).valueOrNull as UnlockRequestPhase.Active
        assertEquals(15, active.minutes)
        assertNull(blocking.blocking(browser))
        assertEquals(1, today(slot).approvedUnlocks)
        pass(Duration.ofMinutes(16))
        assertNotNull(blocking.blocking(browser))
        assertTrue(core.unlocks.phase(slot) is UnlockRequestPhase.Ended)
    }

    @Test fun aFailedLiftKeepsTheApproval() = protectedApp {
        val request = ask()
        partners.answerMine(request.id, isApproved = true)
        blocking.isDiskFull = true
        core.unlocks.check(slot)
        assertTrue(core.unlocks.phase(slot) is UnlockRequestPhase.Approved)
        assertEquals(0, today(slot).approvedUnlocks)
        assertNotNull(blocking.blocking(browser))
        blocking.isDiskFull = false
        assertEquals(ApplyResult.OPENED, core.unlocks.apply(slot))
        assertNull(blocking.blocking(browser))
        assertEquals(1, today(slot).approvedUnlocks)
    }

    @Test fun anApprovalOlderThanTenMinutesOpensNothing() = protectedApp {
        val request = ask()
        partners.answerMine(request.id, isApproved = true)
        pass(Duration.ofMinutes(11))
        refresh()
        assertTrue(core.unlocks.phase(slot) is UnlockRequestPhase.ApprovalStale)
        assertNotNull(blocking.blocking(browser))
    }

    @Test fun deniedAndUnanswered() = protectedApp {
        val request = ask()
        partners.answerMine(request.id, isApproved = false)
        core.unlocks.check(slot)
        assertEquals(UnlockRequestPhase.Denied, core.unlocks.phase(slot))
        core.unlocks.acknowledge(slot)
        assertNull(core.unlocks.request(slot))
        pass(Duration.ofMinutes(11))
        ask()
        pass(Duration.ofMinutes(31))
        assertEquals(UnlockRequestPhase.NoAnswer, core.unlocks.phase(slot))
        assertNotNull(blocking.blocking(browser))
    }

    @Test fun aSecondRequestWithinTenMinutesIsNotSent() = protectedApp {
        ask()
        val problem = core.unlocks.send(ModuleSlot.SOCIAL, 15, null).errorOrNull
        assertTrue(problem is SendProblem.LimitReached)
        assertEquals(1, partners.unlockPayloads.size)
    }

    @Test fun offlineNothingIsQueued() = protectedApp {
        partners.isOffline = true
        assertEquals(SendProblem.Offline, core.unlocks.send(slot, 15, null).errorOrNull)
        assertNull(core.unlocks.request(slot))
        partners.isOffline = false
        refresh()
        assertTrue(partners.unlockPayloads.isEmpty())
        partners.nextError = PartnerError.Server
        assertEquals(SendProblem.Failed, core.unlocks.send(slot, 15, null).errorOrNull)
        ask()
    }

    @Test fun withoutAPartnerThereIsNobodyToAsk() = protectedApp(paired = false) {
        assertEquals(SendProblem.NotAvailable, core.unlocks.send(slot, 15, null).errorOrNull)
    }

    @Test fun withdrawingOfflineKeepsTheRequest() = protectedApp {
        ask()
        partners.isOffline = true
        assertEquals(PartnerError.Offline, core.unlocks.withdraw(slot))
        assertTrue(core.unlocks.phase(slot) is UnlockRequestPhase.Waiting)
        partners.isOffline = false
        assertNull(core.unlocks.withdraw(slot))
        assertEquals(UnlockRequestPhase.Withdrawn, core.unlocks.phase(slot))
    }

    @Test fun anAnswerThatCameWhileTheAppWasClosedIsAppliedAtTheNextStart() = protectedApp {
        val request = ask()
        app.restart()
        partners.answerMine(request.id, isApproved = true)
        refresh()
        assertTrue(core.unlocks.phase(slot) is UnlockRequestPhase.Active)
        assertNull(blocking.blocking(browser))
        // The server still says "approved": it must not open a second time.
        pass(Duration.ofMinutes(31))
        refresh()
        assertNotNull(blocking.blocking(browser))
        assertEquals(1, today(slot).approvedUnlocks)
    }

    @Test fun aPushAboutARequestThisPhoneDoesNotHave() = protectedApp {
        val request = ask()
        core.device.update { it.copy(unlockRequests = emptyMap()) }
        core.pushes.open(PushMessage("unlock_approved", request.id))
        assertEquals(AppRoute.UnlockStatus(slot), core.presenter.state.value.route?.route)
        assertNotNull(core.unlocks.request(slot))
    }

    @Test fun anOldApprovalPushDoesNotOpenASecondTime() = protectedApp {
        val request = ask(minutes = 5)
        partners.answerMine(request.id, isApproved = true, minutes = 5)
        assertTrue(core.unlocks.check(slot).valueOrNull is UnlockRequestPhase.Active)
        pass(Duration.ofMinutes(6))
        assertNotNull(blocking.blocking(browser))
        core.unlocks.acknowledge(slot)
        // The push is still in the shade, and the 10 minutes to apply the yes are not over.
        core.pushes.open(PushMessage("unlock_approved", request.id))
        assertNotNull(blocking.blocking(browser))
        assertEquals(1, today(slot).approvedUnlocks)
    }

    @Test fun anAdoptedApprovalOpensOnlyOnce() = protectedApp {
        val request = ask(minutes = 5)
        // Sent from another phone: this one knows nothing of it.
        core.device.update { it.copy(unlockRequests = emptyMap(), unlockHistory = emptyList()) }
        partners.answerMine(request.id, isApproved = true, minutes = 5)
        core.pushes.open(PushMessage("unlock_approved", request.id))
        assertNull(blocking.blocking(browser))
        pass(Duration.ofMinutes(6))
        assertNotNull(blocking.blocking(browser))
        core.unlocks.acknowledge(slot)
        core.pushes.open(PushMessage("unlock_approved", request.id))
        assertNotNull(blocking.blocking(browser))
        assertEquals(1, today(slot).approvedUnlocks)
    }

    @Test fun unpairingEndsAWaitingRequest() = protectedApp {
        val request = ask()
        core.partners.unpair()
        assertEquals(UnlockRequestPhase.Withdrawn, core.unlocks.phase(slot))
        assertEquals(UnlockRequestStatus.CANCELLED, snapshot.unlockHistory.single { it.sentAt == request.sentAt }.status)
    }

    @Test fun offlineAWaitingRequestIsKept() = protectedApp {
        ask()
        partners.isOffline = true
        app.accounts.isOffline = true
        app.restart()
        refresh()
        assertTrue(core.unlocks.phase(slot) is UnlockRequestPhase.Waiting)
    }
}

/** Ports of WeakeningRequestTests and UnpairLeftoverTests (LV-11 "Ask partner"). */
class WeakeningRequestsTest {
    private val slot = ModuleSlot.PORN

    private suspend fun AppTest.ask(level: Level = Level.COMMIT): OpenWeakeningRequest {
        val porn = module(slot)
        return core.modules.requests.ask(porn, porn.at(level)).valueOrNull!!
    }

    @Test fun theSameEditFindsTheOpenRequestAgain() = protectedApp {
        val open = ask()
        val porn = module(slot)
        assertEquals(open, core.modules.requests.open(porn, porn.at(Level.COMMIT), isDelete = false))
        assertNull(core.modules.requests.open(porn, porn.at(Level.NUDGE), isDelete = false))
        assertEquals(listOf(open), core.requests.myWeakenings)
        app.restart()
        core.device.load()
        assertEquals(open, core.modules.requests.request(slot))
    }

    @Test fun anApprovalIsAppliedAtTheNextReturnAndReportedOnce() = protectedApp {
        val open = ask()
        refresh()
        assertEquals(Level.LOCKDOWN, module(slot).level)
        partners.answerWeakening(open.id, WeakeningRequestStatus.APPROVED)
        refresh()
        assertEquals(Level.COMMIT, module(slot).level)
        assertTrue(snapshot.weakeningRequests.isEmpty())
        assertEquals(listOf(TamperEventKind.MODULE_WEAKENED), reports)
    }

    @Test fun aNoStaysUntilItWasSeen() = protectedApp {
        val open = ask()
        partners.answerWeakening(open.id, WeakeningRequestStatus.DENIED)
        refresh()
        assertEquals(WeakeningAnswer.DENIED, core.modules.requests.check(slot).valueOrNull)
        assertEquals(Level.LOCKDOWN, module(slot).level)
        core.modules.requests.acknowledge(slot)
        assertNull(core.modules.requests.request(slot))
    }

    @Test fun anEditOrThe24HoursEndTheRequest() = protectedApp {
        val first = ask()
        core.modules.startWaiting(module(slot).at(Level.COMMIT))
        assertNull(core.modules.requests.request(slot))
        assertEquals(
            WeakeningRequestStatus.WITHDRAWN, partners.weakeningRequestStatus(first.id).valueOrNull,
        )
        core.modules.cancelWaiting(slot)
        val second = ask(Level.NUDGE)
        val porn = module(slot)
        core.modules.save(porn.copy(targets = ch.phish.ungoon.fake.FakeApp.targets("com.example.browser", "com.example.x")), porn)
        partners.answerWeakening(second.id, WeakeningRequestStatus.APPROVED)
        refresh()
        assertEquals(Level.LOCKDOWN, module(slot).level)
    }

    @Test fun aNewRequestReplacesTheOlderOne() = protectedApp {
        val first = ask()
        val second = ask(Level.NUDGE)
        assertEquals(second, core.modules.requests.request(slot))
        assertEquals(WeakeningRequestStatus.WITHDRAWN, partners.weakeningRequestStatus(first.id).valueOrNull)
    }

    @Test fun offlineNothingIsRememberedAndAnOpenOneIsKept() = protectedApp {
        partners.isOffline = true
        val porn = module(slot)
        assertEquals(PartnerError.Offline, core.modules.requests.ask(porn, porn.at(Level.COMMIT)).errorOrNull)
        assertTrue(snapshot.weakeningRequests.isEmpty())
        partners.isOffline = false
        ask()
        partners.isOffline = true
        refresh()
        assertNotNull(core.modules.requests.request(slot))
    }

    @Test fun aLockPeriodSetMeanwhileBeatsALateApproval() = protectedApp {
        val open = ask()
        // The base the partner was asked about no longer exists.
        core.device.update { snapshot -> snapshot.withModule(module(slot).copy(nudge = module(slot).nudge.copy(openCap = 3))) }
        partners.answerWeakening(open.id, WeakeningRequestStatus.APPROVED)
        refresh()
        assertEquals(Level.LOCKDOWN, module(slot).level)
        assertTrue(snapshot.weakeningRequests.isEmpty())
    }

    @Test fun unpairingEndsItAndALateYesAppliesNothing() = protectedApp {
        val open = ask()
        core.partners.unpair()
        assertTrue(snapshot.weakeningRequests.isEmpty())
        partners.answerWeakening(open.id, WeakeningRequestStatus.APPROVED)
        refresh()
        assertEquals(Level.LOCKDOWN, module(slot).level)
    }

    @Test fun anApprovedDeleteRemovesTheModule() = protectedApp {
        val porn = module(slot)
        val open = core.modules.requests.ask(porn, porn, isDelete = true).valueOrNull!!
        partners.answerWeakening(open.id, WeakeningRequestStatus.APPROVED)
        refresh()
        assertNull(snapshot.module(slot))
    }

    @Test fun anApprovalThatCannotBeSavedIsThereForTheNextTry() = protectedApp {
        val open = ask()
        partners.answerWeakening(open.id, WeakeningRequestStatus.APPROVED)
        onAFullDisk { assertEquals(WeakeningAnswer.NOT_APPLIED, core.modules.requests.check(slot).valueOrNull) }
        assertEquals(open, core.modules.requests.request(slot))
        assertEquals(Level.LOCKDOWN, module(slot).level)
        assertEquals(WeakeningAnswer.APPLIED, core.modules.requests.check(slot).valueOrNull)
        assertEquals(Level.COMMIT, module(slot).level)
        assertTrue(snapshot.weakeningRequests.isEmpty())
    }

    @Test fun anApprovedDeleteThatCannotBeSavedIsThereForTheNextTry() = protectedApp {
        val porn = module(slot)
        val open = core.modules.requests.ask(porn, porn, isDelete = true).valueOrNull!!
        partners.answerWeakening(open.id, WeakeningRequestStatus.APPROVED)
        onAFullDisk { assertEquals(WeakeningAnswer.NOT_APPLIED, core.modules.requests.check(slot).valueOrNull) }
        assertEquals(porn, module(slot))
        assertEquals(WeakeningAnswer.APPLIED, core.modules.requests.check(slot).valueOrNull)
        assertNull(snapshot.module(slot))
    }

    @Test fun anEditThatIsNotSavedLeavesTheRequestWithThePartner() = protectedApp {
        val open = ask()
        val porn = module(slot)
        val stricter = porn.copy(targets = ch.phish.ungoon.fake.FakeApp.targets("com.example.browser", "com.example.x"))
        onAFullDisk {
            assertEquals(EditResult.NOT_SAVED, core.modules.save(stricter, porn))
            assertNull(core.modules.startWaiting(porn.at(Level.COMMIT)))
        }
        assertEquals(open, core.modules.requests.request(slot))
        assertEquals(WeakeningRequestStatus.PENDING, partners.weakeningRequestStatus(open.id).valueOrNull)
    }

    @Test fun onlyNoConnectionIsCalledOffline() = protectedApp(agreed = false) {
        val porn = module(slot)
        core.consent.hide()
        app.restart()
        // The overall view is not confirmed since the start, so it has to be written before anything else goes out.
        app.accounts.isOffline = true
        refresh()
        app.accounts.isOffline = false
        app.accounts.nextError = PartnerError.Server
        assertEquals(PartnerError.Server, core.modules.requests.ask(porn, porn.at(Level.COMMIT)).errorOrNull)
        app.accounts.nextError = PartnerError.Server
        assertEquals(SendProblem.Failed, core.unlocks.send(slot, 15, null).errorOrNull)
        app.accounts.nextError = PartnerError.Offline
        assertEquals(SendProblem.Offline, core.unlocks.send(slot, 15, null).errorOrNull)
        assertTrue(partners.unlockPayloads.isEmpty())
    }
}
