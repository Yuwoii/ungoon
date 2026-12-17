package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.core.rules.WebFilterSetting
import ch.phish.ungoon.core.value
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import java.lang.reflect.Modifier
import java.util.UUID

/** One payload as it would leave the phone. */
class Sample<T : Any>(val name: String, private val serializer: KSerializer<T>, val payload: T) {
    val json: String = WireJson.encode(serializer, payload)
    val fields: JsonObject = Json.parseToJsonElement(json).jsonObject

    /** Read back and written again. */
    fun again(): String = WireJson.encode(serializer, WireJson.decode(serializer, json))
}

/** Every kind of payload, with a Custom module whose label and site would give themselves away ("reddit"). */
object PayloadSamples {
    val device: UUID = UUID.fromString("0B7C1E1A-3F7D-4C2E-9A51-6F2D8E4B1C90")
    val user: UUID = UUID.fromString("5D0F7A52-8A3E-4F0E-B7A4-2A9C3E1D6B11")

    private val custom = TS.module(ModuleSlot.CUSTOM_2, targets = TS.targets(apps = 12, categories = 2, web = 3))
        .copy(customLabel = "Reddit", webFilter = WebFilterSetting(customDomains = setOf("reddit.com")))
    private val modules =
        listOf(TS.module(ModuleSlot.SOCIAL), TS.module(ModuleSlot.GAMING), TS.module(ModuleSlot.PORN), custom)

    fun heartbeat(
        enabled: LevelCounts,
        appVersion: String = "1.0.3",
        expected: Int = 4,
        applied: Int = 3,
        state: WireWebBlockerState? = null,
    ) = HeartbeatPayload.make(
        device, TS.now, WireAuthStatus.APPROVED, expected, applied, enabled, appVersion, state,
    )

    fun heartbeat(name: String, payload: HeartbeatPayload) = Sample(name, HeartbeatPayload.serializer(), payload)

    fun tamper(name: String, payload: TamperEventPayload) = Sample(name, TamperEventPayload.serializer(), payload)

    fun moduleStates(modules: List<Module>) = ModuleStatePayload.list(modules, TS.now)
        .mapIndexed { index, state -> Sample("module-state-$index", ModuleStatePayload.serializer(), state) }

    fun all(): List<Sample<*>> {
        val enabled = LevelCounts.enabled(modules)
        val tomorrow = TS.now + 24.hours
        val unlock = UnlockRequestPayload.serializer()
        val locked = TS.module(ModuleSlot.PORN, lock = TS.lock(days = 7))
        return listOf(
            heartbeat("heartbeat", heartbeat(enabled).value),
            heartbeat(
                "heartbeat-web-blocker",
                heartbeat(enabled, "1.0.5 (5)", state = WireWebBlockerState.OFF).value,
            ),
            Sample(
                "unlock", unlock,
                UnlockRequestPayload.make(ModuleSlot.CUSTOM_2, Level.LOCKDOWN, 15, UnlockPresetReason.WORK).value,
            ),
            Sample(
                "unlock-no-reason", unlock,
                UnlockRequestPayload.make(ModuleSlot.PORN, Level.LOCKDOWN, 60, reason = null).value,
            ),
            Sample(
                "weakening-request", WeakeningRequestPayload.serializer(),
                WeakeningRequestPayload.make(
                    ModuleSlot.CUSTOM_2, Level.LOCKDOWN, WeakeningReason.LOWER_LEVEL, Level.COMMIT,
                    UnlockPresetReason.WORK,
                ).value,
            ),
            Sample(
                "streak", StreakCountPayload.serializer(),
                StreakCountPayload.make(user, ModuleSlot.CUSTOM_2, StreakSummary(4, 9), day(2026, 12, 3)).value,
            ),
            tamper(
                "tamper",
                TamperEventPayload.weakening(
                    TamperEventKind.MODULE_WEAKENED, WeakeningReason.LOWER_LEVEL, ModuleSlot.GAMBLING, TS.now,
                    LevelDrop(Level.LOCKDOWN, Level.COMMIT),
                ).value,
            ),
            tamper(
                "tamper-started",
                TamperEventPayload.weakening(
                    TamperEventKind.WEAKENING_STARTED, WeakeningReason.REMOVE_CUSTOM_DOMAIN, ModuleSlot.CUSTOM_2,
                    TS.now, effectiveAt = tomorrow,
                ).value,
            ),
            tamper("tamper-revoked", TamperEventPayload.authRevoked(TS.now)),
            tamper("tamper-selfcheck", TamperEventPayload.selfcheckMismatch(2, TS.now).value),
            tamper("tamper-web-blocker-off", TamperEventPayload.webBlockerOff(TS.now)),
        ) + moduleStates(listOf(locked) + modules)
    }
}

fun JsonElement.keys(): List<String> = when (this) {
    is JsonObject -> keys.toList() + values.flatMap { it.keys() }
    is JsonArray -> flatMap { it.keys() }
    else -> emptyList()
}

fun JsonElement.texts(): List<String> = when (this) {
    is JsonObject -> values.flatMap { it.texts() }
    is JsonArray -> flatMap { it.texts() }
    is JsonPrimitive -> if (isString) listOf(content) else emptyList()
}

fun words(key: String): Set<String> = key.lowercase().split("_").toSet()

/** The types of a payload's fields, so a new field of a risky type (bytes, a map, a list) is noticed. */
fun fieldTypes(payload: Any): Map<String, Class<*>> = payload.javaClass.declaredFields
    .filterNot { Modifier.isStatic(it.modifiers) }
    .associate { it.name to it.type }
