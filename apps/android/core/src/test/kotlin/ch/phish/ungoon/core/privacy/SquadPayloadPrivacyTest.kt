package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.assertUnreadable
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.squads.SQ
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadRefusal
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.core.value
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

/** D7, PR-1: enum words, bounded counts, Mondays and account ids only. Twin of Swift `SquadPayloadPrivacyTests`. */
class SquadPayloadPrivacyTest {
    private val me = SQ.id(1)
    private val friend = SQ.id(2)
    private val sunday = day(2026, 12, 13)
    private val summaries = listOf(StreakSummary(3, 40), StreakSummary(12, 12))

    private fun checkIn(
        answer: SquadCheckInAnswer,
        shares: Boolean,
        now: Instant = TS.now,
        zone: ZoneId = SQ.zurich,
    ) = Sample(
        "checkin-$answer-$shares", SquadCheckInPayload.serializer(),
        SquadCheckInPayload.make(answer, shares, now, zone).value,
    )

    private fun stats(summaries: List<StreakSummary>) = Sample(
        "stats-${summaries.size}", SquadStatsPayload.serializer(),
        SquadStatsPayload.make(summaries, sunday).value,
    )

    private val cheer = Sample("cheer", SquadCheerPayload.serializer(), SquadCheerPayload.make(friend, me).value)
    private val samples: List<Sample<*>> =
        SquadCheckInAnswer.entries.flatMap { answer -> listOf(false, true).map { checkIn(answer, it) } } +
            cheer + stats(summaries) + stats(emptyList())

    @Test
    fun noKeyCouldCarryIdentityAndEveryKeyIsAllowlisted() {
        for (sample in samples) {
            assertTrue("${sample.name} is flat", sample.fields.values.all { it is JsonPrimitive })
            for (key in sample.fields.keys()) {
                assertTrue("${sample.name}: $key", words(key).none { it in forbiddenKeyWords })
                assertTrue("${sample.name}: $key is not on the list", key in SquadPayloadKeys.allowlist)
            }
        }
    }

    @Test
    fun allowlistHasNoForbiddenWordAndNoKindOrSlot() {
        val more = setOf("kind", "slot", "module", "level", "reason", "time", "at")
        for (key in SquadPayloadKeys.allowlist) {
            assertTrue(key, words(key).none { it in forbiddenKeyWords || it in more })
        }
    }

    @Test
    fun noModuleKindOrFreeTextInAnyValue() {
        val known = SquadAction.entries.map { it.code } + SquadWeekMood.entries.map { it.code }
        for (sample in samples) {
            for (kind in ModuleKind.entries) {
                assertFalse("${sample.name} carries $kind", "\"${kind.code}\"" in sample.json)
            }
            for (text in sample.fields.texts()) {
                val isUuid = text == text.lowercase() && runCatching { UUID.fromString(text) }.isSuccess
                val isKnown = LocalDay.fromWire(text) != null || isUuid || text in known
                assertTrue("${sample.name}: free text $text", isKnown)
                // No time of day anywhere: weeks and days only.
                assertFalse("${sample.name}: $text", ":" in text)
            }
        }
    }

    @Test
    fun payloadTypesHaveNoModuleField() {
        val allowed = setOf<Class<*>?>(
            SquadAction::class.java, SquadWeekMood::class.java, LocalDay::class.java, UUID::class.java,
            Int::class.javaPrimitiveType,
        )
        for (sample in samples) {
            for ((name, type) in fieldTypes(sample.payload)) {
                assertTrue("${sample.name}.$name is $type", type in allowed)
            }
        }
    }

    @Test
    fun exactWireShapes() {
        assertEquals(
            """{"action":"checkin","mood":"rough","week_start":"2026-11-30"}""",
            checkIn(SquadCheckInAnswer.ROUGH, shares = true).json,
        )
        val withoutMood = """{"action":"checkin","week_start":"2026-11-30"}"""
        assertEquals(withoutMood, checkIn(SquadCheckInAnswer.ROUGH, shares = false).json)
        assertEquals(withoutMood, checkIn(SquadCheckInAnswer.JUST_CHECKING_IN, shares = true).json)
        assertEquals("""{"action":"cheer","user_id":"$friend"}""", cheer.json)
        assertEquals("""{"p_as_of":"2026-12-13","p_best":40,"p_current":12}""", stats(summaries).json)
    }

    @Test
    fun D5_moodNeverSentWithoutConsent() {
        for (answer in SquadCheckInAnswer.entries) {
            val sample = checkIn(answer, shares = false)
            assertNull(sample.payload.mood)
            assertFalse("mood" in sample.json)
        }
    }

    @Test
    fun checkInUsesTheLocalWeekAcrossSundayToMonday() {
        fun week(now: Instant, zone: ZoneId = SQ.zurich) =
            checkIn(SquadCheckInAnswer.GOOD, shares = true, now, zone).payload.weekStart
        assertEquals(day(2026, 12, 7), week(TS.date(2026, 12, 13, 23, 30)))
        assertEquals(day(2026, 12, 14), week(TS.date(2026, 12, 14, 0, 30)))
        // Monday 00:30 in Kiritimati is Sunday 10:30 UTC: still a week the server takes.
        val kiritimati = "Pacific/Kiritimati"
        val early = TS.date(2026, 12, 14, 0, 30, tz = kiritimati)
        assertEquals(day(2026, 12, 14), week(early, ZoneId.of(kiritimati)))
    }

    @Test
    fun checkInRefusesWeeksOutsideTheWindow() {
        // Last week, a Wednesday, and next week too early.
        for (week in listOf(SQ.lastWeek, day(2026, 12, 2), day(2026, 12, 7))) {
            assertRefused(SquadRefusal.WEEK_NOT_ACCEPTED, SquadCheckInPayload.make(week, mood = null, TS.now))
        }
    }

    @Test
    fun cheerToSelfIsRefused() {
        assertRefused(SquadRefusal.CANNOT_CHEER_SELF, SquadCheerPayload.make(me, me))
    }

    @Test
    fun statsBoundsAndOverall() {
        SquadStatsPayload.make(StreakSummary(36_600, 36_600), sunday).value
        for (bad in listOf(StreakSummary(36_601, 36_601), StreakSummary(-1, 0), StreakSummary(5, 4))) {
            assertRefused(RuleError.InvalidStreakCount, SquadStatsPayload.make(bad, sunday))
        }
        val noSuchDay = day(2026, 2, 30)
        assertRefused(RuleError.InvalidStreakCount, SquadStatsPayload.make(StreakSummary(1, 1), noSuchDay))
    }

    @Test
    fun roundTripAndStrictDecoding() {
        for (sample in samples) assertEquals(sample.name, sample.json, sample.again())
        val bad = listOf(
            """{"action":"checkin","week_start":"2026-12-08"}""", // a Tuesday
            """{"action":"checkin","week_start":"2026-12-7"}""",
            """{"action":"cheer","week_start":"2026-12-07"}""",
            """{"action":"checkin","week_start":"2026-12-07","mood":"awful"}""",
            """{"action":"checkin","week_start":"2026-12-07T00:00:00Z"}""",
        )
        for (text in bad) {
            assertUnreadable(text) { WireJson.decode(SquadCheckInPayload.serializer(), it) }
        }
        for (text in listOf("""{"action":"block","user_id":"x"}""", """{"action":"block","user_id":"$me"}""")) {
            assertUnreadable(text) { WireJson.decode(SquadCheerPayload.serializer(), it) }
        }
        assertUnreadable("""{"p_as_of":"2026-12-13","p_best":1,"p_current":2}""") {
            WireJson.decode(SquadStatsPayload.serializer(), it)
        }
    }

    @Test
    fun squadActionsAreTheFrozenTen() {
        val expected = listOf(
            "create", "invite", "join", "leave", "remove", "checkin", "set_sharing", "cheer", "block", "unblock",
        )
        assertEquals(expected, SquadAction.entries.map { it.code })
    }

    @Test
    fun squadDataKeysAreInTheMainAllowlist() {
        val data = SquadPayloadKeys.allowlist - "action"
        assertEquals(setOf("week_start", "mood", "user_id", "p_current", "p_best", "p_as_of"), data)
        assertTrue(OutboundPayloadKeys.allowlist.containsAll(data))
        assertFalse("action" in OutboundPayloadKeys.allowlist)
    }
}
