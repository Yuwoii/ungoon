package ch.phish.ungoon.features.onboarding

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.partner.PartnerError
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private class Calls(override var isSignedIn: Boolean = true) : SupporterCalls {
    var lookUpAnswer: Outcome<String, PartnerError> = Outcome.Success("Alex")
    var acceptAnswer: Outcome<Unit, PartnerError> = Outcome.ok
    var stores = true
    val log = mutableListOf<String>()

    override suspend fun lookUp(code: String) = lookUpAnswer.also { log += "lookUp $code" }
    override suspend fun accept(code: String) = acceptAnswer.also { log += "accept $code" }
    override suspend fun finish() = stores.also { log += "finish" }
    override suspend fun skip() = stores.also { log += "skip" }
}

class SupporterFlowTest {
    @Test fun aPastedMessageGivesTheCode() {
        val flow = SupporterFlow(Calls())
        flow.paste("Be my Loggout partner? Code K7P2-XQ9M (valid 24 h). — Alex")
        assertEquals("K7P2XQ9M", flow.state.value.code)
        assertTrue(flow.state.value.canContinue)
    }

    @Test fun signedInPathConfirmsThenFinishesAsSupport() = runTest {
        val calls = Calls()
        val flow = SupporterFlow(calls)
        flow.type("k7p2-xq9m")
        flow.continueFromEntry()
        assertEquals(SupporterStep.CONFIRM, flow.state.value.step)
        assertEquals("Alex", flow.state.value.inviter)
        flow.accept()
        assertEquals(SupporterStep.DONE, flow.state.value.step)
        assertEquals(listOf("lookUp K7P2XQ9M", "accept K7P2XQ9M", "finish"), calls.log)
    }

    @Test fun signedOutGoesThroughSignInFirst() = runTest {
        val calls = Calls(isSignedIn = false)
        val flow = SupporterFlow(calls)
        flow.type("K7P2XQ9M")
        flow.continueFromEntry()
        assertEquals(SupporterStep.SIGN_IN, flow.state.value.step)
        assertTrue(calls.log.isEmpty())
        flow.signedIn()
        assertEquals(SupporterStep.CONFIRM, flow.state.value.step)
    }

    @Test fun anIncompleteCodeAsksNothing() = runTest {
        val calls = Calls()
        val flow = SupporterFlow(calls)
        flow.type("K7P2")
        flow.continueFromEntry()
        assertEquals(SupporterStep.ENTRY, flow.state.value.step)
        assertTrue(calls.log.isEmpty())
    }

    @Test fun aRefusedCodeStaysOnEntryWithTheReason() = runTest {
        val calls = Calls().apply { lookUpAnswer = Outcome.Refused(PartnerError.InvalidCode) }
        val flow = SupporterFlow(calls)
        flow.type("K7P2XQ9M")
        flow.continueFromEntry()
        assertEquals(SupporterStep.ENTRY, flow.state.value.step)
        assertEquals(PartnerError.InvalidCode, flow.state.value.error)
        flow.type("K7P2XQ9N")
        assertNull(flow.state.value.error)
    }

    @Test fun aRefusedAcceptIsNotDoneAndTheFirstRunGoesOn() = runTest {
        val calls = Calls().apply { acceptAnswer = Outcome.Refused(PartnerError.PartnerCap) }
        val flow = SupporterFlow(calls)
        flow.type("K7P2XQ9M")
        flow.continueFromEntry()
        flow.accept()
        assertEquals(SupporterStep.ENTRY, flow.state.value.step)
        assertEquals(PartnerError.PartnerCap, flow.state.value.error)
        assertFalse("finish" in calls.log)
    }

    @Test fun pairedButNotStoredSaysSoAndRetriesOnlyTheFinish() = runTest {
        val calls = Calls().apply { stores = false }
        val flow = SupporterFlow(calls)
        flow.type("K7P2XQ9M")
        flow.continueFromEntry()
        flow.accept()
        assertTrue(flow.state.value.notStored)
        assertEquals(SupporterStep.CONFIRM, flow.state.value.step)
        calls.stores = true
        flow.finish()
        assertEquals(SupporterStep.DONE, flow.state.value.step)
        assertEquals(1, calls.log.count { it.startsWith("accept") })
    }

    @Test fun noCodeBackToHomeEndsTheFirstRunAndGoesHome() = runTest {
        val calls = Calls()
        val flow = SupporterFlow(calls)
        flow.noCode()
        flow.backToHome()
        // DONE is what takes the shell to Home (SupporterRoute); O1 is not shown again.
        assertEquals(SupporterStep.DONE, flow.state.value.step)
        assertEquals(listOf("skip"), calls.log)
    }

    @Test fun noCodeBackToHomeNotStoredSaysSoAndStays() = runTest {
        val calls = Calls().apply { stores = false }
        val flow = SupporterFlow(calls)
        flow.noCode()
        flow.backToHome()
        assertEquals(SupporterStep.NO_CODE, flow.state.value.step)
        assertTrue(flow.state.value.notStored)
        calls.stores = true
        flow.backToHome()
        assertEquals(SupporterStep.DONE, flow.state.value.step)
    }

    @Test fun theCodeIsNeverPrinted() {
        val flow = SupporterFlow(Calls())
        flow.type("K7P2XQ9M")
        assertFalse("K7P2" in flow.state.value.toString())
    }
}
