package ch.phish.ungoon.core.squads

import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.LocalDay
import java.time.Instant
import java.time.ZoneId

/** The squad week: an ISO week (Monday … Sunday), named by its Monday, `week_start` on the wire (SQ-6). */
object SquadWeek {
    /** `squad_today()` on the server is the Zurich date. */
    private val serverZone: ZoneId = ZoneId.of("Europe/Zurich")

    fun localDay(instant: Instant, zone: ZoneId): LocalDay = LocalCalendar(zone).day(instant)

    /** The Monday of the week that contains [instant] in the user's time zone. */
    fun start(instant: Instant, zone: ZoneId): LocalDay = localDay(instant, zone).isoWeekStart

    fun isWeekStart(day: LocalDay): Boolean = day.isValidDate && day.isoWeekday == 1

    fun previous(week: LocalDay): LocalDay = week.adding(days = -7)

    /** The week the server calls "this week". */
    fun serverWeekStart(now: Instant): LocalDay = start(now, serverZone)

    /**
     * SQ-6: the weeks the server takes now: those of yesterday, today and tomorrow in Zurich. Every local date on
     * earth is within one day of the Zurich date, so the user's own week is always one of them.
     */
    fun serverAcceptedWeekStarts(now: Instant): Set<LocalDay> {
        val today = localDay(now, serverZone)
        return (-1..1).mapTo(mutableSetOf()) { today.adding(days = it).isoWeekStart }
    }

    fun isAcceptedByServer(weekStart: LocalDay, now: Instant): Boolean =
        isWeekStart(weekStart) && weekStart in serverAcceptedWeekStarts(now)
}
