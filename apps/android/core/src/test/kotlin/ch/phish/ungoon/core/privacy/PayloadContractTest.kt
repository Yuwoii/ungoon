package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.assertUnreadable
import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.WeakeningReason
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * D3, PR-1: the payloads are the contract in `api/openapi.yaml`, so phone and server cannot drift apart. Twin of
 * Swift `PayloadPrivacyTests` / `PayloadContractTests`.
 */
class PayloadContractTest {
    private fun assertFits(keys: Set<String>, schemaName: String, name: String) {
        val schema = OpenApiSpec.schema(schemaName)
        assertEquals("$name: not in the spec", emptySet<String>(), keys - schema.properties)
        assertEquals("$name: missing", emptySet<String>(), schema.required - keys)
        assertEquals("$name: not on the list", emptySet<String>(), keys - OutboundPayloadKeys.allowlist)
    }

    /** Reads an example of the spec and writes it again: nothing may be lost or added. */
    private fun <T> assertSameAfterReading(serializer: KSerializer<T>, example: String, schemaName: String) {
        val again = WireJson.encode(serializer, WireJson.decode(serializer, example))
        val fields = Json.parseToJsonElement(again).jsonObject
        assertEquals(Json.parseToJsonElement(example), fields)
        assertFits(fields.keys, schemaName, example)
    }

    private fun <T> assertExamples(serializer: KSerializer<T>, schemaName: String, atLeast: Int) {
        val examples = OpenApiSpec.schema(schemaName).examples
        assertTrue("$schemaName has ${examples.size} examples", examples.size >= atLeast)
        for (example in examples) assertSameAfterReading(serializer, example, schemaName)
    }

    @Test
    fun specExamplesDecodeAndReEncodeExactly() {
        assertExamples(HeartbeatPayload.serializer(), "Heartbeat", atLeast = 2)
        val heartbeat = OpenApiSpec.schema("Heartbeat")
        // With and without the field Android leaves out.
        assertEquals(2, heartbeat.examples.groupBy { "\"web_blocker_state\"" in it }.size)
        assertFalse("web_blocker_state" in heartbeat.required)
        assertExamples(TamperEventPayload.serializer(), "TamperReport", atLeast = 3)
        assertTrue(OpenApiSpec.schema("TamperReport").examples.any { "\"web_blocker_off\"" in it })
        assertExamples(StreakCountPayload.serializer(), "StreakCountUpsert", atLeast = 1)
        // This schema holds both kinds of request.
        val (weakenings, unlocks) = OpenApiSpec.schema("UnlockRequestCreate").examples
            .partition { "\"request_kind\": \"weakening\"" in it }
        assertTrue(weakenings.isNotEmpty() && unlocks.isNotEmpty())
        for (example in weakenings) {
            assertSameAfterReading(WeakeningRequestPayload.serializer(), example, "UnlockRequestCreate")
        }
        for (example in unlocks) {
            assertSameAfterReading(UnlockRequestPayload.serializer(), example, "UnlockRequestCreate")
        }
    }

    /** Swift: `everySwiftPayloadFitsItsSchema`. */
    @Test
    fun everyKotlinPayloadFitsItsSchema() {
        for (sample in PayloadSamples.all()) {
            val schema = when (sample.payload) {
                is HeartbeatPayload -> "Heartbeat"
                is UnlockRequestPayload, is WeakeningRequestPayload -> "UnlockRequestCreate"
                is StreakCountPayload -> "StreakCountUpsert"
                is TamperEventPayload -> "TamperReport"
                else -> continue // module states: next test, the function reads the user from the session
            }
            assertFits(sample.fields.keys, schema, sample.name)
        }
    }

    /** An element of `publish_module_states` is `ModuleStateUpsert` without `user_id`. */
    @Test
    fun moduleStatesFitTheUpsertSchema() {
        val expected = OpenApiSpec.schema("ModuleStateUpsert").properties - "user_id"
        assertEquals(5, expected.size)
        val states = PayloadSamples.all().filter { it.payload is ModuleStatePayload }
        assertTrue(states.isNotEmpty())
        for (sample in states) assertEquals(sample.name, expected, sample.fields.keys)
    }

    @Test
    fun allowlistIsExactlyTheRequestProperties() {
        fun properties(vararg schemas: String) = schemas.flatMap { OpenApiSpec.schema(it).properties }.toSet()
        val main = properties(
            "Heartbeat", "UnlockRequestCreate", "TamperReport", "StreakCountUpsert", "ModuleStateUpsert",
        )
        // Control words carry no data about the user and stay out.
        val squads = properties(
            "SquadCheckIn", "SquadMemberAction", "SquadJoin", "SquadSetSharing", "SquadNoArgs",
        ) - setOf("action", "code", "share_streak", "share_struggling_signal")
        val stats = OpenApiSpec.inlineRequestProperties("/rest/v1/rpc/publish_squad_stats")
        assertEquals(setOf("p_current", "p_best", "p_as_of"), stats)
        assertEquals(main + squads + stats, OutboundPayloadKeys.allowlist)
    }

    @Test
    fun enumValuesMatchTheSpec() {
        fun assertEnum(schema: String, entries: List<Coded>, last: String = "") {
            // `on` and `off` are quoted in the spec because YAML could read them as true and false.
            val text = OpenApiSpec.schema(schema).text.replace("'", "")
            val expected = "enum: [${entries.joinToString(", ") { it.code }}$last]"
            assertTrue("$schema: $expected", expected in text)
        }
        assertEnum("TamperReport", TamperEventKind.entries)
        assertEnum("UnlockRequestCreate", UnlockPresetReason.entries, last = ", null")
        assertEnum("WeakenChange", WeakeningReason.entries)
        assertEnum("WebBlockerState", WireWebBlockerState.entries)
        assertTrue("#/components/schemas/WebBlockerState" in OpenApiSpec.schema("Heartbeat").text)
        assertEnum("Heartbeat", WirePlatform.entries)
        assertEnum("AuthStatus", WireAuthStatus.entries)
        assertEnum("ModuleKind", ModuleKind.entries)
        assertEnum("Level", Level.entries)
    }

    @Test
    fun invalidExamplesAreRejectedOnDecode() {
        val porn = """"module_kind":"porn""""
        val remove = """"weaken_change":"remove_targets""""
        val lower = """"weaken_change":"lower_level""""
        val bad = listOf(
            """"kind":"module_weakened",$porn,$lower,"level_from":"commit","level_to":"lockdown"""",
            """"kind":"module_weakened",$porn,$remove,"level_from":"lockdown","level_to":"commit"""",
            """"kind":"weakening_started",$porn,$remove""",
            """"kind":"weakening_cancelled",$remove""",
            """"kind":"weakening_cancelled","module_slot":1,$remove""",
            """"kind":"level_weakened"""",
            """"kind":"auth_revoked",$porn""",
            """"kind":"selfcheck_mismatch"""",
            """"kind":"web_blocker_off",$porn""",
            """"kind":"web_blocker_off","weaken_change":"web_filter_off"""",
            """"kind":"web_blocker_off","mismatch_count":2""",
            """"kind":"web_blocker_on"""",
        )
        fun report(fields: String) = """{"detected_at":"2026-12-03T09:00:00Z",$fields}"""
        fun read(text: String) = WireJson.decode(TamperEventPayload.serializer(), text)
        for (fields in bad) assertUnreadable(report(fields), ::read)
        // The same shape with correct fields is fine, so the cases above fail for the right reason.
        val good = read(report(""""kind":"module_weakened",$porn,$remove"""))
        assertEquals(WeakeningReason.REMOVE_TARGETS, good.weakenChange)
        assertUnreadable("""{$porn,"module_slot":2,"level":"lockdown","requested_minutes":15}""") {
            WireJson.decode(UnlockRequestPayload.serializer(), it)
        }
    }
}
