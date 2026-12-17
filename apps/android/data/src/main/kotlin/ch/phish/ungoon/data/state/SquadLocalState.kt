package ch.phish.ungoon.data.state

import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadWeek
import ch.phish.ungoon.data.squad.SquadOverview
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonObject
import java.time.Instant

/** SQ-6, SQ-7, D5: what this phone remembers about my squad. Never sent. */
@Serializable(with = SquadLocalStateSerializer::class)
data class SquadLocalState(
    /** My latest weekly answer. The server does not even have it while I do not share it. */
    val answer: WeeklyAnswer? = null,
    /** K1-WeekComplete: the week whose card was closed. */
    val celebratedWeek: LocalDay? = null,
    /** K4-Done: the one offer to share the answer was shown. */
    val shareOfferShown: Boolean = false,
    /** Active when last read: the Sunday reminder then also comes after an offline start. */
    val isActive: Boolean = false,
    /** The week the server last said I answered (maybe on another phone), or that of an erased answer. */
    val serverAnsweredWeek: LocalDay? = null,
) {
    data class WeeklyAnswer(val week: LocalDay, val answer: SquadCheckInAnswer) {
        override fun toString(): String = "WeeklyAnswer(redacted)"
    }

    /** Answered here or on another phone. */
    val answeredWeeks: Set<LocalDay> get() = setOfNotNull(answer?.week, serverAnsweredWeek)

    /**
     * Takes over a fresh overview. The server's "not yet" for the week of my answer wins (I left and joined again on
     * another phone), unless the answer is newer than the overview ([keepsAnswer]). It says nothing about other weeks.
     */
    fun updated(overview: SquadOverview, now: Instant, keepsAnswer: Boolean = false): SquadLocalState {
        val known = copy(isActive = overview.phase == SquadPhase.ACTIVE)
        val checkedIn = overview.me?.checkedIn ?: return known
        val week = SquadWeek.serverWeekStart(now)
        if (checkedIn) return known.copy(serverAnsweredWeek = week)
        return known.copy(
            serverAnsweredWeek = serverAnsweredWeek.takeIf { it != week },
            answer = answer.takeIf { keepsAnswer || it?.week != week },
        )
    }

    /** PR-4: forgets what I answered, not that the week is answered. */
    fun withoutAnswer(): SquadLocalState {
        val week = answer?.week ?: return this
        return copy(answer = null, serverAnsweredWeek = maxOf(week, serverAnsweredWeek ?: week))
    }
}

/** Field by field: one this build cannot read is dropped alone. */
internal object SquadLocalStateSerializer : KSerializer<SquadLocalState> {
    @Serializable
    private class Stored(
        val answeredWeek: LocalDay? = null,
        val answer: String? = null,
        val celebratedWeek: LocalDay? = null,
        val shareOfferShown: Boolean = false,
        val isActive: Boolean = false,
        val serverAnsweredWeek: LocalDay? = null,
    )

    private val answerCodes = mapOf(
        "good" to SquadCheckInAnswer.GOOD,
        "mixed" to SquadCheckInAnswer.MIXED,
        "rough" to SquadCheckInAnswer.ROUGH,
        "justCheckingIn" to SquadCheckInAnswer.JUST_CHECKING_IN,
    )

    override val descriptor: SerialDescriptor = Stored.serializer().descriptor

    override fun serialize(encoder: Encoder, value: SquadLocalState) = encoder.encodeSerializableValue(
        Stored.serializer(),
        Stored(
            answeredWeek = value.answer?.week,
            answer = value.answer?.let { mine -> answerCodes.entries.first { it.value == mine.answer }.key },
            celebratedWeek = value.celebratedWeek,
            shareOfferShown = value.shareOfferShown,
            isActive = value.isActive,
            serverAnsweredWeek = value.serverAnsweredWeek,
        ),
    )

    override fun deserialize(decoder: Decoder): SquadLocalState {
        require(decoder is JsonDecoder) { "only stored as JSON" }
        val fields = decoder.decodeJsonElement() as? JsonObject ?: return SquadLocalState()
        fun <T> read(name: String, type: DeserializationStrategy<T>): T? = try {
            fields[name]?.let { decoder.json.decodeFromJsonElement(type, it) }
        } catch (_: IllegalArgumentException) {
            null
        }
        val week = read("answeredWeek", LocalDay.serializer())
        val answer = read("answer", String.serializer())?.let { answerCodes[it] }
        return SquadLocalState(
            answer = if (week != null && answer != null) SquadLocalState.WeeklyAnswer(week, answer) else null,
            celebratedWeek = read("celebratedWeek", LocalDay.serializer()),
            shareOfferShown = read("shareOfferShown", Boolean.serializer()) ?: false,
            isActive = read("isActive", Boolean.serializer()) ?: false,
            serverAnsweredWeek = read("serverAnsweredWeek", LocalDay.serializer()),
        )
    }
}
