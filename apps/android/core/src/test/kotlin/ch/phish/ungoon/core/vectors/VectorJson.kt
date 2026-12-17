package ch.phish.ungoon.core.vectors

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.withCode
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.long
import java.time.Instant
import java.time.ZoneId

/**
 * Reads one case's input and remembers what was read: a field Kotlin does not know about must fail the case, or a
 * new input in the Swift generator would be ignored without a word.
 */
class In(private val json: JsonElement, private val path: String = "in") {
    private val children = mutableMapOf<String, In>()
    private var isRead = false

    private val fields get() = json as? JsonObject ?: throw AssertionError("$path is not an object")

    fun opt(key: String): In? {
        isRead = true
        val value = fields[key] ?: return null
        return children.getOrPut(key) { In(value, "$path.$key") }
    }

    operator fun get(key: String): In = opt(key) ?: throw AssertionError("$path.$key is missing")

    val list: List<In>
        get() {
            isRead = true
            val items = json as? JsonArray ?: throw AssertionError("$path is not a list")
            return items.mapIndexed { index, item -> children.getOrPut("$index") { In(item, "$path[$index]") } }
        }

    private val value: JsonPrimitive
        get() {
            isRead = true
            return json as? JsonPrimitive ?: throw AssertionError("$path is not a value")
        }

    val text: String get() = value.also { check(it.isString) { "$path is not a text" } }.content
    val long: Long get() = value.also { check(!it.isString) { "$path is not a number" } }.long
    val int: Int get() = Math.toIntExact(long)
    val bool: Boolean get() = value.boolean
    val at: Instant get() = Instant.ofEpochMilli(long)
    val day: LocalDay
        get() = text.split("-").map(String::toInt).let { (year, month, day) -> LocalDay(year, month, day) }

    fun count(key: String): Int = opt(key)?.int ?: 0
    fun flag(key: String): Boolean = opt(key)?.bool ?: false
    fun <E : Coded> code(entries: List<E>): E = entries.withCode(text) ?: throw AssertionError("$path: no $text")

    /** Left out: Zurich. */
    val calendar: LocalCalendar get() = TS.calendar(opt("zone")?.text ?: TS.ZURICH)
    val zone: ZoneId get() = calendar.zone

    /** This object with the fields of [changes] put over it; null removes a field. */
    fun applying(changes: In): In {
        isRead = true
        changes.isRead = true
        changes.children.clear()
        val merged = (fields + changes.fields).filterValues { it != JsonNull }
        // A part of the same case: whatever is in it must be read as well.
        return In(JsonObject(merged), "${changes.path}(merged)").also { changes.merged = it }
    }

    private var merged: In? = null

    /** Every field nobody asked for. */
    fun unread(): List<String> {
        if (!isRead) return listOf(path)
        merged?.let { return it.unread() }
        val own = when (json) {
            is JsonObject -> json.keys.filter { it !in children }.map { "$path.$it" }
            is JsonArray -> json.indices.filter { "$it" !in children }.map { "$path[$it]" }
            else -> emptyList()
        }
        return own + children.values.flatMap { it.unread() }
    }
}

/** An object without its null fields; use [JsonNull] for a null that is meant. */
fun obj(vararg fields: Pair<String, Any?>): JsonObject =
    JsonObject(fields.filter { it.second != null }.associate { (key, value) -> key to json(value) })

fun json(value: Any?): JsonElement = when (value) {
    null -> JsonNull
    is JsonElement -> value
    is Boolean -> JsonPrimitive(value)
    is Number -> JsonPrimitive(value)
    is String -> JsonPrimitive(value)
    is Coded -> JsonPrimitive(value.code)
    is Instant -> JsonPrimitive(value.toEpochMilli())
    is LocalDay -> JsonPrimitive(value.toString())
    is IntRange -> json(listOf(value.first, value.last))
    is Iterable<*> -> JsonArray(value.map(::json))
    else -> throw AssertionError("no JSON for ${value::class}")
}

/** `NOT_SHIELDED` to `notShielded`, the way Swift names the cases that have no code in Kotlin. */
val Enum<*>.camelName: String
    get() = name.lowercase().replace(Regex("_([a-z])")) { it.groupValues[1].uppercase() }

/** What differs from [base]; a field that is gone becomes null. The twin of Swift's `J.changes`. */
private fun JsonElement.changesFrom(base: JsonElement): JsonElement {
    if (this !is JsonObject || base !is JsonObject) return this
    return JsonObject(filter { (key, value) -> base[key] != value } + (base.keys - keys).associateWith { JsonNull })
}

/** The first state in full, then only what changed, also inside `state`. The twin of Swift's `J.steps`. */
fun steps(all: List<JsonElement>): JsonArray = JsonArray(
    all.mapIndexed { index, step ->
        val before = all.getOrNull(index - 1) ?: return@mapIndexed step
        val changes = step.changesFrom(before)
        val state = (step as? JsonObject)?.get("state")
        val oldState = (before as? JsonObject)?.get("state")
        if (changes is JsonObject && state != null && oldState != null && state != oldState) {
            JsonObject(changes + ("state" to state.changesFrom(oldState)))
        } else {
            changes
        }
    },
)
