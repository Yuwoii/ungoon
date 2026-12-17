package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * A calendar day (SC-4). Unlike `java.time.LocalDate` it can hold a date that does not exist (30 February), because
 * a day read from outside has to be checked, not to crash ([isValidDate]).
 *
 * Day steps are plain day numbers (1970-01-01 = 0), so 23 h and 25 h days, New Year and the phone's calendar setting
 * cannot shift them. Swift needs its `Calendar` for that; here only [LocalCalendar] knows the time zone.
 */
@Serializable
data class LocalDay(val year: Int, val month: Int, val day: Int) : Comparable<LocalDay> {
    /** Days since 1970-01-01, negative before. A date that does not exist counts on (30 February = 2 March). */
    val dayNumber: Long
        get() = LocalDate.of(year, 1, 1).plusMonths(month - 1L).plusDays(day - 1L).toEpochDay()

    /** A real calendar date (rejects 2026-02-30, month 13, …). */
    val isValidDate: Boolean get() = ofDayNumber(dayNumber) == this

    /** ISO weekday: Monday = 1 … Sunday = 7 (Postgres `isodow`). */
    val isoWeekday: Int get() = Math.floorMod(dayNumber + 3, 7L).toInt() + 1

    /** The Monday that starts this day's ISO week. */
    val isoWeekStart: LocalDay get() = adding(days = 1 - isoWeekday)

    /** This day moved by [days] (negative = earlier). */
    fun adding(days: Int): LocalDay = ofDayNumber(dayNumber + days)

    fun next(): LocalDay = adding(days = 1)

    fun previous(): LocalDay = adding(days = -1)

    /** Whole days from this day to [other] (positive when [other] is later). */
    fun daysUntil(other: LocalDay): Long = other.dayNumber - dayNumber

    override fun compareTo(other: LocalDay): Int =
        compareValuesBy(this, other, LocalDay::year, LocalDay::month, LocalDay::day)

    /** `yyyy-MM-dd`, the only day format that may reach the backend (ST-3). */
    override fun toString(): String = "${pad(year, 4)}-${pad(month, 2)}-${pad(day, 2)}"

    private fun pad(value: Int, width: Int) = value.toString().padStart(width, '0')

    companion object {
        fun ofDayNumber(number: Long): LocalDay = of(LocalDate.ofEpochDay(number))

        fun of(date: LocalDate): LocalDay = LocalDay(date.year, date.monthValue, date.dayOfMonth)

        private val wireShape = Regex("[0-9]{4}-[0-9]{2}-[0-9]{2}")

        /** Parses exactly `yyyy-MM-dd`; null for anything else or a date that does not exist. */
        fun fromWire(text: String): LocalDay? {
            if (!wireShape.matches(text)) return null
            val (year, month, day) = text.split("-").map(String::toInt)
            return LocalDay(year, month, day).takeIf { it.isValidDate }
        }
    }
}

/**
 * The phone's time zone and first weekday, passed in by the caller: rules never ask the system themselves. Always
 * Gregorian, whatever calendar the phone shows.
 */
data class LocalCalendar(val zone: ZoneId, val firstWeekday: Weekday = Weekday.SUNDAY) {
    /** The local day that contains [instant]. */
    fun day(instant: Instant): LocalDay = LocalDay.of(instant.atZone(zone).toLocalDate())

    /** Local midnight that starts [day] (the first instant of the day where a clock change skips midnight). */
    fun start(day: LocalDay): Instant = LocalDate.ofEpochDay(day.dayNumber).atStartOfDay(zone).toInstant()

    /** [days] calendar days later at the same wall-clock time (23 h or 25 h across a clock change). */
    fun plusDays(instant: Instant, days: Int): Instant = instant.atZone(zone).plusDays(days.toLong()).toInstant()

    fun weekday(instant: Instant): Weekday = Weekday.of(day(instant))

    /** Wall-clock minutes after midnight (hour × 60 + minute). */
    fun minuteOfDay(instant: Instant): Int = instant.atZone(zone).run { hour * 60 + minute }

    /** 0 … 6: the column of [day] in a calendar row that starts on [firstWeekday]. */
    fun column(day: LocalDay): Int = Math.floorMod(Weekday.of(day).number - firstWeekday.number, 7)
}
