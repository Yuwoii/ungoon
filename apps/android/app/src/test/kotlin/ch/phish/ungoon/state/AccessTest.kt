package ch.phish.ungoon.state

import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.blocking.BlockingNotice
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.core.privacy.TamperEventKind
import ch.phish.ungoon.core.privacy.WireAuthStatus
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakePhone
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** Ports of FalseRevocationTests and the revocation tests of AppModelTests (TA-1, TA-6, T6). */
class AccessTest {
    private val secondLook = Duration.ofSeconds(61)

    private fun AppTest.brokenStreaks() = snapshot.modules.count { today(it.id).authorizationRevoked }

    @Test fun anUnclearAnswerAtTheStartIsNoSwitchOff() = freshApp {
        app.pair()
        app.seedModules()
        app.restart()
        blocking.unsettledReads += listOf(unsettled, unsettled)
        refresh()
        pass(secondLook)
        assertNull(core.access.state.value.takeover)
        assertEquals(BlockingAuthorization.APPROVED, core.access.state.value.authorization)
        assertEquals(0, brokenStreaks())
        assertTrue(reports.isEmpty())
        assertEquals(WireAuthStatus.APPROVED, partners.heartbeats.last().authStatus)
    }

    @Test fun aWrongNoAtTheStartThatClearsIsNoSwitchOff() = protectedApp {
        blocking.unsettledReads += switchedOff
        refresh()
        pass(secondLook)
        assertNull(core.access.state.value.takeover)
        assertEquals(0, brokenStreaks())
        assertTrue(reports.isEmpty())
    }

    @Test fun aSwitchOffShowsT6AtOnceAndTellsThePartnerAfterASecondLook() = protectedApp {
        blocking.setPermissions(switchedOff)
        refresh()
        assertEquals(TakeoverPhase.REVOKED, core.access.state.value.takeover)
        assertEquals(AppRoute.Takeover, core.presenter.state.value.route?.route)
        assertTrue(reports.isEmpty())
        assertEquals(0, brokenStreaks())
        pass(secondLook)
        assertEquals(listOf(TamperEventKind.AUTH_REVOKED), reports)
        assertEquals(4, brokenStreaks())
        refresh()
        pass(secondLook)
        assertEquals(1, reports.size)
    }

    @Test fun switchedBackOnBeforeTheSecondLookNobodyHears() = protectedApp {
        blocking.setPermissions(switchedOff)
        refresh()
        pass(Duration.ofSeconds(20))
        blocking.setPermissions(allowed)
        pass(secondLook)
        assertTrue(reports.isEmpty())
        assertEquals(0, brokenStreaks())
        assertEquals(TakeoverPhase.RESTORED, core.access.state.value.takeover)
    }

    @Test fun theSecondLookSurvivesTheEndOfTheProcess() = protectedApp {
        blocking.setPermissions(switchedOff)
        refresh()
        app.restart()
        clock.advance(Duration.ofMinutes(5))
        refresh()
        assertEquals(listOf(TamperEventKind.AUTH_REVOKED), reports)
    }

    @Test fun withoutAPartnerNothingIsSent() = protectedApp(paired = false) {
        blocking.setPermissions(switchedOff)
        refresh()
        pass(secondLook)
        assertNotNull(core.access.state.value.takeover)
        assertTrue(reports.isEmpty())
        assertTrue(partners.heartbeats.isEmpty())
        assertTrue(snapshot.tamperQueue.toString(), snapshot.tamperQueue.isEmpty())
    }

    @Test fun turnBackOnBringsTheBlocksBack() = protectedApp {
        blocking.setPermissions(switchedOff)
        refresh()
        assertFalse(core.access.confirmPermissions())
        assertEquals(TakeoverPhase.REVOKED, core.access.state.value.takeover)
        blocking.setPermissions(allowed)
        assertTrue(core.access.confirmPermissions())
        assertEquals(TakeoverPhase.RESTORED, core.access.state.value.takeover)
        assertNotNull(blocking.blocking("com.example.blocks"))
        core.access.dismissTakeover()
        assertNull(core.access.state.value.takeover)
    }

    /**
     * e2e b5: access comes back while T6 is in front, without "Turn back on" (the permission was given elsewhere).
     * T6-Restored counts the protected modules: they must be read after the shields are back, not from the check that
     * ran while access was off (iOS: `restoreProtection` applies and self-checks before `.restored`).
     */
    @Test fun accessBackByItselfCountsTheModulesAsProtected() = protectedApp {
        blocking.setPermissions(switchedOff)
        refresh()
        pass(secondLook)
        core.access.selfCheck(reportRepairs = false) // the app was opened while access was off
        blocking.setPermissions(allowed)
        pass(Duration.ofSeconds(5))
        assertEquals(TakeoverPhase.RESTORED, core.access.state.value.takeover)
        val enabled = snapshot.modules.filter { it.isEnabled }
        assertTrue(enabled.isNotEmpty())
        assertEquals(enabled.map { ProtectionStatus.PROTECTED }, enabled.map { core.access.protection(it) })
    }

    @Test fun aSecondSwitchOffIsANewOne() = protectedApp {
        blocking.setPermissions(switchedOff)
        refresh()
        pass(secondLook)
        blocking.setPermissions(allowed)
        refresh()
        core.access.dismissTakeover()
        blocking.setPermissions(switchedOff)
        refresh()
        pass(secondLook)
        assertEquals(2, reports.size)
        assertEquals(TakeoverPhase.REVOKED, core.access.state.value.takeover)
    }

    @Test fun overlappingChecksConcludeOnce() = protectedApp {
        blocking.setPermissions(switchedOff)
        List(3) { time.async { core.lifecycle.refresh() } }.awaitAll()
        pass(secondLook)
        assertEquals(1, reports.size)
    }

    @Test fun aPhoneThatNeverHadAccessRaisesNothing() = freshApp(permissions = switchedOff) {
        app.seed { it.copy(onboardingComplete = true) }
        refresh()
        pass(secondLook)
        assertNull(core.access.state.value.takeover)
        assertFalse(snapshot.everApproved)
    }

    @Test fun aKnownSwitchOffIsNotReportedAgainAfterARestart() = protectedApp {
        blocking.setPermissions(switchedOff)
        refresh()
        pass(secondLook)
        core.access.dismissTakeover()
        app.restart()
        refresh()
        pass(secondLook)
        assertEquals(1, reports.size)
        assertNull(core.access.state.value.takeover)
        assertEquals(BlockingAuthorization.DENIED, core.access.state.value.authorization)
    }

    @Test fun theJobInTheBackgroundConcludesNothing() = protectedApp {
        blocking.unsettledReads += unsettled
        pass(Duration.ofHours(9))
        val before = partners.heartbeats.size
        core.lifecycle.checkInFromBackground()
        assertEquals(before + 1, partners.heartbeats.size)
        assertEquals(WireAuthStatus.APPROVED, partners.heartbeats.last().authStatus)
        assertNull(core.access.state.value.takeover)
    }

    @Test fun duringTheFirstRunASwitchOffOpensNoTakeover() = freshApp(phone = FakePhone()) {
        app.seed { it.copy(everApproved = true) }
        blocking.setPermissions(switchedOff)
        refresh()
        assertNull(core.presenter.state.value.route)
    }

    @Test fun theServiceNoticesASwitchOffWhileTheAppIsClosed() = protectedApp {
        blocking.setPermissions(switchedOff)
        pass(secondLook)
        assertEquals(listOf(TamperEventKind.AUTH_REVOKED), reports)
        assertTrue(today(ModuleSlot.PORN).authorizationRevoked)
    }

    // Found while nobody opens the app: otherwise a restart of the phone would be a way out that nobody hears of.

    @Test fun aSwitchOffInAProcessWithoutTheAppReachesThePartner() = protectedApp {
        app.restart()
        core.lifecycle.prepare()
        blocking.setPermissions(switchedOff)
        assertTrue(reports.isEmpty())
        pass(secondLook)
        assertEquals(listOf(TamperEventKind.AUTH_REVOKED), reports)
        assertEquals(WireAuthStatus.DENIED, partners.heartbeats.last().authStatus)
        assertEquals(4, brokenStreaks())
    }

    @Test fun jobsInDifferentProcessesFindASwitchOffTogether() = protectedApp {
        app.restart()
        blocking.setPermissions(switchedOff)
        pass(Duration.ofHours(9))
        core.lifecycle.checkInFromBackground()
        assertTrue(reports.isEmpty())
        assertEquals(WireAuthStatus.APPROVED, partners.heartbeats.last().authStatus)
        // Android runs the job again soon, whether this process lives or not.
        assertEquals(Duration.ofSeconds(60), app.phone.secondLook)
        app.restart()
        pass(Duration.ofMinutes(2))
        core.lifecycle.checkInFromBackground()
        assertEquals(listOf(TamperEventKind.AUTH_REVOKED), reports)
        assertEquals(WireAuthStatus.DENIED, partners.heartbeats.last().authStatus)
        assertEquals(4, brokenStreaks())
    }

    @Test fun aSwitchOffSeenJustBeforeTheProcessEndedIsFinishedByTheJob() = protectedApp {
        blocking.setPermissions(switchedOff)
        refresh()
        app.restart()
        pass(Duration.ofMinutes(5))
        core.lifecycle.checkInFromBackground()
        assertEquals(listOf(TamperEventKind.AUTH_REVOKED), reports)
        assertEquals(WireAuthStatus.DENIED, partners.heartbeats.last().authStatus)
    }

    @Test fun t6WaitsForThePersonOverTheEndOfTheProcess() = protectedApp {
        blocking.setPermissions(switchedOff)
        pass(Duration.ofSeconds(70))
        app.restart()
        refresh()
        assertEquals(TakeoverPhase.REVOKED, core.access.state.value.takeover)
        assertEquals(AppRoute.Takeover, core.presenter.state.value.route?.route)
        core.access.dismissTakeover()
        app.restart()
        refresh()
        assertNull(core.access.state.value.takeover)
        assertNull(core.presenter.state.value.route)
    }

    @Test fun accessThatIsBackIsToldAtOnce() = protectedApp {
        blocking.setPermissions(switchedOff)
        refresh()
        pass(secondLook)
        refresh()
        assertEquals(WireAuthStatus.DENIED, partners.heartbeats.last().authStatus)
        pass(Duration.ofMinutes(1))
        blocking.setPermissions(allowed)
        refresh()
        assertEquals(WireAuthStatus.APPROVED, partners.heartbeats.last().authStatus)
    }

    @Test fun nothingIsCalledProtectedWhileBlockingIsPausedOrBlind() = protectedApp {
        fun dots() = snapshot.modules.map { core.access.protection(it) }.toSet()
        assertEquals(setOf(ProtectionStatus.PROTECTED), dots())
        blocking.setNotCovered(setOf(NotCoveredReason.entries.first()))
        assertEquals(setOf(ProtectionStatus.NOT_PROTECTED), dots())
        blocking.setNotCovered(emptySet())
        assertEquals(setOf(ProtectionStatus.PROTECTED), dots())
        blocking.stopService()
        assertEquals(setOf(ProtectionStatus.NOT_PROTECTED), dots())
    }

    @Test fun withNothingToBlockNothingIsPaused() = freshApp {
        app.seed { it.copy(onboardingComplete = true) }
        refresh()
        assertEquals(BlockingNotice.NONE, core.access.state.value.notice)
    }

    @Test fun theNoticeOnHomeLeadsThroughT6ToRestored() = protectedApp {
        blocking.setPermissions(switchedOff)
        refresh()
        core.access.dismissTakeover()
        app.restart()
        refresh()
        core.access.openTakeover()
        assertEquals(TakeoverPhase.REVOKED, core.access.state.value.takeover)
        assertEquals(AppRoute.Takeover, core.presenter.state.value.route?.route)
        blocking.setPermissions(allowed)
        assertTrue(core.access.confirmPermissions())
        assertEquals(TakeoverPhase.RESTORED, core.access.state.value.takeover)
    }
}
