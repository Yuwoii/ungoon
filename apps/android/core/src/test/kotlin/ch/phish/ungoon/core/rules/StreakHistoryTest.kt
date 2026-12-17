package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.hours
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** ST-6, UR-6, screen M10: the 90-day history, on the phone only. Twin of Swift `StreakHistoryTests`. */
class StreakHistoryTest {
    private val dec1 = day(2026, 12, 1)
    private val dec2 = day(2026, 12, 2)
    private val dec3 = day(2026, 12, 3)
    private val monday = TS.cal.copy(firstWeekday = Weekday.MONDAY)

    private fun run(count: Int, outcome: DayOutcome = DayOutcome.CLEAN) =
        StreakHistoryBuilder.window(dec3, length = count).map { StreakDay(it, outcome) }

    private fun build(records: List<StreakDay>, openDay: LocalDay = dec3, calendar: LocalCalendar = TS.cal) =
        StreakHistoryBuilder.build(records, openDay, calendar)

    private fun StreakHistory.on(day: LocalDay) = days.single { it.day == day }

    private fun assertNinetyDaysBefore(openDay: LocalDay) {
        val window = StreakHistoryBuilder.window(openDay)
        assertEquals(90, window.size)
        assertTrue((window + openDay).zipWithNext().all { (day, next) -> day.next() == next })
    }

    // Window and day boundaries

    @Test
    fun windowIsTheNinetyDaysBeforeTheOpenDay() {
        val window = StreakHistoryBuilder.window(dec3)
        assertEquals(day(2026, 9, 4), window.first())
        assertEquals(dec2, window.last())
        assertNinetyDaysBefore(dec3)
    }

    @Test
    fun openDayFollowsLocalMidnight() {
        val late = TS.cal.day(TS.date(2026, 12, 2, 23, 59))
        val midnight = TS.cal.day(TS.date(2026, 12, 3))
        assertEquals(dec2, late)
        assertEquals(dec3, midnight)
        assertEquals(dec1, StreakHistoryBuilder.window(late).last())
        assertEquals(late, StreakHistoryBuilder.window(midnight).last())
    }

    /** Clock-change days are one day each, never skipped or doubled. */
    @Test
    fun windowAcrossDST() {
        for (openDay in listOf(day(2026, 3, 30), day(2026, 10, 26), day(2026, 4, 15), day(2026, 11, 20))) {
            assertNinetyDaysBefore(openDay)
        }
    }

    @Test
    fun dstDaysKeepTheirRecords() {
        val spring = day(2026, 3, 29)
        val records = listOf(StreakDay(spring, DayOutcome.BROKEN), StreakDay(day(2026, 3, 28), DayOutcome.CLEAN))
        val history = build(records, openDay = day(2026, 3, 30))
        assertEquals(spring, history.days.last().day)
        assertEquals(
            listOf(HistoryDayState.CLEAN, HistoryDayState.BROKEN),
            history.days.takeLast(2).map { it.state },
        )
        assertEquals(0, TS.cal.column(spring)) // a Sunday, in a week that starts on Sunday
    }

    @Test
    fun addingDaysIsCalendarArithmetic() {
        assertEquals(day(2026, 3, 30), day(2026, 3, 28).adding(days = 2))
        assertEquals(day(2026, 10, 24), day(2026, 10, 26).adding(days = -2))
        assertEquals(day(2026, 12, 31), day(2027, 1, 1).adding(days = -1))
    }

    // States

    @Test
    fun statesFromOutcomesAndNoRecord() {
        val nov30 = day(2026, 11, 30)
        val history = build(
            listOf(
                StreakDay(dec2, DayOutcome.CLEAN),
                StreakDay(dec1, DayOutcome.ASSISTED, DayDetail(approvedUnlocks = 1)),
                StreakDay(nov30, DayOutcome.BROKEN, DayDetail(protectionOff = true)),
                StreakDay(day(2026, 11, 29), DayOutcome.FROZEN),
            ),
        )
        assertEquals(HistoryDay(dec2, HistoryDayState.CLEAN), history.on(dec2))
        assertEquals(HistoryDay(dec1, HistoryDayState.ASSISTED, approvedUnlocks = 1), history.on(dec1))
        assertEquals(HistoryDayState.BROKEN, history.on(nov30).state)
        assertTrue(history.on(nov30).protectionWasOff)
        assertEquals(HistoryDayState.OFF, history.on(day(2026, 11, 29)).state)
        assertEquals(HistoryDayState.NO_RECORD, history.on(day(2026, 11, 28)).state)
        assertFalse(history.isEmpty)
        assertEquals(HistoryTally(1, 1, 1, 1, noRecord = 86), HistoryTally.of(history.days))
    }

    @Test
    fun protectionOffIsOnlyShownOnBrokenDays() {
        assertFalse(HistoryDay(dec3, HistoryDayState.CLEAN, protectionOff = true).protectionWasOff)
    }

    @Test
    fun closingADayKeepsItsDetail() {
        val commit = DayUsage(dec2, Level.COMMIT, true, commitExtensions = 2, authorizationRevoked = true)
        val detail = DayDetail(extensions = 2, approvedUnlocks = 0, protectionOff = true)
        assertEquals(StreakDay(dec2, DayOutcome.BROKEN, detail), StreakDay(closing = commit))
        val lockdown = DayUsage(dec2, Level.LOCKDOWN, true, approvedUnlocks = 1)
        assertEquals(DayOutcome.ASSISTED, StreakDay(closing = lockdown).outcome)
    }

    // Empty state and migration

    @Test
    fun noRecordsIsEmpty() {
        val history = build(emptyList())
        assertTrue(history.isEmpty)
        assertEquals(90, history.days.size)
        assertEquals(StreakSummary(), history.summary)
    }

    @Test
    fun onlyOffDaysIsNotEmpty() {
        assertFalse(build(run(3, DayOutcome.FROZEN)).isEmpty)
    }

    /** Stored before `detail` existed. */
    @Test
    fun snapshotsFromBeforeR25DecodeWithoutDetail() {
        val old = """{"day":{"year":2026,"month":12,"day":2},"outcome":"assisted"}"""
        val serializer = StreakDay.serializer()
        val decoded = SnapshotJson.decodeFromString(serializer, old)
        assertEquals(StreakDay(dec2, DayOutcome.ASSISTED), decoded)
        assertNull(decoded.detail)
        assertEquals(HistoryDay(dec2, HistoryDayState.ASSISTED), build(listOf(decoded)).days.last())
        val new = StreakDay(dec3, DayOutcome.BROKEN, DayDetail(extensions = 1))
        val text = SnapshotJson.encodeToString(serializer, new)
        assertEquals(new, SnapshotJson.decodeFromString(serializer, text))
    }

    /** SC-4: a flight west recorded 1 December twice; one east skipped 28 November. */
    @Test
    fun timeZoneChangeMergesDuplicatesAndShowsSkippedDays() {
        val records = listOf(
            StreakDay(day(2026, 11, 27), DayOutcome.CLEAN),
            StreakDay(day(2026, 11, 29), DayOutcome.CLEAN),
            StreakDay(day(2026, 11, 30), DayOutcome.CLEAN),
            StreakDay(dec1, DayOutcome.CLEAN, DayDetail(extensions = 0)),
            StreakDay(dec1, DayOutcome.BROKEN, DayDetail(extensions = 1)),
            StreakDay(dec2, DayOutcome.CLEAN),
        )
        val history = build(records, calendar = TS.calendar("Asia/Tokyo"))
        assertEquals(90, history.days.size)
        assertEquals(HistoryDay(dec1, HistoryDayState.BROKEN, extensions = 1), history.on(dec1))
        assertEquals(HistoryDayState.NO_RECORD, history.on(day(2026, 11, 28)).state)
        // Same as on Home: the skipped day neither counts nor breaks; the merged day breaks once.
        assertEquals(StreakCalculator.summary(records), history.summary)
        assertEquals(StreakSummary(current = 1, best = 3), history.summary)
    }

    // Weeks

    /** 3 December 2026 is a Thursday, 4 September a Friday. */
    @Test
    fun weeksStartOnTheFirstWeekdayAndHoldSevenCells() {
        val history = build(run(10), calendar = monday)
        assertTrue(history.weeks.all { it.cells.size == 7 })
        assertEquals(history.days, history.weeks.flatMap { it.days })
        val last = history.weeks.last()
        assertEquals(day(2026, 11, 30), last.start)
        assertEquals(listOf(day(2026, 11, 30), dec1, dec2), last.days.map { it.day })
        assertTrue(last.cells.takeLast(4).all { it == null })
        assertEquals(HistoryTally(clean = 3), last.tally)
        val first = history.weeks.first()
        assertEquals(day(2026, 8, 31), first.start)
        assertTrue(first.cells.take(4).all { it == null })
        assertEquals(14, history.weeks.size)
    }

    @Test
    fun shownWeeksStartAtTheFirstWeekWithARecord() {
        // 23 November (a Monday) … 2 December. The 12 earlier rows hold only "no record".
        val young = build(run(10), calendar = monday)
        assertEquals(listOf(day(2026, 11, 23), day(2026, 11, 30)), young.shownWeeks.map { it.start })
        assertEquals(10, young.shownDays.size)
        assertTrue(young.shownDays.all { it.state == HistoryDayState.CLEAN })
        // A record mid-week: the earlier days of that week stay as "no record"; a later gap stays too.
        val gappy = build(
            listOf(StreakDay(day(2026, 11, 19), DayOutcome.CLEAN), StreakDay(dec2, DayOutcome.BROKEN)),
            calendar = monday,
        )
        assertEquals(day(2026, 11, 16), gappy.shownWeeks.first().start)
        assertEquals(3, gappy.shownWeeks.size)
        assertEquals(HistoryTally(clean = 1, broken = 1, noRecord = 15), HistoryTally.of(gappy.shownDays))
        // A full window shows every row; no record at all shows none.
        val full = build(run(90), calendar = monday)
        assertEquals(full.weeks, full.shownWeeks)
        assertTrue(build(emptyList(), calendar = monday).shownWeeks.isEmpty())
    }

    @Test
    fun sundayFirstCalendar() {
        val weeks = build(emptyList()).weeks
        assertEquals(day(2026, 11, 29), weeks.last().start)
        assertTrue(weeks.all { TS.cal.column(it.start) == 0 })
    }

    // Counts (UR-6 and extensions)

    @Test
    fun countsOverSevenAndThirtyDays() {
        fun extensions(day: LocalDay, count: Int) =
            StreakDay(day, DayOutcome.BROKEN, DayDetail(extensions = count))
        val records = listOf(
            extensions(dec2, 1),
            extensions(day(2026, 11, 27), 2), // 6 days before the open day: still in "last 7 days"
            extensions(day(2026, 11, 26), 4), // 7 days before: only in the 30-day count
            extensions(day(2026, 11, 1), 8),
        )
        val approved = UnlockRequestStatus.APPROVED
        val requests = listOf(
            UnlockRequestRecord(ModuleSlot.GAMING, 15, TS.now - 2.hours, approved),
            UnlockRequestRecord(ModuleSlot.GAMING, 15, TS.now - 30.hours, UnlockRequestStatus.DENIED),
            UnlockRequestRecord(ModuleSlot.GAMING, 15, TS.now - 240.hours, approved),
            UnlockRequestRecord(ModuleSlot.SOCIAL, 15, TS.now - 1.hours),
            UnlockRequestRecord(ModuleSlot.GAMING, 15, TS.now - 3.hours, approved, PartnerRequestKind.WEAKENING),
        )
        fun counts(days: Int) =
            StreakHistoryBuilder.counts(days, ModuleSlot.GAMING, records, 1, requests, dec3, TS.now)
        assertEquals(HistoryCounts(requests = 2, approvals = 1, denials = 1, extensions = 4), counts(7))
        assertEquals(HistoryCounts(requests = 3, approvals = 2, denials = 1, extensions = 8), counts(30))
        assertTrue(HistoryCounts().isZero)
    }

    @Test
    fun windowStartIsMidnightOfTheFirstDay() {
        assertEquals(TS.date(2026, 9, 4), StreakHistoryBuilder.windowStart(dec3, TS.cal))
    }

    // 90-day trim

    /** 120 clean days: the store keeps 90, the streak stays 120. */
    @Test
    fun trimDropsOldDaysButKeepsTheStreak() {
        val trimmed = StreakHistoryBuilder.trim(run(120), StreakSummary(), dec3)
        assertEquals(90, trimmed.kept.size)
        assertEquals(day(2026, 9, 4), trimmed.kept.first().day)
        assertEquals(StreakSummary(30, 30), trimmed.baseline)
        assertEquals(StreakSummary(120, 120), StreakCalculator.summary(trimmed.kept, trimmed.baseline))
        val history = StreakHistoryBuilder.build(trimmed.kept, dec3, TS.cal, trimmed.baseline)
        assertEquals(StreakSummary(120, 120), history.summary)
        assertTrue(history.days.all { it.state == HistoryDayState.CLEAN })
    }

    /** 40 clean, 1 broken, then clean, trimmed day by day as when a day closes. */
    @Test
    fun trimIsIncrementalAndKeepsBest() {
        fun record(index: Int) = StreakDay(
            day(2026, 6, 1).adding(days = index),
            if (index == 40) DayOutcome.BROKEN else DayOutcome.CLEAN,
        )
        var stored = TrimmedStreak(emptyList(), StreakSummary())
        for (index in 0 until 150) {
            val closed = record(index)
            stored = StreakHistoryBuilder.trim(stored.kept + closed, stored.baseline, closed.day.next())
            assertTrue(stored.kept.size <= 90)
        }
        assertEquals(StreakSummary(109, 109), StreakCalculator.summary(stored.kept, stored.baseline))
        assertEquals(StreakSummary(19, 40), StreakCalculator.summary((0 until 60).map(::record)))
    }

    @Test
    fun trimFoldsDuplicatesOfOneDayTogether() {
        val old = day(2026, 8, 1)
        val recent = StreakDay(dec2, DayOutcome.CLEAN)
        val records = listOf(StreakDay(old, DayOutcome.CLEAN), StreakDay(old, DayOutcome.BROKEN), recent)
        assertEquals(
            TrimmedStreak(listOf(recent), StreakSummary(0, 5)),
            StreakHistoryBuilder.trim(records, StreakSummary(5, 5), dec3),
        )
    }

    @Test
    fun trimWithNothingOldChangesNothing() {
        val baseline = StreakSummary(2, 9)
        assertEquals(TrimmedStreak(run(5), baseline), StreakHistoryBuilder.trim(run(5), baseline, dec3))
    }
}
