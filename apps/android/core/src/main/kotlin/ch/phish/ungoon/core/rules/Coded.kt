package ch.phish.ungoon.core.rules

import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.nullable
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

/** An enum with a stable text form: Swift's raw value, stored on disk and (for some) sent to the server. */
interface Coded {
    val code: String
}

/** The entry with this code, or null for a word this build does not know. */
fun <E : Coded> List<E>.withCode(code: String): E? = firstOrNull { it.code == code }

/**
 * Stored state names something this build does not know and that has no safe stand-in (a module slot). The lenient
 * collections below leave such an entry out. The message never repeats the stored text.
 */
class UnknownCodeException(what: String) : SerializationException("unknown $what")

/**
 * Reads and writes an enum by its [Coded.code]. An unknown word (written by a newer app version) becomes [fallback],
 * so it never makes the whole stored state unreadable; without a fallback it is an [UnknownCodeException].
 */
abstract class CodedSerializer<E : Coded>(
    private val name: String,
    private val entries: List<E>,
    private val fallback: E? = null,
) : KSerializer<E> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor(name, PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: E) = encoder.encodeString(value.code)

    override fun deserialize(decoder: Decoder): E =
        entries.withCode(decoder.decodeString()) ?: fallback ?: throw UnknownCodeException(name)
}

/** The same for an optional field: an unknown word reads as null. */
@OptIn(ExperimentalSerializationApi::class)
abstract class OptionalCodedSerializer<E : Coded>(
    name: String,
    private val entries: List<E>,
) : KSerializer<E?> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor(name, PrimitiveKind.STRING).nullable

    override fun serialize(encoder: Encoder, value: E?) {
        if (value == null) {
            encoder.encodeNull()
        } else {
            encoder.encodeNotNullMark()
            encoder.encodeString(value.code)
        }
    }

    override fun deserialize(decoder: Decoder): E? =
        if (decoder.decodeNotNullMark()) entries.withCode(decoder.decodeString()) else decoder.decodeNull()
}

/** A list that leaves out entries about a module slot this build does not know. Any other damage still fails. */
fun <T> lenientList(item: KSerializer<T>): KSerializer<List<T>> = object : KSerializer<List<T>> {
    private val plain = ListSerializer(item)
    override val descriptor: SerialDescriptor = plain.descriptor

    override fun serialize(encoder: Encoder, value: List<T>) = plain.serialize(encoder, value)

    override fun deserialize(decoder: Decoder): List<T> {
        if (decoder !is JsonDecoder) return plain.deserialize(decoder)
        val array = decoder.decodeJsonElement() as? JsonArray ?: throw SerializationException("expected a list")
        return array.mapNotNull { decoder.json.readKnown(item, it) }
    }
}

/** A map by module slot that leaves out slots this build does not know. Any other damage still fails. */
fun <T> lenientSlotMap(item: KSerializer<T>): KSerializer<Map<ModuleSlot, T>> =
    object : KSerializer<Map<ModuleSlot, T>> {
        private val plain = MapSerializer(String.serializer(), item)
        override val descriptor: SerialDescriptor = plain.descriptor

        override fun serialize(encoder: Encoder, value: Map<ModuleSlot, T>) =
            plain.serialize(encoder, value.mapKeys { it.key.code })

        override fun deserialize(decoder: Decoder): Map<ModuleSlot, T> {
            if (decoder !is JsonDecoder) return plain.deserialize(decoder).knownSlots()
            val fields = decoder.decodeJsonElement() as? JsonObject ?: throw SerializationException("expected a map")
            return buildMap {
                for ((slot, element) in fields.knownSlots()) {
                    decoder.json.readKnown(item, element)?.let { put(slot, it) }
                }
            }
        }
    }

private fun <T> Map<String, T>.knownSlots(): Map<ModuleSlot, T> = buildMap {
    for ((code, value) in this@knownSlots) ModuleSlot.entries.withCode(code)?.let { put(it, value) }
}

private fun <T> Json.readKnown(item: KSerializer<T>, element: JsonElement): T? = try {
    decodeFromJsonElement(item, element)
} catch (_: UnknownCodeException) {
    null
}
