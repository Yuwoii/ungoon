package ch.phish.ungoon.core.rules

import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.SerializationException
import kotlinx.serialization.SerializationStrategy
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.serializer

/**
 * The JSON for state kept on the phone: fields added later are optional, fields of a newer version are skipped, and
 * defaults are written out so that a later change of a default never changes stored settings.
 *
 * Reading fails with an exception that never quotes the stored text: it holds app names and sites, and an exception
 * may end in a crash report.
 */
object SnapshotJson {
    @OptIn(ExperimentalSerializationApi::class)
    private val json = Json {
        ignoreUnknownKeys = true
        coerceInputValues = true
        encodeDefaults = true
        exceptionsWithDebugInfo = false
    }

    fun <T> encodeToString(serializer: SerializationStrategy<T>, value: T): String =
        json.encodeToString(serializer, value)

    inline fun <reified T> encodeToString(value: T): String = encodeToString(serializer<T>(), value)

    fun <T> decodeFromString(deserializer: DeserializationStrategy<T>, text: String): T =
        withoutQuotes { json.decodeFromString(deserializer, text) }

    inline fun <reified T> decodeFromString(text: String): T = decodeFromString(serializer<T>(), text)

    fun <T> encodeToJsonElement(serializer: SerializationStrategy<T>, value: T): JsonElement =
        json.encodeToJsonElement(serializer, value)

    fun <T> decodeFromJsonElement(deserializer: DeserializationStrategy<T>, element: JsonElement): T =
        withoutQuotes { json.decodeFromJsonElement(deserializer, element) }

    fun parseToJsonElement(text: String): JsonElement = withoutQuotes { json.parseToJsonElement(text) }

    /** Even without debug info the library names the value it stumbled over, so only the kind of error is kept. */
    private fun <T> withoutQuotes(read: () -> T): T = try {
        read()
    } catch (error: UnknownCodeException) {
        throw error
    } catch (error: RuntimeException) {
        throw SerializationException("unreadable stored state (${error.javaClass.simpleName})")
    }
}
