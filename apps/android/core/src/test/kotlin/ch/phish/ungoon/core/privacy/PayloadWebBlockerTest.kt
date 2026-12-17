package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertUnreadable
import ch.phish.ungoon.core.value
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The state of the iPhone's Safari list is one word in the heartbeat and the kind of a tamper report. Android v1 sends
 * neither; the format is kept so that both apps read the same contract. Twin of Swift `PayloadWebBlockerTests`.
 */
class PayloadWebBlockerTest {
    private val atNine = TS.date(2026, 12, 3, 9, tz = "UTC")

    private fun heartbeat(state: WireWebBlockerState?) = PayloadSamples.heartbeat(
        "heartbeat",
        PayloadSamples.heartbeat(LevelCounts(nudge = 1), "1.0.5 (5)", state = state).value,
    )

    @Test
    fun exactShapes() {
        val payload = HeartbeatPayload.make(
            PayloadSamples.device, atNine, WireAuthStatus.APPROVED, 3, 3, LevelCounts(1, 2, 1), "1.0",
            WireWebBlockerState.OFF,
        ).value
        assertEquals(
            """{"app_version":"1.0","auth_status":"approved",""" +
                """"device_id":"0b7c1e1a-3f7d-4c2e-9a51-6f2d8e4b1c90","enabled_commit_count":2,""" +
                """"enabled_lockdown_count":1,"enabled_nudge_count":1,"platform":"android",""" +
                """"sent_at":"2026-12-03T09:00:00Z",""" +
                """"shields_applied_count":3,"shields_expected_count":3,"web_blocker_state":"off"}""",
            PayloadSamples.heartbeat("", payload).json,
        )
        assertEquals(
            """{"detected_at":"2026-12-03T09:00:00Z","kind":"web_blocker_off"}""",
            PayloadSamples.tamper("", TamperEventPayload.webBlockerOff(atNine)).json,
        )
    }

    @Test
    fun webBlockerStateIsOneOfFourWordsAndNothingElse() {
        assertEquals(listOf("not_set_up", "on", "off", "fault"), WireWebBlockerState.entries.map { it.code })
        val without = heartbeat(null)
        assertNull(without.fields["web_blocker_state"])
        for (state in WireWebBlockerState.entries) {
            val sample = heartbeat(state)
            // The state is the only difference to a heartbeat without it.
            assertEquals(without.fields + ("web_blocker_state" to JsonPrimitive(state.code)), sample.fields)
            assertEquals(sample.payload, WireJson.decode(HeartbeatPayload.serializer(), sample.json))
        }
        // Anything else cannot be read: the field can carry no text.
        for (bad in listOf("\"paused\"", "\"On\"", "\"\"", "\"off: a list\"", "true", "1", "[\"off\"]")) {
            assertUnreadable(without.json.dropLast(1) + ",\"web_blocker_state\":$bad}") {
                WireJson.decode(HeartbeatPayload.serializer(), it)
            }
        }
        val report = PayloadSamples.tamper("", TamperEventPayload.webBlockerOff(TS.now))
        assertEquals(setOf("kind", "detected_at"), report.fields.keys)
        assertFalse(TamperEventKind.WEB_BLOCKER_OFF.isWeakening)
    }
}
