package ch.phish.ungoon.core.rules

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.time.DateTimeException
import java.time.Duration
import java.time.Instant
import java.util.UUID

/** Instants in stored state: ISO 8601 with every digit kept (the wire format is whole seconds, see `WireJson`). */
object InstantSerializer : KSerializer<Instant> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("Instant", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: Instant) = encoder.encodeString(value.toString())

    override fun deserialize(decoder: Decoder): Instant = try {
        Instant.parse(decoder.decodeString())
    } catch (error: DateTimeException) {
        throw SerializationException("not an instant", error)
    }
}

object DurationSerializer : KSerializer<Duration> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("Duration", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: Duration) = encoder.encodeString(value.toString())

    override fun deserialize(decoder: Decoder): Duration = try {
        Duration.parse(decoder.decodeString())
    } catch (error: DateTimeException) {
        throw SerializationException("not a duration", error)
    }
}

object UuidSerializer : KSerializer<UUID> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("UUID", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: UUID) = encoder.encodeString(value.toString())

    override fun deserialize(decoder: Decoder): UUID =
        parseUuid(decoder.decodeString()) ?: throw SerializationException("not a UUID")
}

private val uuidShape = Regex("[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}")

/** `UUID.fromString` also takes short groups ("1-1-1-1-1"); this takes only the full form. */
fun parseUuid(text: String): UUID? = if (uuidShape.matches(text)) UUID.fromString(text) else null
