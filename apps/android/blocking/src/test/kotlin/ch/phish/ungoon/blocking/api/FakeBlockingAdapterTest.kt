package ch.phish.ungoon.blocking.api

import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.blocking.SessionKind
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

class FakeBlockingAdapterTest {
    private val clock = TestClock()
    private val fake = FakeBlockingAdapter(clock, { calendar }, systemFacts = facts)
    private val social = ModuleSlot.SOCIAL
    private var truth = Truth(listOf(module(social, CHAT, PHOTOS)))
        .let { it.copy(time = it.time.observe(clock.read())) }

    private class ProcessDied : RuntimeException()

    /** [change] as the app does it; [dies] = the process ends right before or right after the snapshot is written. */
    private suspend fun change(next: Truth, dies: Boolean = false, savedFirst: Boolean = true): ChangeResult? = try {
        fake.change(next.plan(clock)) {
            if (savedFirst) truth = next
            if (dies) throw ProcessDied()
            true
        }
    } catch (_: ProcessDied) {
        fake.restart()
        null
    }

    private suspend fun check() = fake.selfCheck(
        truth.plan(clock), truth.modules, truth.runtimes, BlockingAuthorization.APPROVED,
        truth.time.trustedNow(clock.read()), calendar,
    )

    // Write order

    @Test fun `an open is counted, lifts one app, and ends by itself`() = runTest {
        fake.apply(truth.plan(clock))
        assertEquals(ChangeResult.DONE, change(truth.nudgeOpen(social, CHAT, clock)))
        assertNull(fake.blocking(CHAT))
        assertEquals(social, fake.blocking(PHOTOS)?.slot)
        clock.pass(Duration.ofMinutes(10))
        assertNotNull(fake.blocking(CHAT))
    }

    @Test fun `a crash while opening ends blocked, and the next start opens what was counted`() = runTest {
        fake.apply(truth.plan(clock))
        change(truth.nudgeOpen(social, CHAT, clock), dies = true)
        assertNotNull(fake.blocking(CHAT))
        assertEquals(1, truth.runtimes.getValue(social).usage.nudgeOpens)
        check()
        assertNull(fake.blocking(CHAT))
    }

    @Test fun `a crash before the open was counted opens nothing`() = runTest {
        fake.apply(truth.plan(clock))
        change(truth.nudgeOpen(social, CHAT, clock), dies = true, savedFirst = false)
        check()
        assertNotNull(fake.blocking(CHAT))
    }

    @Test fun `a crash while tightening ends blocked`() = runTest {
        truth = truth.nudgeOpen(social, CHAT, clock)
        fake.apply(truth.plan(clock))
        assertNull(fake.blocking(CHAT))
        change(truth.with(module(social, CHAT, BLOCKS, level = Level.LOCKDOWN)), dies = true, savedFirst = false)
        assertNotNull(fake.blocking(CHAT))
        assertNotNull(fake.blocking(BLOCKS))
    }

    @Test fun `a change both ways passes through the stricter plan`() = runTest {
        fake.apply(truth.plan(clock))
        // PHOTOS goes, BLOCKS comes.
        assertEquals(ChangeResult.DONE, change(truth.with(module(social, CHAT, BLOCKS))))
        val packages = fake.appliedPlans.map { it.modules.single().packages }
        assertEquals(listOf(setOf(CHAT, PHOTOS), setOf(CHAT, PHOTOS, BLOCKS), setOf(CHAT, BLOCKS)), packages)
    }

    @Test fun `each failure leaves the app blocked`() = runTest {
        fake.apply(truth.plan(clock))
        val opened = truth.nudgeOpen(social, CHAT, clock).plan(clock)
        assertEquals(ChangeResult.NOT_SAVED, fake.change(opened) { false })
        assertNotNull(fake.blocking(CHAT))
        fake.isDiskFull = true
        assertEquals(ChangeResult.NOT_LIFTED, fake.change(opened) { true })
        assertNotNull(fake.blocking(CHAT))
        var isSaved = false
        val stricter = truth.with(module(social, CHAT, PHOTOS, BLOCKS)).plan(clock)
        assertEquals(ChangeResult.NOT_TIGHTENED, fake.change(stricter) { true.also { isSaved = true } })
        assertFalse(isSaved)
        assertNotNull(fake.blocking(BLOCKS))
    }

    // Sessions

    @Test fun `a partner's approval lifts the module until it is ended`() = runTest {
        truth = truth.with(module(social, CHAT, PHOTOS, level = Level.LOCKDOWN))
        fake.apply(truth.plan(clock))
        val until = start + Duration.ofMinutes(15)
        val time = truth.time.movedUpTo(clock.read())
        assertFalse(fake.startSession(SessionRequest(social, CHAT, until, SessionKind.NUDGE), time))
        assertTrue(fake.startSession(SessionRequest(social, until = until, kind = SessionKind.PARTNER_GRANT), time))
        assertNull(fake.blocking(CHAT))
        assertNull(fake.blocking(PHOTOS))
        assertTrue(fake.endSession(social, null))
        assertNotNull(fake.blocking(CHAT))
        assertTrue(fake.endSession(social, null))
    }

    @Test fun `the stored plan is enough after a reboot`() = runTest {
        truth = truth.nudgeOpen(social, CHAT, clock)
        fake.apply(truth.plan(clock))
        clock.reboot()
        fake.restart()
        assertNull(fake.blocking(CHAT))
        assertNotNull(fake.blocking(PHOTOS))
        clock.pass(Duration.ofMinutes(10))
        assertNotNull(fake.blocking(CHAT))
    }

    // Self-check

    @Test fun `the self-check repairs a stopped service, a lost plan and a leftover open`() = runTest {
        fake.apply(truth.plan(clock))
        assertTrue(check().after.isHealthy)
        assertEquals(1, fake.appliedPlans.size)

        fake.stopService()
        assertNull(fake.blocking(CHAT))
        check().let {
            assertEquals(listOf(1, 0), listOf(it.before.expectedShieldCount, it.before.appliedShieldCount))
            assertEquals(listOf(social), it.repairedSlots)
        }
        fake.losePlan()
        assertEquals(1, check().after.appliedShieldCount)

        fake.startSession(SessionRequest(social, CHAT, start + Duration.ofMinutes(9), SessionKind.NUDGE), truth.time)
        assertNull(fake.blocking(CHAT))
        check()
        assertNotNull(fake.blocking(CHAT))
    }

    @Test fun `without a permission nothing is held, and it comes back with it`() = runTest {
        fake.setPermissions(BlockingPermissions(usageAccess = true, overlay = false))
        fake.apply(truth.plan(clock))
        assertEquals(0, fake.state().held.size)
        assertFalse(fake.health.value.overlay!!)
        fake.setPermissions(BlockingPermissions(usageAccess = true, overlay = true))
        assertEquals(setOf(CHAT, PHOTOS), fake.state().held[social])
    }

    // Permissions, apps, health

    @Test fun `an unclear answer is no refusal`() = runTest {
        val off = BlockingPermissions(usageAccess = false, overlay = null)
        val unclear = BlockingPermissions(usageAccess = null, overlay = true)
        assertNull(unclear.authorization(wasEverApproved = true))
        assertEquals(BlockingAuthorization.DENIED, off.authorization(wasEverApproved = true))
        assertEquals(BlockingAuthorization.NOT_DETERMINED, off.authorization(wasEverApproved = false))
        fake.unsettledReads += listOf(unclear, off)
        assertTrue(fake.settledPermissions().isApproved)
        fake.setPermissions(off)
        assertEquals(off, fake.settledPermissions())
    }

    @Test fun `the picker never sees the home screen`() = runTest {
        val apps = fake.installedApps()
        assertFalse(apps.any { it.pkg == HOME })
        assertEquals(apps.map { it.label }.sorted(), apps.map { it.label })
        assertNull(fake.label("com.example.gone"))
    }

    @Test fun `health follows the phone`() = runTest {
        fake.apply(truth.plan(clock))
        assertTrue(fake.health.value.isServiceRunning)
        fake.setBattery(BatteryStatus(isExempt = false, isBackgroundRestricted = true))
        fake.setNotCovered(setOf(NotCoveredReason.UNKNOWN_APP))
        fake.restart(afterForceStop = true)
        fake.health.value.let { assertTrue(it.isBatteryRestricted && it.cannotSeeApps && it.wasForceStopped) }
        fake.forceStopShown()
        assertFalse(fake.health.value.wasForceStopped)
        fake.apply(BlockingPlan())
        assertFalse(fake.health.value.isServiceRunning)
    }
}
