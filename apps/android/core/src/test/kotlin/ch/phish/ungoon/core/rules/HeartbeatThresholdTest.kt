package ch.phish.ungoon.core.rules

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** TA-3: the check-in threshold is fixed at 36 h. Twin of Swift `HeartbeatThresholdTests`. */
class HeartbeatThresholdTest {
    @Test
    fun thresholdIsFixedAt36Hours() {
        assertEquals(36, RuleConstants.HEARTBEAT_THRESHOLD_HOURS)
    }

    @Test
    fun reminderFiresSixHoursBeforeTheAlert() {
        assertEquals(30, RuleConstants.CHECK_IN_REMINDER_OFFSET_HOURS)
        assertEquals(
            6,
            RuleConstants.HEARTBEAT_THRESHOLD_HOURS - RuleConstants.CHECK_IN_REMINDER_OFFSET_HOURS,
        )
    }

    @Test
    fun backgroundCheckInIsRequestedWellBeforeTheReminder() {
        assertEquals(8, RuleConstants.BACKGROUND_HEARTBEAT_EARLIEST_HOURS)
        assertTrue(
            RuleConstants.BACKGROUND_HEARTBEAT_EARLIEST_HOURS < RuleConstants.CHECK_IN_REMINDER_OFFSET_HOURS,
        )
    }

    /** The retired choice of 24, 36, 48 or 72 h must not come back: the server only accepts 36. */
    @Test
    fun noThresholdOptionsAPIExists() {
        val names = RuleConstants::class.java.declaredFields.map { it.name.uppercase() }
        assertEquals(listOf("HEARTBEAT_THRESHOLD_HOURS"), names.filter { "THRESHOLD" in it })
    }
}
