package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.minutes
import ch.phish.ungoon.core.seconds
import ch.phish.ungoon.core.value
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration
import java.time.Instant

/** SC-1, SC-2 schedules. Twin of Swift `ScheduleAndTimeTests` / `ScheduleTests`. 2026-12-07 is a Monday. */
class ScheduleTest {
    private val monday = setOf(Weekday.MONDAY)
    private val night = TS.window(monday, 22 * 60, 7 * 60)

    @Test
    fun alwaysIsActiveAnytime() {
        assertTrue(Schedule.Always.isActive(TS.date(2026, 12, 7, 3, 33), TS.cal))
        assertTrue(Schedule.Always.isValid)
    }

    @Test
    fun windowCrossingMidnight() {
        val cases = listOf(
            TS.date(2026, 12, 7, 21, 59) to false, // Monday before the start
            TS.date(2026, 12, 7, 22, 0) to true,
            TS.date(2026, 12, 7, 23, 59) to true,
            TS.date(2026, 12, 8, 0, 0) to true, // Tuesday after midnight, carried over from Monday
            TS.date(2026, 12, 8, 6, 59) to true,
            TS.date(2026, 12, 8, 7, 0) to false, // the end is exclusive
            TS.date(2026, 12, 8, 22, 30) to false, // Tuesday is not in the set
            TS.date(2026, 12, 7, 1, 0) to false, // early Monday belongs to Sunday
        )
        for ((instant, active) in cases) assertEquals("$instant", active, night.isActive(instant, TS.cal))
    }

    @Test
    fun sameDayWindow() {
        val school = TS.window(setOf(Weekday.MONDAY, Weekday.TUESDAY), 8 * 60, 12 * 60)
        assertTrue(school.isActive(TS.date(2026, 12, 8, 8), TS.cal))
        assertFalse(school.isActive(TS.date(2026, 12, 8, 12), TS.cal))
        assertFalse(school.isActive(TS.date(2026, 12, 9, 9), TS.cal))
    }

    @Test
    fun endOfDayWindowUses1440() {
        val evening = TS.window(Weekday.everyDay, 20 * 60, 1440)
        assertTrue(evening.isValid)
        assertTrue(evening.isActive(TS.date(2026, 12, 7, 23, 59, 59), TS.cal))
        assertFalse(evening.isActive(TS.date(2026, 12, 8, 0, 0), TS.cal))
    }

    /** 2027-03-28 in Zurich: 02:00 becomes 03:00. The window is 01:00 to 04:00 on Sunday. */
    @Test
    fun windowsKeepWallClockAcrossDST() {
        val window = TS.window(setOf(Weekday.SUNDAY), 60, 240)
        assertTrue(window.isActive(TS.date(2027, 3, 28, 1, 30), TS.cal))
        assertTrue(window.isActive(TS.date(2027, 3, 28, 3, 30), TS.cal))
        assertFalse(window.isActive(TS.date(2027, 3, 28, 4, 0), TS.cal))
    }

    @Test
    fun invalidSchedules() {
        val invalid = listOf(
            Schedule.Windows(emptyList()),
            TS.window(emptySet(), 0, 60),
            TS.window(monday, 60, 60),
            TS.window(monday, 1440, 60),
            TS.window(monday, 0, 1441),
            Schedule.Windows(List(5) { ScheduleWindow(monday, 0, 60) }),
        )
        for (schedule in invalid) assertFalse("$schedule", schedule.isValid)
    }

    @Test
    fun fourWindowsAllowed() {
        assertTrue(Schedule.Windows(List(4) { ScheduleWindow(monday, it * 60, it * 60 + 30) }).isValid)
    }

    @Test
    fun coverageComparison() {
        val all = TS.window(Weekday.everyDay, 0, 1440)
        assertTrue(all.isCoveredBy(Schedule.Always))
        assertTrue(Schedule.Always.isCoveredBy(all))
        assertFalse(Schedule.Always.isCoveredBy(night))
        assertTrue(night.isCoveredBy(Schedule.Always))
        val wider = TS.window(monday, 21 * 60, 8 * 60)
        assertTrue(night.isCoveredBy(wider))
        assertFalse(wider.isCoveredBy(night))
        val two = Schedule.Windows(night.windows + ScheduleWindow(setOf(Weekday.FRIDAY), 0, 60))
        assertTrue(night.isCoveredBy(two))
    }

    @Test
    fun weekdayPrevious() {
        assertEquals(Weekday.SATURDAY, Weekday.SUNDAY.previous)
        assertEquals(Weekday.SUNDAY, Weekday.MONDAY.previous)
    }
}

/** SC-4 local days, SC-6 trusted time. Twin of Swift `ScheduleAndTimeTests` / `TimeTests`. */
class TimeTest {
    private fun at(wall: Instant, uptimeSeconds: Long, bootId: String? = null) =
        ClockReading(wall, Duration.ofSeconds(uptimeSeconds), bootId)

    @Test
    fun midnightRollover() {
        assertEquals(day(2026, 12, 3), TS.cal.day(TS.date(2026, 12, 3, 23, 59, 59)))
        assertEquals(day(2026, 12, 4), TS.cal.day(TS.date(2026, 12, 4)))
    }

    /** 09:00 UTC is 23:00 the day before in Honolulu and 23:00 the same day in Kiritimati. */
    @Test
    fun sameInstantDifferentLocalDays() {
        val instant = TS.date(2026, 12, 3, 9, tz = "UTC")
        assertEquals(day(2026, 12, 2), TS.calendar("Pacific/Honolulu").day(instant))
        assertEquals(day(2026, 12, 3), TS.calendar("UTC").day(instant))
        assertEquals(day(2026, 12, 3), TS.calendar("Pacific/Kiritimati").day(instant))
    }

    @Test
    fun descriptionIsIsoDay() {
        assertEquals("2027-03-09", "${day(2027, 3, 9)}")
    }

    @Test
    fun nextDayAcrossDSTAndYearEnd() {
        val cases = mapOf(
            day(2027, 3, 27) to day(2027, 3, 28),
            day(2027, 3, 28) to day(2027, 3, 29),
            day(2027, 10, 31) to day(2027, 11, 1),
            day(2026, 12, 31) to day(2027, 1, 1),
            day(2028, 2, 28) to day(2028, 2, 29),
        )
        for ((day, next) in cases) assertEquals(next, day.next())
    }

    @Test
    fun clockSetBackIsIgnoredWithoutServer() {
        val back = TS.now - 30.hours
        val reference = TimeReference().observe(at(TS.now, 1_000)).observe(at(back, 1_010))
        assertEquals(TS.now + 10.seconds, reference.trustedNow(at(back, 1_010)))
        assertEquals(TS.now + 60.seconds, reference.trustedNow(at(TS.now + 60.seconds, 1_060)))
    }

    @Test
    fun serverAnchorIgnoresWallClockBothWays() {
        val reference = TimeReference().recordServerTime(TS.now, 1_000.seconds)
        assertEquals(TS.now + 60.seconds, reference.trustedNow(at(TS.now + (24 * 30).hours, 1_060)))
        assertEquals(TS.now + 60.seconds, reference.trustedNow(at(TS.now - 5.hours, 1_060)))
    }

    /** Forward a year, observe, then back: trusted time must keep moving, never freeze. */
    @Test
    fun forwardThenBackWithoutAnchorNeverFreezes() {
        val yearAhead = TS.now + (24 * 365).hours
        val reference = TimeReference().observe(at(TS.now, 1_000)).observe(at(yearAhead, 1_100))
        assertEquals(TS.now + 100.seconds, reference.trustedNow(at(yearAhead, 1_100)))
        // Back to the real time: trusted time keeps advancing with the monotonic clock.
        val first = reference.trustedNow(at(TS.now + 200.seconds, 1_200))
        val second = reference.trustedNow(at(TS.now + 200.seconds + 5.hours, 1_200 + 5 * 3_600))
        assertEquals(TS.now + 200.seconds, first)
        assertEquals(first + 5.hours, second)

        // Everything measured in elapsed time still ends after real elapsed time.
        val social = TS.module(ModuleSlot.SOCIAL).copy(nudge = NudgeSettings(openCap = 50))
        val runtime = TS.runtime(social, first).recordNudgeOpen(social, first).state
        val after48h = reference.trustedNow(at(TS.now, 1_200 + 48 * 3_600))
        assertTrue(UnlockEngine.decide(social, runtime, TS.context(after48h, partner = false)).isShielded)

        val grant = UnlockGrant.make(ModuleSlot.PORN, first, 15).value.apply(first).value
        assertFalse(grant.isActive(reference.trustedNow(at(TS.now, 1_200 + 15 * 60))))

        val run = CooldownRun(step = 0, duration = 60, startedAt = first).resume(first)
        val wrongWall = TS.now - 999.seconds
        assertTrue(run.isFinished(reference.trustedNow(at(wrongWall, 1_260))))

        val gambling = TS.module(ModuleSlot.GAMBLING)
        val pending = PendingChange(gambling, gambling.copy(level = Level.COMMIT), first)
        assertTrue(pending.isMature(gambling, reference.trustedNow(at(wrongWall, 1_200 + 24 * 3_600))))
    }

    /** LV-8: no anchor beyond the phone itself, clock 30 days ahead: the lock is still active. */
    @Test
    fun forwardClockWithoutServerKeepsLockActive() {
        val module = TS.module(ModuleSlot.PORN, lock = TS.lock(days = 7))
        val forward = at(TS.now + (24 * 30).hours, 1_060)
        val reference = TimeReference().observe(at(TS.now, 1_000)).observe(forward)
        assertTrue(module.hasActiveLockPeriod(reference.trustedNow(forward)))
        assertTrue(reference.needsTimeConfirmation(forward))
    }

    /** LV-8: across a reboot a forward jump is not believed until a server time confirms it. */
    @Test
    fun rebootDoesNotAcceptForwardJumpUntilConfirmed() {
        val lock = TS.lock(days = 7)
        val module = TS.module(ModuleSlot.PORN, lock = lock)
        val forward = TS.now + (24 * 30).hours
        val rebooted = at(forward, 90, "boot-b")
        val reference = TimeReference().observe(at(TS.now, 50_000, "boot-a")).observe(rebooted)
        assertEquals(TS.now + 90.seconds, reference.trustedNow(rebooted))
        assertTrue(module.hasActiveLockPeriod(reference.trustedNow(rebooted)))
        assertTrue(reference.needsTimeConfirmation(rebooted))
        // After the reboot it advances at real speed from the safe value.
        assertEquals(TS.now + 190.seconds, reference.trustedNow(at(forward, 190, "boot-b")))
        // A confirmed server time wins in both directions.
        val later = reference.recordServerTime(lock.end + 1.seconds, 200.seconds, "boot-b")
        assertFalse(module.hasActiveLockPeriod(later.trustedNow(at(forward, 200, "boot-b"))))
        val earlier = later.recordServerTime(TS.now + 300.seconds, 300.seconds, "boot-b")
        assertEquals(TS.now + 300.seconds, earlier.trustedNow(at(forward, 300, "boot-b")))
    }

    @Test
    fun rebootSetBackStillAdvancesFromAnchor() {
        val reference = TimeReference().recordServerTime(TS.now, 1_000.seconds)
        val reading = at(TS.now - 100.seconds, 5)
        assertEquals(TS.now + 5.seconds, reference.trustedNow(reading))
        assertFalse(reference.needsTimeConfirmation(reading))
    }

    @Test
    fun freshReferenceUsesDeviceTime() {
        assertEquals(TS.now, TimeReference().trustedNow(ClockReading(TS.now)))
        assertEquals(TS.now, TimeReference().trustedNow(at(TS.now, 10)))
        assertEquals(TS.now, TimeReference().observe(at(TS.now, 10)).anchor?.time)
    }

    @Test
    fun timeReferenceRoundTripsThroughSerialization() {
        val reference = TimeReference().observe(at(TS.now, 10, "b"))
        val text = Json.encodeToString(TimeReference.serializer(), reference)
        assertEquals(reference, Json.decodeFromString(TimeReference.serializer(), text))
    }

    /**
     * Android only: a new BOOT_COUNT means a reboot, even when the phone has been up longer than before, so the time
     * it was off is never guessed.
     */
    @Test
    fun aNewBootIdIsARebootEvenWithAHigherUptime() {
        val reference = TimeReference().observe(at(TS.now, 100, "7"))
        val reading = at(TS.now + 2.hours, 3_600, "8")
        assertEquals(TS.now + 1.hours, reference.trustedNow(reading))
        assertEquals(60.minutes, reference.deviceClockOffset(reading))
    }
}
