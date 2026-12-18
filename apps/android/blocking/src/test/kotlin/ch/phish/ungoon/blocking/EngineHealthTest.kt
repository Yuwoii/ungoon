package ch.phish.ungoon.blocking

import ch.phish.ungoon.blocking.api.BatteryStatus
import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
class EngineHealthTest {
    private val phone = FakePhone()
    private val permissions = FakePermissions()
    private val memory = FakeForceStop()

    @Test
    fun `switching off and on again at once is no loss`() = runTest {
        val health = EngineHealth(phone, permissions, memory, backgroundScope)
        permissions.change(usage = false, overlay = true)
        advanceTimeBy(1_000)
        assertTrue(health.permissions.value.isApproved)
        permissions.change(usage = true, overlay = true)
        advanceTimeBy(10_000)
        assertTrue(health.permissions.value.isApproved)
        assertEquals(true, health.facts.value.usageAccess)
    }

    @Test
    fun `a loss that lasts is told, its end at once`() = runTest {
        val health = EngineHealth(phone, permissions, memory, backgroundScope)
        permissions.change(usage = true, overlay = false)
        advanceTimeBy(4_000)
        assertEquals(BlockingPermissions(usageAccess = true, overlay = false), health.permissions.value)
        assertEquals(false, health.facts.value.overlay)
        permissions.change(usage = true, overlay = true)
        assertTrue(health.permissions.value.isApproved)
    }

    @Test
    fun `an unclear answer is passed on as unclear, not as a no`() = runTest {
        permissions.now = BlockingPermissions(null, null)
        val health = EngineHealth(phone, permissions, memory, backgroundScope)
        assertEquals(null, health.facts.value.usageAccess)
    }

    @Test
    fun `reasons disappear with the service, nobody looks any more`() = runTest {
        val health = EngineHealth(phone, permissions, memory, backgroundScope)
        health.serviceRuns(true)
        health.sees(setOf(NotCoveredReason.OTHER_DISPLAY))
        assertTrue(health.facts.value.cannotSeeApps)
        health.serviceRuns(false)
        assertFalse(health.facts.value.cannotSeeApps)
        assertFalse(health.facts.value.isServiceRunning)
    }

    @Test
    fun `battery and notifications are read again`() = runTest {
        val health = EngineHealth(phone, permissions, memory, backgroundScope)
        phone.battery = BatteryStatus(isExempt = false, isBackgroundRestricted = true)
        phone.areNotificationsOn = false
        health.refresh()
        assertTrue(health.facts.value.isBatteryRestricted)
        assertFalse(health.facts.value.areNotificationsOn)
        assertTrue(health.battery.value.isBackgroundRestricted)
    }

    @Test
    fun `a force stop is remembered until it was told`() = runTest {
        EngineHealth(phone, permissions, memory, backgroundScope).forceStopFound()
        val next = EngineHealth(phone, permissions, memory, backgroundScope)
        assertTrue(next.facts.value.wasForceStopped)
        next.forceStopShown()
        assertFalse(EngineHealth(phone, permissions, memory, backgroundScope).facts.value.wasForceStopped)
    }
}
