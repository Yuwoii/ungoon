package ch.phish.ungoon.features.onboarding

import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The phone as the settings left it. Only what is set here is on. */
private class Phone(vararg on: AccessStep, val hasNotifications: Boolean = true) : AccessReader {
    val on = on.toMutableSet()
    var reads = 0

    override suspend fun isOn(step: AccessStep): Boolean {
        reads++
        return step in on
    }

    override fun applies(step: AccessStep) = step != AccessStep.NOTIFICATIONS || hasNotifications
}

class AccessFlowTest {
    private fun step(step: AccessStep, number: Int, count: Int, isOn: Boolean? = null) =
        AccessPhase.Step(step, number, count, isOn)

    @Test fun approvedPhoneIsAskedNothing() = runTest {
        val flow = AccessFlow(Phone(AccessStep.USAGE, AccessStep.OVERLAY))
        flow.start()
        assertEquals(AccessPhase.Resumed, flow.phase.value)
        flow.resume()
        assertEquals(AccessPhase.Done(AccessOutcome.APPROVED), flow.phase.value)

        val notNow = AccessFlow(Phone(AccessStep.USAGE, AccessStep.OVERLAY))
        notNow.start()
        notNow.backToHome()
        assertEquals(AccessPhase.Done(AccessOutcome.CANCELLED), notNow.phase.value)
    }

    @Test fun preAlertFirstThenOnlyTheMissingSteps() = runTest {
        val phone = Phone(AccessStep.OVERLAY, AccessStep.BATTERY)
        val flow = AccessFlow(phone)
        flow.start()
        assertEquals(AccessPhase.PreAlert, flow.phase.value)
        flow.continueFromPreAlert()
        assertEquals(step(AccessStep.USAGE, 1, 2), flow.phase.value)
    }

    @Test fun aResumeWithoutVisitReadsNothing() = runTest {
        val phone = Phone()
        val flow = AccessFlow(phone)
        flow.start()
        flow.continueFromPreAlert()
        val reads = phone.reads
        flow.returned()
        assertEquals(reads, phone.reads)
        assertEquals(step(AccessStep.USAGE, 1, 4), flow.phase.value)
    }

    @Test fun stillOffAfterReturnSaysSoAndStays() = runTest {
        val flow = AccessFlow(Phone())
        flow.start()
        flow.continueFromPreAlert()
        flow.leftForSettings()
        flow.returned()
        assertEquals(step(AccessStep.USAGE, 1, 4, isOn = false), flow.phase.value)
    }

    @Test fun onAfterReturnGoesToTheNextStepThenOptionalThenDone() = runTest {
        val phone = Phone()
        val flow = AccessFlow(phone)
        flow.start()
        flow.continueFromPreAlert()
        phone.on += AccessStep.USAGE
        flow.leftForSettings()
        flow.returned()
        assertEquals(step(AccessStep.OVERLAY, 2, 4), flow.phase.value)
        phone.on += AccessStep.OVERLAY
        flow.leftForSettings()
        flow.returned()
        assertEquals(step(AccessStep.NOTIFICATIONS, 3, 4), flow.phase.value)
        flow.notNow()
        assertEquals(step(AccessStep.BATTERY, 4, 4), flow.phase.value)
        flow.notNow()
        assertEquals(AccessPhase.Done(AccessOutcome.APPROVED), flow.phase.value)
    }

    @Test fun noNotificationStepBeforeAndroid13() = runTest {
        val phone = Phone(AccessStep.USAGE, AccessStep.BATTERY, hasNotifications = false)
        val flow = AccessFlow(phone)
        flow.start()
        flow.continueFromPreAlert()
        assertEquals(step(AccessStep.OVERLAY, 1, 1), flow.phase.value)
    }

    @Test fun notNowOnARequiredStepIsO3AndBackToHomeKeepsTheModuleWaiting() = runTest {
        val flow = AccessFlow(Phone())
        flow.start()
        flow.continueFromPreAlert()
        flow.notNow()
        assertEquals(AccessPhase.Denied, flow.phase.value)
        assertTrue(flow.wasDeniedShown)
        flow.backToHome()
        assertEquals(AccessPhase.Done(AccessOutcome.DENIED), flow.phase.value)
    }

    @Test fun turnedOnInSettingsWhileO3IsUpIsResume() = runTest {
        val phone = Phone()
        val flow = AccessFlow(phone)
        flow.start()
        flow.continueFromPreAlert()
        flow.notNow()
        phone.on += setOf(AccessStep.USAGE, AccessStep.OVERLAY)
        flow.returned()
        assertEquals(AccessPhase.Resumed, flow.phase.value)
        flow.resume()
        assertEquals(AccessPhase.Done(AccessOutcome.APPROVED), flow.phase.value)
    }

    @Test fun onlyOneOnIsNoResume() = runTest {
        val phone = Phone()
        val flow = AccessFlow(phone)
        flow.start()
        flow.continueFromPreAlert()
        flow.notNow()
        phone.on += AccessStep.USAGE
        flow.returned()
        assertEquals(AccessPhase.Denied, flow.phase.value)
    }

    @Test fun tryAgainStartsAtTheFirstMissingRequiredStep() = runTest {
        val phone = Phone()
        val flow = AccessFlow(phone)
        flow.start()
        flow.continueFromPreAlert()
        flow.notNow()
        phone.on += AccessStep.USAGE
        flow.tryAgain()
        assertEquals(step(AccessStep.OVERLAY, 2, 2), flow.phase.value)
    }

    @Test fun backBeforeO3CancelsAfterItKeepsWaiting() = runTest {
        val first = AccessFlow(Phone())
        first.start()
        first.leave()
        assertEquals(AccessPhase.Done(AccessOutcome.CANCELLED), first.phase.value)

        val second = AccessFlow(Phone())
        second.start()
        second.continueFromPreAlert()
        second.notNow()
        second.tryAgain()
        second.leave()
        assertEquals(AccessPhase.Done(AccessOutcome.DENIED), second.phase.value)
    }

    @Test fun aRequiredSwitchedOffDuringAnOptionalStepEndsInO3() = runTest {
        val phone = Phone()
        val flow = AccessFlow(phone)
        flow.start()
        flow.continueFromPreAlert()
        phone.on += setOf(AccessStep.USAGE, AccessStep.OVERLAY, AccessStep.NOTIFICATIONS)
        flow.leftForSettings()
        flow.returned()
        assertEquals(step(AccessStep.BATTERY, 4, 4), flow.phase.value)
        phone.on -= AccessStep.OVERLAY
        flow.notNow()
        assertEquals(AccessPhase.Denied, flow.phase.value)
    }

    @Test fun backOnResumeIsTheSameExitAsNotNow() = runTest {
        // Reached with both already on: nothing was refused, so Back must not keep the module waiting.
        val back = AccessFlow(Phone(AccessStep.USAGE, AccessStep.OVERLAY))
        back.start()
        back.leave()
        assertEquals(AccessPhase.Done(AccessOutcome.CANCELLED), back.phase.value)

        // Reached after O3: both exits keep the module waiting.
        val phone = Phone()
        val afterO3 = AccessFlow(phone)
        afterO3.start()
        afterO3.continueFromPreAlert()
        afterO3.notNow()
        phone.on += setOf(AccessStep.USAGE, AccessStep.OVERLAY)
        afterO3.returned()
        assertEquals(AccessPhase.Resumed, afterO3.phase.value)
        afterO3.leave()
        assertEquals(AccessPhase.Done(AccessOutcome.DENIED), afterO3.phase.value)
    }

    @Test fun o3SurvivesANewProcessAndBackStillKeepsTheModuleWaiting() = runTest {
        val phone = Phone()
        val first = AccessFlow(phone)
        first.start()
        first.continueFromPreAlert()
        first.notNow()
        val kept = AccessMemory.decode(first.memory?.encode())

        val second = AccessFlow(phone, kept)
        second.start()
        assertEquals(AccessPhase.Denied, second.phase.value)
        assertTrue(second.wasDeniedShown)
        second.leave()
        assertEquals(AccessPhase.Done(AccessOutcome.DENIED), second.phase.value)
    }

    @Test fun aStepSurvivesANewProcessAndIsReadAgainAtOnce() = runTest {
        val phone = Phone()
        val first = AccessFlow(phone)
        first.start()
        first.continueFromPreAlert()
        first.leftForSettings()
        val kept = AccessMemory.decode(first.memory?.encode())
        phone.on += AccessStep.USAGE

        val second = AccessFlow(phone, kept)
        second.start()
        assertEquals(step(AccessStep.OVERLAY, 2, 4), second.phase.value)
    }

    @Test fun o3RestoredWithBothOnIsResume() = runTest {
        val phone = Phone()
        val first = AccessFlow(phone)
        first.start()
        first.continueFromPreAlert()
        first.notNow()
        val kept = first.memory
        phone.on += setOf(AccessStep.USAGE, AccessStep.OVERLAY)
        val second = AccessFlow(phone, kept)
        second.start()
        assertEquals(AccessPhase.Resumed, second.phase.value)
    }

    @Test fun unreadableMemoryStartsAgain() = runTest {
        assertEquals(null, AccessMemory.decode(null))
        assertEquals(null, AccessMemory.decode("garbage"))
        assertEquals(null, AccessMemory.decode("USAGE|USAGE,NOPE|0"))
        val flow = AccessFlow(Phone(), AccessMemory.decode("x|y"))
        flow.start()
        assertEquals(AccessPhase.PreAlert, flow.phase.value)
        assertEquals(null, flow.memory)
    }

    @Test fun makerHints() {
        assertEquals(MakerHint.NEVER_SLEEPING, MakerHint.of("samsung"))
        assertEquals(MakerHint.AUTOSTART, MakerHint.of("Xiaomi"))
        assertEquals(MakerHint.AUTOSTART, MakerHint.of("OnePlus "))
        assertEquals(null, MakerHint.of("Google"))
    }
}
