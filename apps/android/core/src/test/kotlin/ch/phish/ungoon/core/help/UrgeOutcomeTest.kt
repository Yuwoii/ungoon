package ch.phish.ungoon.core.help

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.help.UrgeMonthSummary.Entry
import ch.phish.ungoon.core.rules.SnapshotJson
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Twin of Swift's `UrgeOutcomeTests`. */
class UrgeOutcomeTest {
    private fun summary(vararg entries: Entry) = UrgeMonthSummary.of(entries.toList(), TS.now, TS.cal)

    @Test
    fun gotThroughOfAnswered() {
        val summary = summary(
            Entry(TS.date(2026, 12, 1, 9), UrgeOutcome.GOT_THROUGH),
            Entry(TS.date(2026, 12, 2, 22), UrgeOutcome.NOT_THIS_TIME),
            Entry(TS.date(2026, 12, 3, 8), UrgeOutcome.GOT_THROUGH),
        )
        assertEquals(UrgeMonthSummary(3, 3, 2), summary)
        assertTrue(summary.hasAnswers)
    }

    @Test
    fun skippedQuestionsCountAsSessionsOnly() {
        val skipped = Entry(TS.date(2026, 12, 1, 9), null)
        val answered = Entry(TS.date(2026, 12, 2, 10), UrgeOutcome.GOT_THROUGH)
        assertEquals(UrgeMonthSummary(3, 1, 1), summary(skipped, skipped, answered))
        assertFalse(summary(skipped, skipped).hasAnswers)
        assertEquals(UrgeMonthSummary(0, 0, 0), summary())
    }

    @Test
    fun otherMonthsAreIgnored() {
        val summary = summary(
            Entry(TS.date(2026, 11, 30, 23, 59), UrgeOutcome.GOT_THROUGH),
            Entry(TS.date(2026, 12, 1), UrgeOutcome.NOT_THIS_TIME),
            Entry(TS.date(2027, 1, 1), UrgeOutcome.GOT_THROUGH),
            Entry(TS.date(2025, 12, 3), UrgeOutcome.GOT_THROUGH),
        )
        assertEquals(UrgeMonthSummary(1, 1, 0), summary)
    }

    @Test
    fun storedWordsAreStable() {
        assertEquals(
            """["gotThrough","notThisTime"]""",
            SnapshotJson.encodeToString(UrgeOutcome.entries.toList()),
        )
        assertEquals("""["weaker","same","stronger"]""", SnapshotJson.encodeToString(UrgeFeeling.entries.toList()))
    }
}
