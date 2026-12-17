package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.privacy.StreakCountSnapshot.Entry
import ch.phish.ungoon.core.rules.DayOutcome
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.StreakCalculator
import ch.phish.ungoon.core.rules.StreakDay
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** ST-3: what is published after a day closes. Twin of Swift `StreakUploadTests`. */
class StreakUploadTest {
    private val dec2 = day(2026, 12, 2)
    private val dec3 = day(2026, 12, 3)

    private fun payloads(vararg entries: Entry) =
        StreakCountSnapshot.of(entries.toList()).payloads(PayloadSamples.user)

    @Test
    fun previousDayCrossesMonthYearAndDST() {
        val cases = mapOf(
            day(2026, 1, 1) to day(2025, 12, 31),
            day(2026, 3, 1) to day(2026, 2, 28),
            day(2026, 3, 30) to day(2026, 3, 29), // 23 h in Zurich
            day(2026, 10, 26) to day(2026, 10, 25), // 25 h in Zurich
        )
        for ((day, previous) in cases) assertEquals(previous, day.previous())
        assertEquals(dec3, dec3.previous().next())
    }

    @Test
    fun asOfIsTheLastClosedDayOrYesterday() {
        val days = listOf(StreakDay(dec2, DayOutcome.CLEAN), StreakDay(day(2026, 11, 30), DayOutcome.BROKEN))
        assertEquals(dec2, StreakCountSnapshot.asOfDay(days, openDay = dec3))
        // No closed day yet: the day before the open one.
        assertEquals(dec2, StreakCountSnapshot.asOfDay(emptyList(), openDay = dec3))
    }

    @Test
    fun entriesAreOnePerSlotInSlotOrder() {
        val snapshot = StreakCountSnapshot.of(
            listOf(
                Entry(ModuleSlot.CUSTOM_2, StreakSummary(1, 2), dec2),
                Entry(ModuleSlot.GAMBLING, StreakSummary(4, 9), dec2),
                Entry(ModuleSlot.GAMBLING, StreakSummary(0, 0), dec2),
                Entry(ModuleSlot.SOCIAL, StreakSummary(), dec2),
            ),
        )
        assertEquals(
            listOf(ModuleSlot.SOCIAL, ModuleSlot.GAMBLING, ModuleSlot.CUSTOM_2),
            snapshot.entries.map { it.slot },
        )
        assertEquals("the first one wins", StreakSummary(4, 9), snapshot.entries[1].summary)
        // The same state in another order is equal, so an unchanged one is not sent again.
        assertEquals(snapshot, StreakCountSnapshot.of(snapshot.entries.reversed()))
        // A newly closed day is a change even when the counts stay.
        assertNotEquals(snapshot, StreakCountSnapshot.of(snapshot.entries.map { it.copy(day = dec3) }))
    }

    @Test
    fun payloadsCarryOnlyStreakKeys() {
        val samples = payloads(
            Entry(ModuleSlot.PORN, StreakSummary(3, 9), dec2),
            Entry(ModuleSlot.CUSTOM_3, StreakSummary(0, 1), dec2),
        ).value.map { Sample("streak", StreakCountPayload.serializer(), it).json }
        val user = "5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11"
        assertEquals(
            listOf(
                """{"as_of_date":"2026-12-02","best_streak":9,"current_streak":3,"module_kind":"porn",""" +
                    """"module_slot":0,"user_id":"$user"}""",
                """{"as_of_date":"2026-12-02","best_streak":1,"current_streak":0,"module_kind":"custom",""" +
                    """"module_slot":3,"user_id":"$user"}""",
            ),
            samples,
        )
    }

    @Test
    fun emptySnapshotSendsAnEmptyList() {
        assertTrue(payloads().value.isEmpty())
    }

    /** Swift: `outOfRangeCountsThrow`. */
    @Test
    fun outOfRangeCountsAreRefused() {
        for (bad in listOf(StreakSummary(5, 2), StreakSummary(0, 36_601))) {
            assertRefused(RuleError.InvalidStreakCount, payloads(Entry(ModuleSlot.PORN, bad, dec2)))
        }
    }

    /** What is published is exactly what the phone shows (ST-1). */
    @Test
    fun countsComeFromTheCalculator() {
        val days = listOf(
            StreakDay(day(2026, 11, 29), DayOutcome.CLEAN),
            StreakDay(day(2026, 11, 30), DayOutcome.BROKEN),
            StreakDay(day(2026, 12, 1), DayOutcome.CLEAN),
            StreakDay(dec2, DayOutcome.ASSISTED),
        )
        val entry = Entry(
            ModuleSlot.GAMING, StreakCalculator.summary(days), StreakCountSnapshot.asOfDay(days, dec3),
        )
        val payload = payloads(entry).value.single()
        assertEquals(2, payload.currentStreak)
        assertEquals(2, payload.bestStreak)
        assertEquals(dec2, payload.asOfDate)
    }
}
