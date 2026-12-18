package ch.phish.ungoon.features.onboarding

import ch.phish.ungoon.blocking.api.BatteryStatus
import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.data.state.FirstRunIntent
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.state.NotificationPermission
import ch.phish.ungoon.features.signin.SignInStep
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The flows on the real app core over its fakes: what is stored, what is asked. */
class OnboardingCoreTest {
    private val off = BlockingPermissions(usageAccess = false, overlay = false)

    @Test fun supporterSignsInWithTheTestCodePairsAndEndsTheFirstRunAsSupport() = runTest {
        val app = FakeApp()
        app.core.lifecycle.prepare()
        val holder = SupporterHolder(app.core)
        holder.supporter.type("K7P2-XQ9M")
        holder.supporter.continueFromEntry()
        assertEquals(SupporterStep.SIGN_IN, holder.supporter.state.value.step)

        holder.signIn.typeEmail("sam@example.com")
        holder.signIn.sendCode()
        holder.signIn.typeCode("123456")
        app.partners.isSignedIn = true
        holder.signIn.signInWithCode()
        // A new account has no name yet (P2-DisplayName).
        assertEquals(SignInStep.NAME, holder.signIn.state.value.step)
        holder.signIn.typeName("Sam")
        holder.signIn.saveName()
        assertEquals(SignInStep.DONE, holder.signIn.state.value.step)
        holder.supporter.signedIn()
        assertEquals(SupporterStep.CONFIRM, holder.supporter.state.value.step)
        assertEquals("Alex", holder.supporter.state.value.inviter)

        holder.supporter.accept()
        assertEquals(SupporterStep.DONE, holder.supporter.state.value.step)
        val stored = app.core.device.snapshot!!
        assertTrue(stored.onboardingComplete)
        assertEquals(FirstRunIntent.SUPPORT, stored.firstRunIntent)
        assertEquals(listOf("Alex"), app.partners.friendList.map { it.displayName })
        // A supporter is never asked for blocking access (ON-8).
        assertTrue(app.blocking.unsettledReads.isEmpty())
    }

    @Test fun accessOnTheRealCoreReadsAgainAfterTheSettings() = runTest {
        val app = FakeApp(permissions = off)
        app.phone.permission = NotificationPermission.NOT_ASKED
        app.core.lifecycle.prepare()
        val reader = AppAccessReader(app.core, sdk = 35)
        val flow = AccessFlow(reader)
        flow.start()
        assertEquals(AccessPhase.PreAlert, flow.phase.value)
        flow.continueFromPreAlert()
        assertEquals(AccessPhase.Step(AccessStep.USAGE, 1, 4), flow.phase.value)

        app.blocking.setPermissions(BlockingPermissions(usageAccess = true, overlay = false))
        flow.leftForSettings()
        reader.forget()
        flow.returned()
        assertEquals(AccessPhase.Step(AccessStep.OVERLAY, 2, 4), flow.phase.value)

        app.blocking.setPermissions(BlockingPermissions(usageAccess = true, overlay = true))
        flow.leftForSettings()
        reader.forget()
        flow.returned()
        assertEquals(AccessPhase.Step(AccessStep.NOTIFICATIONS, 3, 4), flow.phase.value)

        app.phone.permission = NotificationPermission.ALLOWED
        flow.leftForSettings()
        flow.returned()
        assertEquals(AccessPhase.Step(AccessStep.BATTERY, 4, 4), flow.phase.value)

        app.blocking.setBattery(BatteryStatus(isExempt = true, isBackgroundRestricted = false))
        flow.leftForSettings()
        flow.returned()
        assertEquals(AccessPhase.Done(AccessOutcome.APPROVED), flow.phase.value)
    }

    @Test fun noNotificationStepOnAndroid12() = runTest {
        val app = FakeApp(permissions = off)
        app.core.lifecycle.prepare()
        assertFalse(AppAccessReader(app.core, sdk = 32).applies(AccessStep.NOTIFICATIONS))
        assertTrue(AppAccessReader(app.core, sdk = 33).applies(AccessStep.NOTIFICATIONS))
    }
}
