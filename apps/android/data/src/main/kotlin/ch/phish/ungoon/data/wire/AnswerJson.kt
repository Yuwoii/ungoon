package ch.phish.ungoon.data.wire

import ch.phish.ungoon.core.rules.UuidSerializer
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import java.time.DateTimeException
import java.time.Instant
import java.time.OffsetDateTime
import java.util.UUID

/** Reads the server's answers. New fields are ignored; a missing or wrong one makes the answer unusable (null). */
internal object AnswerJson {
    private val json = Json { ignoreUnknownKeys = true }

    fun <T> decodeOrNull(serializer: DeserializationStrategy<T>, text: String): T? = try {
        json.decodeFromString(serializer, text)
    } catch (_: IllegalArgumentException) {
        // Dropped on purpose: its message repeats parts of the answer, which can hold names and tokens.
        null
    }
}

/** Postgres times: a fraction of any length and `+00:00`, or `Z`. */
internal object ServerTimeSerializer : KSerializer<Instant> {
    override val descriptor = PrimitiveSerialDescriptor("ServerTime", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: Instant) = encoder.encodeString(value.toString())

    override fun deserialize(decoder: Decoder): Instant =
        parseServerTime(decoder.decodeString()) ?: throw SerializationException("not a time")
}

internal fun parseServerTime(text: String): Instant? = try {
    OffsetDateTime.parse(text).toInstant()
} catch (_: DateTimeException) {
    null
}

internal typealias ServerTime = @Serializable(with = ServerTimeSerializer::class) Instant
internal typealias ServerId = @Serializable(with = UuidSerializer::class) UUID

/**
 * Why a call was refused, in the three shapes that exist: `{error, retry_at}` from the functions, `{message: "UG_…"}`
 * from the database, `{error_code}` or `{code}` from sign-in.
 */
internal class ServerError private constructor(private val fields: JsonObject?) {
    val error: String? get() = text("error")
    val message: String? get() = text("message")
    val retryAt: Instant? get() = text("retry_at")?.let(::parseServerTime)
    val codes: Set<String> get() = setOfNotNull(text("error_code"), text("error"), text("code"))

    private fun text(name: String): String? =
        (fields?.get(name) as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull

    companion object {
        fun from(body: String): ServerError = ServerError(AnswerJson.decodeOrNull(JsonObject.serializer(), body))
    }
}
