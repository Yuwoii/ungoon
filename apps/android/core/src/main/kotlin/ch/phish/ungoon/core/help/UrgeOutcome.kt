package ch.phish.ungoon.core.help

import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.LocalCalendar
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant

/** X3 "Did you get through it?" (SO-2). Private journal on this phone: never sent (D7, PR-2). */
@Serializable
enum class UrgeOutcome(override val code: String) : Coded {
    @SerialName("gotThrough")
    GOT_THROUGH("gotThrough"),

    @SerialName("notThisTime")
    NOT_THIS_TIME("notThisTime"),
}

/** X3, optional: how the urge feels now. On this phone only. */
@Serializable
enum class UrgeFeeling(override val code: String) : Coded {
    @SerialName("weaker")
    WEAKER("weaker"),

    @SerialName("same")
    SAME("same"),

    @SerialName("stronger")
    STRONGER("stronger"),
}

/**
 * "You got through N of M urges this month" (X3, SO-2): [gotThrough] of [answered]. A skipped question counts as a
 * session only.
 */
data class UrgeMonthSummary(val sessions: Int, val answered: Int, val gotThrough: Int) {
    /** One finished guide; a null outcome = skipped. */
    data class Entry(val endedAt: Instant, val outcome: UrgeOutcome?)

    /** Show the sentence only once something was answered. */
    val hasAnswers: Boolean get() = answered > 0

    companion object {
        /** The month that contains [now] in the user's calendar. */
        fun of(entries: List<Entry>, now: Instant, calendar: LocalCalendar): UrgeMonthSummary {
            fun month(instant: Instant) = calendar.day(instant).let { it.year to it.month }
            val inMonth = entries.filter { month(it.endedAt) == month(now) }
            return UrgeMonthSummary(
                sessions = inMonth.size,
                answered = inMonth.count { it.outcome != null },
                gotThrough = inMonth.count { it.outcome == UrgeOutcome.GOT_THROUGH },
            )
        }
    }
}
