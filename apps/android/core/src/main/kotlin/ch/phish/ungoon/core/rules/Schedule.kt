package ch.phish.ungoon.core.rules

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.time.Instant
import java.util.BitSet

/** Day of the week with Swift's `Calendar` numbers (1 = Sunday … 7 = Saturday). */
@Serializable
enum class Weekday {
    SUNDAY,
    MONDAY,
    TUESDAY,
    WEDNESDAY,
    THURSDAY,
    FRIDAY,
    SATURDAY,
    ;

    val number: Int get() = ordinal + 1

    /** The day before (Sunday → Saturday). */
    val previous: Weekday get() = entries[(ordinal + 6) % 7]

    companion object {
        val everyDay: Set<Weekday> = entries.toSet()

        fun of(day: LocalDay): Weekday = entries[day.isoWeekday % 7]
    }
}

/**
 * One schedule window (SC-1): weekdays, and start and end as wall-clock minutes after local midnight, so a window
 * keeps its local times across a clock change.
 *
 * [startMinute] 0 ..< 1440, [endMinute] 0 … 1440. An end before the start crosses midnight into the next day; the
 * weekdays name the day it starts on.
 */
@Serializable
data class ScheduleWindow(val weekdays: Set<Weekday>, val startMinute: Int, val endMinute: Int) {
    val crossesMidnight: Boolean get() = endMinute < startMinute

    val isValid: Boolean
        get() = weekdays.isNotEmpty() && startMinute in 0 until MINUTES_PER_DAY &&
            endMinute in 0..MINUTES_PER_DAY && startMinute != endMinute

    fun contains(weekday: Weekday, minuteOfDay: Int): Boolean = if (crossesMidnight) {
        (weekday in weekdays && minuteOfDay >= startMinute) ||
            (weekday.previous in weekdays && minuteOfDay < endMinute)
    } else {
        weekday in weekdays && minuteOfDay in startMinute until endMinute
    }
}

private const val MINUTES_PER_DAY = 1440

/** A module's schedule (SC-1, SC-2). v1 only uses [Always]; the rules are here so that later versions agree. */
@Serializable(with = ScheduleSerializer::class)
sealed interface Schedule {
    /** Every minute of every day (SC-2). */
    data object Always : Schedule

    /** Active inside any of 1 … `MAX_SCHEDULE_WINDOWS` windows. */
    data class Windows(val windows: List<ScheduleWindow>) : Schedule

    val isValid: Boolean
        get() = when (this) {
            Always -> true
            is Windows -> windows.size in 1..RuleConstants.MAX_SCHEDULE_WINDOWS && windows.all { it.isValid }
        }

    fun isActive(now: Instant, calendar: LocalCalendar): Boolean =
        covers(calendar.weekday(now), calendar.minuteOfDay(now))

    /** The covered wall-clock minutes of a week; index = (weekday − 1) × 1440 + minute. */
    val weeklyCoverage: BitSet
        get() = BitSet(7 * MINUTES_PER_DAY).also { bits ->
            for (day in Weekday.entries) {
                for (minute in 0 until MINUTES_PER_DAY) {
                    if (covers(day, minute)) bits.set(day.ordinal * MINUTES_PER_DAY + minute)
                }
            }
        }

    /** LV-9 / LV-10: [other] covers every minute this one covers, so moving to [other] weakens nothing (SC-2). */
    fun isCoveredBy(other: Schedule): Boolean {
        if (other == Always || other == this) return true
        return weeklyCoverage.apply { andNot(other.weeklyCoverage) }.isEmpty
    }

    private fun covers(weekday: Weekday, minute: Int): Boolean = when (this) {
        Always -> true
        is Windows -> windows.any { it.contains(weekday, minute) }
    }
}

/** A kind of schedule this build does not know reads as [Schedule.Always]: more blocking, never less. */
object ScheduleSerializer : KSerializer<Schedule> {
    @Serializable
    private class Stored(val windows: List<ScheduleWindow>? = null)

    override val descriptor: SerialDescriptor = Stored.serializer().descriptor

    override fun serialize(encoder: Encoder, value: Schedule) =
        encoder.encodeSerializableValue(Stored.serializer(), Stored((value as? Schedule.Windows)?.windows))

    override fun deserialize(decoder: Decoder): Schedule =
        decoder.decodeSerializableValue(Stored.serializer()).windows?.let { Schedule.Windows(it) } ?: Schedule.Always
}
