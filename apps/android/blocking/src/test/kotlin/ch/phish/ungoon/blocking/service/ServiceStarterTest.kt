package ch.phish.ungoon.blocking.service

import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.os.Looper
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import java.util.concurrent.TimeUnit

@RunWith(RobolectricTestRunner::class)
class ServiceStarterTest {
    private val app: Context = RuntimeEnvironment.getApplication()

    /** Refuses this many starts, like the system does from the background. */
    private var refusals = 0
    private var starts = 0
    private val context = object : ContextWrapper(app) {
        override fun startForegroundService(service: Intent): ComponentName? {
            starts++
            check(starts > refusals) { "not allowed" }
            return service.component
        }
    }
    private var isNeeded = true
    private var isRunning = false
    private var isScreenOn = true
    private var mayUseOverlay = true
    private val watchdog = Watchdog(app)
    private val notice = ServiceNotice(app)
    private val starter =
        ServiceStarter(context, { isNeeded }, { isRunning }, { isScreenOn }, { mayUseOverlay }, notice, watchdog)
    private var done = 0

    private fun ensure() {
        starter.ensure("test") { done++ }
        shadowOf(Looper.getMainLooper()).idleFor(10, TimeUnit.SECONDS)
    }

    private val notifications = app.getSystemService(NotificationManager::class.java)
    private fun asks() = shadowOf(notifications).allNotifications.size

    /** How long until the watchdog comes. */
    private fun nextTry() = shadowOf(app.getSystemService(android.app.AlarmManager::class.java)).scheduledAlarms
        .maxOf { it.triggerAtMs } - android.os.SystemClock.elapsedRealtime()

    @Test
    fun `the direct way is enough when the system allows it`() {
        ensure()
        assertEquals(1, starts)
        assertEquals(1, done)
        assertEquals(0, asks())
    }

    @Test
    fun `refused from the background, it starts behind a visible overlay`() {
        refusals = 3
        ensure()
        assertEquals(4, starts)
        assertEquals(1, done)
        assertEquals(0, asks())
    }

    @Test
    fun `when nothing helps a notification asks, and the alarm tries again`() {
        refusals = Int.MAX_VALUE
        ensure()
        assertEquals(1, done)
        assertEquals(1, asks())
        assertTrue(shadowOf(app.getSystemService(android.app.AlarmManager::class.java)).scheduledAlarms.isNotEmpty())
    }

    /** Swiped away = read. The next one comes with the next outage. */
    @Test
    fun `it rings once per outage, also when the process was restarted in between`() {
        refusals = Int.MAX_VALUE
        mayUseOverlay = false
        ensure()
        assertEquals(1, asks())
        repeat(10) {
            notifications.cancelAll()
            ServiceStarter(context, { true }, { false }, { true }, { false }, ServiceNotice(app), watchdog).ensure("alarm")
            shadowOf(Looper.getMainLooper()).idleFor(1, TimeUnit.MINUTES)
            assertEquals("try $it", 0, asks())
        }
        notice.resumed()
        ensure()
        assertEquals(1, asks())
    }

    @Test
    fun `with the display off nobody is asked, and the alarm tries again`() {
        refusals = Int.MAX_VALUE
        isScreenOn = false
        ensure()
        assertEquals("not behind an overlay that nobody can see", 1, starts)
        assertEquals(0, asks())
        assertEquals(1, done)
        assertTrue(nextTry() <= Watchdog.AFTER_MS)
        isScreenOn = true
        ensure()
        assertEquals(1, asks())
    }

    @Test
    fun `the tries get fewer, but never stop`() {
        refusals = Int.MAX_VALUE
        mayUseOverlay = false
        val pauses = List(8) {
            ensure()
            nextTry() + 10_000
        }
        assertEquals(Watchdog.AFTER_MS, pauses.first())
        assertEquals(pauses.sorted(), pauses)
        assertEquals(5 * 60_000L, pauses.last())
    }

    @Test
    fun `without the overlay permission it asks at once`() {
        refusals = Int.MAX_VALUE
        mayUseOverlay = false
        ensure()
        assertEquals(1, starts)
        assertEquals(1, asks())
    }

    @Test
    fun `two callers at once make one try, and both hear the end`() {
        refusals = 3
        starter.ensure("first") { done++ }
        ensure()
        assertEquals(4, starts)
        assertEquals(2, done)
    }

    @Test
    fun `nothing to block or already running needs no start`() {
        isRunning = true
        ensure()
        isRunning = false
        isNeeded = false
        ensure()
        assertEquals(0, starts)
        assertEquals(2, done)
    }

    @Test
    fun `the notification asks without naming anything`() {
        refusals = Int.MAX_VALUE
        ensure()
        val shown = shadowOf(app.getSystemService(NotificationManager::class.java)).allNotifications.single()
        assertEquals("Blocking is paused", shown.extras.getString("android.title"))
    }
}
