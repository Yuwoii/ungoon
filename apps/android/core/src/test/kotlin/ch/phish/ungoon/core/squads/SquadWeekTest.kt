package ch.phish.ungoon.core.squads

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.minutes
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.seconds
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters
import java.util.Locale

/** ISO weeks in local time, SQ-6 week window. Twin of Swift `SquadWeekTests`. */
class SquadWeekTest {
    private fun week(instant: Instant, zone: String = TS.ZURICH) =
        SquadWeek.start(instant, ZoneId.of(zone))

    @Test
    fun epochIsThursdayAndDayNumbersRoundTrip() {
        assertEquals(0, day(1970, 1, 1).dayNumber)
        assertEquals(4, day(1970, 1, 1).isoWeekday)
        assertEquals(1, day(1969, 12, 29).isoWeekday)
        assertEquals(-3, day(1969, 12, 29).dayNumber)
        for (number in -800_000L..800_000L step 997) {
            val day = LocalDay.ofDayNumber(number)
            assertEquals(number, day.dayNumber)
            assertTrue(day.isValidDate)
        }
    }

    /** Swift compares with Foundation; here `java.time` is the second opinion. */
    @Test
    fun matchesJavaTimeGregorianForEveryDayOfTenYears() {
        val start = day(2024, 1, 1)
        for (offset in 0 until 3_660) {
            val day = start.adding(days = offset)
            val date = LocalDate.of(2024, 1, 1).plusDays(offset.toLong())
            assertEquals(LocalDay.of(date), day)
            assertEquals(date.dayOfWeek.value, day.isoWeekday)
            val monday = date.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
            assertEquals(LocalDay.of(monday), day.isoWeekStart)
        }
    }

    @Test
    fun invalidDatesAreRejected() {
        assertTrue(day(2028, 2, 29).isValidDate)
        for (bad in listOf(day(2026, 2, 29), day(2026, 13, 1), day(2026, 4, 31), day(2026, 1, 0))) {
            assertFalse("$bad", bad.isValidDate)
        }
        assertFalse(SquadWeek.isWeekStart(day(2026, 2, 30)))
    }

    @Test
    fun weekStartOfDay() {
        val cases = mapOf(
            day(2026, 12, 13) to day(2026, 12, 7), // Sunday stays in its week
            day(2026, 12, 14) to day(2026, 12, 14), // Monday starts a new one
            day(2027, 1, 1) to day(2026, 12, 28), // New Year inside a week
            day(2027, 1, 3) to day(2026, 12, 28),
            day(2027, 1, 4) to day(2027, 1, 4),
            day(2021, 1, 1) to day(2020, 12, 28), // ISO week 53
            day(2024, 3, 1) to day(2024, 2, 26), // leap day inside the week
            day(2028, 3, 1) to day(2028, 2, 28),
            day(2026, 3, 29) to day(2026, 3, 23), // clock change in spring (Sunday)
            day(2026, 10, 25) to day(2026, 10, 19), // clock change in autumn (Sunday)
        )
        for ((day, monday) in cases) {
            assertEquals(monday, day.isoWeekStart)
            assertTrue(SquadWeek.isWeekStart(day.isoWeekStart))
        }
    }

    @Test
    fun sundayToMondayBoundaryInZurich() {
        val monday = TS.date(2026, 12, 14)
        assertEquals(day(2026, 12, 7), week(TS.date(2026, 12, 13, 23, 59, 59)))
        assertEquals(day(2026, 12, 14), week(monday))
        assertEquals(day(2026, 12, 7), week(monday - 1.seconds))
    }

    @Test
    fun dstSundaysStayInTheirWeek() {
        assertEquals(day(2026, 3, 23), week(TS.date(2026, 3, 29, 23, 30)))
        assertEquals(day(2026, 3, 30), week(TS.date(2026, 3, 30)))
        assertEquals(day(2026, 10, 19), week(TS.date(2026, 10, 25, 23, 30)))
        assertEquals(day(2026, 10, 26), week(TS.date(2026, 10, 26)))
        // The repeated hour on 25 October: both moments are in the same week.
        val first = TS.date(2026, 10, 25, 2, 30)
        assertEquals(day(2026, 10, 19), week(first))
        assertEquals(day(2026, 10, 19), week(first + 1.hours))
    }

    /** Sunday 18:00 UTC is Monday 08:00 in Kiritimati and Sunday 08:00 in Honolulu. */
    @Test
    fun sameInstantCanBeDifferentWeeksInDifferentZones() {
        val instant = TS.date(2026, 12, 13, 18, tz = "UTC")
        assertEquals(day(2026, 12, 14), week(instant, "Pacific/Kiritimati"))
        assertEquals(day(2026, 12, 7), week(instant, "Pacific/Honolulu"))
    }

    /** The phone's calendar and digits must not leak into a week that goes to the server. */
    @Test
    fun usesGregorianWhateverThePhoneCalendar() {
        val before = Locale.getDefault()
        try {
            for (tag in listOf("ja-JP-u-ca-japanese", "th-TH-u-ca-buddhist-nu-thai", "ar-SA-u-nu-arab")) {
                Locale.setDefault(Locale.forLanguageTag(tag))
                assertEquals("2026-11-30", "${week(TS.now)}")
            }
        } finally {
            Locale.setDefault(before)
        }
    }

    @Test
    fun serverWindowIsTheWeeksOfNowPlusMinusOneDay() {
        fun accepted(month: Int, day: Int, hour: Int, minute: Int = 0) =
            SquadWeek.serverAcceptedWeekStarts(TS.date(2026, month, day, hour, minute, tz = "UTC"))
        val both = setOf(day(2026, 12, 7), day(2026, 12, 14))
        // Thursday: only the current week.
        assertEquals(setOf(day(2026, 11, 30)), SquadWeek.serverAcceptedWeekStarts(TS.now))
        // Sunday: this week and next. Monday: this week and last.
        assertEquals(both, accepted(12, 13, 12))
        assertEquals(both, accepted(12, 14, 12))
        // The window is the Zurich date and one day each way, as on the server:
        // Monday 23:30 UTC is already Tuesday there, so only this week.
        assertEquals(setOf(day(2026, 12, 14)), accepted(12, 14, 23, 30))
        // Saturday 23:30 UTC is already Sunday.
        assertEquals(both, accepted(12, 12, 23, 30))
        // In summer Sunday 22:30 UTC is already Monday.
        assertEquals(setOf(day(2026, 6, 29), day(2026, 7, 6)), accepted(7, 5, 22, 30))
        // An older week, a Tuesday and next week are not accepted on a Thursday.
        for (week in listOf(day(2026, 11, 23), day(2026, 12, 1), day(2026, 12, 7))) {
            assertFalse("$week", SquadWeek.isAcceptedByServer(week, TS.now))
        }
    }

    /** Every 30 min around the clock changes in Europe, America and Australia and around New Year. */
    @Test
    fun everyZonesLocalWeekIsInsideTheServerWindow() {
        val zones = listOf(
            "Pacific/Kiritimati", "Etc/GMT+12", "Pacific/Pago_Pago", "Europe/Zurich", "America/New_York",
            "Asia/Kolkata", "Asia/Kathmandu", "Australia/Lord_Howe", "Pacific/Chatham", "America/St_Johns",
        )
        val windows = mapOf(
            TS.date(2026, 3, 26, tz = "UTC") to 12,
            TS.date(2026, 10, 22, tz = "UTC") to 14,
            TS.date(2026, 12, 26, tz = "UTC") to 10,
            TS.date(2026, 4, 2, tz = "UTC") to 5,
        )
        for (zone in zones) {
            for ((start, days) in windows) {
                for (step in 0 until days * 48) {
                    val now = start + (step * 30).minutes
                    assertTrue("$zone $now", SquadWeek.isAcceptedByServer(week(now, zone), now))
                }
            }
        }
    }

    @Test
    fun addingAndDaysUntil() {
        val day = day(2026, 12, 31)
        assertEquals(day(2027, 1, 1), day.adding(days = 1))
        assertEquals(day(2025, 12, 31), day.adding(days = -365))
        assertEquals(1, day(2026, 3, 29).daysUntil(day(2026, 3, 30)))
        assertEquals(-7, day(2026, 1, 1).daysUntil(day(2025, 12, 25)))
        assertEquals(day(2026, 12, 28), SquadWeek.previous(day(2027, 1, 4)))
    }
}
