package ch.phish.ungoon.core

import ch.phish.ungoon.core.rules.Attempt
import ch.phish.ungoon.core.rules.DecisionContext
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.LockPeriod
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.Schedule
import ch.phish.ungoon.core.rules.ScheduleWindow
import ch.phish.ungoon.core.rules.ShieldTargetSet
import ch.phish.ungoon.core.rules.TargetCounts
import ch.phish.ungoon.core.rules.Weekday
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

/** Fixed calendars and dates, the twin of Swift's `TestSupport`: tests never read the real clock. */
object TS {
    const val ZURICH = "Europe/Zurich"

    val cal = calendar()

    /** 2026-12-03 10:00 Zurich, a Thursday. */
    val now = date(2026, 12, 3, 10)

    fun calendar(zone: String = ZURICH) = LocalCalendar(ZoneId.of(zone))

    @Suppress("LongParameterList")
    fun date(
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 0,
        minute: Int = 0,
        second: Int = 0,
        tz: String = ZURICH,
    ): Instant = ZonedDateTime.of(year, month, day, hour, minute, second, 0, ZoneId.of(tz)).toInstant()

    /** Made-up package names; [tag] makes two selections of the same size differ. */
    fun targets(apps: Int = 3, categories: Int = 1, web: Int = 0, tag: Int = 1) = ShieldTargetSet(
        packages = (1..apps).mapTo(mutableSetOf()) { "com.example.t$tag.app$it" },
        counts = TargetCounts(apps, categories, web),
    )

    fun module(
        slot: ModuleSlot,
        level: Level = slot.kind.defaultLevel,
        lock: LockPeriod? = null,
        schedule: Schedule = Schedule.Always,
        targets: ShieldTargetSet = targets(),
    ) = Module(slot, level = level, schedule = schedule, targets = targets, lockPeriod = lock)

    fun runtime(module: Module, now: Instant = this.now, calendar: LocalCalendar = cal) =
        ModuleRuntime(module, now, calendar)

    fun context(now: Instant = this.now, partner: Boolean = true, calendar: LocalCalendar = cal) =
        DecisionContext(now, calendar, partner)

    fun lock(days: Int, from: Instant = now): LockPeriod = LockPeriod.make(from, days, cal).value

    fun window(days: Set<Weekday>, start: Int, end: Int) = Schedule.Windows(listOf(ScheduleWindow(days, start, end)))
}

val Int.seconds: Duration get() = Duration.ofSeconds(toLong())
val Int.minutes: Duration get() = Duration.ofMinutes(toLong())
val Int.hours: Duration get() = Duration.ofHours(toLong())

fun day(year: Int, month: Int, day: Int) = LocalDay(year, month, day)

/** The value of an answer that must not be a refusal. */
val <T, E> Outcome<T, E>.value: T
    get() = when (this) {
        is Outcome.Success -> value
        is Outcome.Refused -> throw AssertionError("refused: $error")
    }

/** The new state of an attempt that must not be a refusal. */
val <S> Attempt<S, *>.done: S get() = state.also { outcome.value }

fun <E> assertRefused(error: E, outcome: Outcome<*, E>, message: String? = null) =
    assertEquals(message, error, outcome.errorOrNull)

/** Reading [text] must fail: every bad value ends as an `IllegalArgumentException`, never as a wrong object. */
fun assertUnreadable(text: String, read: (String) -> Any?) {
    val error = runCatching { read(text) }.exceptionOrNull()
    assertTrue("$text gave $error", error is IllegalArgumentException)
}
