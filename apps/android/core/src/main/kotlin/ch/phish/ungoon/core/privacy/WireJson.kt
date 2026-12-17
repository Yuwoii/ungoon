package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.rules.CodedSerializer
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.WeakeningReason
import java.time.DateTimeException
import java.time.Instant
import java.time.OffsetDateTime
import java.time.temporal.ChronoUnit
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.SerializationStrategy
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

/**
 * The JSON every outbound payload uses. Byte for byte what Swift's `OutboundPayloadKeys.encoder()` writes: sorted keys,
 * no spaces, empty optional fields left out (only `lock_until` is sent as null), UTC times in whole seconds, lower-case
 * UUIDs.
 *
 * Decoding is strict: an unknown word or a value out of range fails with an `IllegalArgumentException` (of which
 * `SerializationException` is one).
 */
object WireJson {
    private val json = Json { ignoreUnknownKeys = true }

    fun <T> encode(serializer: SerializationStrategy<T>, value: T): String =
        json.encodeToJsonElement(serializer, value).sorted().toString()

    fun <T> decode(serializer: DeserializationStrategy<T>, text: String): T = json.decodeFromString(serializer, text)

    private fun JsonElement.sorted(): JsonElement = when (this) {
        is JsonObject -> JsonObject(entries.sortedBy { it.key }.associate { (key, value) -> key to value.sorted() })
        is JsonArray -> JsonArray(map { it.sorted() })
        else -> this
    }
}

/** `2026-12-03T09:00:00Z`: the fraction is cut off, not rounded, as in Swift. */
internal object WireInstantSerializer : KSerializer<Instant> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("WireInstant", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: Instant) =
        encoder.encodeString(value.truncatedTo(ChronoUnit.SECONDS).toString())

    override fun deserialize(decoder: Decoder): Instant = try {
        OffsetDateTime.parse(decoder.decodeString()).toInstant()
    } catch (error: DateTimeException) {
        throw SerializationException("not a time", error)
    }
}

/** `2026-12-03`, only for dates that exist. */
internal object WireDaySerializer : KSerializer<LocalDay> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("WireDay", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: LocalDay) = encoder.encodeString(value.toString())

    override fun deserialize(decoder: Decoder): LocalDay =
        LocalDay.fromWire(decoder.decodeString()) ?: throw SerializationException("not a day")
}

/** On the wire an unknown level is an error, unlike in stored state. */
internal object WireLevelSerializer : CodedSerializer<Level>("WireLevel", Level.entries)

internal object WireReasonSerializer :
    CodedSerializer<UnlockPresetReason>("WireReason", UnlockPresetReason.entries)

internal object WireChangeSerializer : CodedSerializer<WeakeningReason>("WireChange", WeakeningReason.entries)
