package ch.phish.ungoon.blocking.service

import android.content.Context
import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class WatchServiceTest {
    /** The lock screen's app sends it, and that is not the system process: "not exported" would never hear it. */
    @Test
    fun `unlocking reaches the service, and only protected broadcasts come from outside`() {
        val service = Robolectric.buildService(WatchService::class.java).create()
        val ours = shadowOf(RuntimeEnvironment.getApplication()).registeredReceivers
            .filter { it.broadcastReceiver.javaClass.name.startsWith(WatchService::class.java.name) }
        val (open, closed) = ours.partition { it.flags and Context.RECEIVER_EXPORTED != 0 }
        assertEquals(
            listOf(Intent.ACTION_USER_PRESENT),
            open.flatMap { r -> r.intentFilter.actionsIterator().asSequence().toList() },
        )
        assertTrue(closed.isNotEmpty())
        assertFalse(closed.any { it.intentFilter.hasAction(Intent.ACTION_USER_PRESENT) })
        service.destroy()
    }
}
