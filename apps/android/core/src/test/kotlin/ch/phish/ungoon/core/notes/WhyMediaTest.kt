package ch.phish.ungoon.core.notes

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertUnreadable
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.SnapshotJson
import ch.phish.ungoon.core.rules.lenientList
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID

/** Twin of Swift's `WhyMediaTests`. */
class WhyMediaTest {
    private val family = "👨‍👩‍👧"

    private fun scope(slot: ModuleSlot) = WhyMediaScope(slot)

    private fun ref(
        scope: WhyMediaScope = WhyMediaScope.general,
        kind: WhyMediaKind = WhyMediaKind.PHOTO,
        duration: Double? = null,
        caption: String? = null,
    ) = WhyMediaRef(kind, scope, TS.now, durationSeconds = duration, caption = caption)

    private fun refs(count: Int, scope: WhyMediaScope) = List(count) { ref(scope) }

    @Test
    fun limitsAreSixGeneralAndThreePerModule() {
        assertEquals(6, WhyMediaRules.limit(WhyMediaScope.general))
        ModuleSlot.entries.forEach { assertEquals(3, WhyMediaRules.limit(scope(it))) }
        assertTrue(WhyMediaRules.canAdd(WhyMediaScope.general, refs(5, WhyMediaScope.general)))
        assertFalse(WhyMediaRules.canAdd(WhyMediaScope.general, refs(6, WhyMediaScope.general)))
        val porn = scope(ModuleSlot.PORN)
        assertTrue(WhyMediaRules.canAdd(porn, refs(2, porn)))
        assertFalse(WhyMediaRules.canAdd(porn, refs(3, porn)))
    }

    @Test
    fun limitsAreCountedPerScope() {
        val existing = refs(6, WhyMediaScope.general) + refs(3, scope(ModuleSlot.SOCIAL)) +
            refs(1, scope(ModuleSlot.GAMING))
        assertFalse(WhyMediaRules.canAdd(scope(ModuleSlot.SOCIAL), existing))
        assertEquals(2, WhyMediaRules.remaining(scope(ModuleSlot.GAMING), existing))
        assertEquals(3, WhyMediaRules.remaining(scope(ModuleSlot.CUSTOM_1), existing))
        assertEquals(0, WhyMediaRules.remaining(WhyMediaScope.general, refs(9, WhyMediaScope.general)))
    }

    @Test
    fun videoLengths() {
        listOf(1.0, 30.0, 59.99, 60.0, 60.04, 60.49).forEach { assertNull("$it", WhyMediaRules.validateVideo(it)) }
        listOf(60.5, 61.0, 90.0, 3600.0)
            .forEach { assertEquals("$it", WhyMediaRejection.TOO_LONG, WhyMediaRules.validateVideo(it)) }
        listOf(0.0, -1.0, Double.NaN, Double.POSITIVE_INFINITY)
            .forEach { assertEquals("$it", WhyMediaRejection.UNSUPPORTED, WhyMediaRules.validateVideo(it)) }
        assertEquals(12.0, ref(kind = WhyMediaKind.VIDEO, duration = 12.0).durationSeconds)
        assertNull(ref(kind = WhyMediaKind.PHOTO, duration = 12.0).durationSeconds)
    }

    @Test
    fun numbersAreTheSameAsOnIphone() {
        assertEquals(60.0, WhyMediaRules.MAX_VIDEO_SECONDS, 0.0)
        assertEquals(120, WhyMediaRules.CAPTION_LIMIT)
        assertEquals(2048, WhyMediaRules.MAX_STILL_PIXELS)
        assertEquals(1280, WhyMediaRules.MAX_VIDEO_PIXELS)
    }

    @Test
    fun captionIsCutTo120Characters() {
        assertEquals("ä".repeat(120), WhyMediaRules.clampCaption("ä".repeat(200)))
        // Characters as a person counts them: a family emoji is one.
        assertEquals(family.repeat(120), WhyMediaRules.clampCaption(family.repeat(130)))
        assertEquals("Mila am See", WhyMediaRules.clampCaption("  Mila am See \n"))
        assertNull(WhyMediaRules.clampCaption("   \n "))
        assertNull(WhyMediaRules.clampCaption(null))
        assertEquals("a".repeat(120), WhyMediaRules.clampCaption("a".repeat(120)))
        assertEquals(120, ref(caption = "b".repeat(121)).caption?.length)
        assertEquals(120, ref().withCaption("b".repeat(121)).caption?.length)
        assertNull(ref(caption = "x").withCaption("  ").caption)
    }

    @Test
    fun storedCaptionThatIsTooLongIsCutOnReading() {
        val stored = SnapshotJson.encodeToJsonElement(WhyMediaRef.serializer(), ref()).jsonObject
        val long = JsonObject(stored + ("caption" to JsonPrimitive("ä".repeat(200))))
        assertEquals(120, SnapshotJson.decodeFromJsonElement(WhyMediaRef.serializer(), long).caption?.length)
    }

    @Test
    fun sweepDropsRefsWithoutFilesAndDuplicates() {
        val a = ref()
        val b = ref(scope(ModuleSlot.GAMBLING), WhyMediaKind.VIDEO, 20.0)
        val c = ref(scope(ModuleSlot.SOCIAL))
        val copy = WhyMediaRef(a.kind, scope(ModuleSlot.PORN), TS.now, a.id)
        val orphan = UUID.randomUUID()
        val result = WhyMediaRules.sweep(listOf(a, b, c, copy), setOf(a.id, c.id, orphan))
        assertEquals(listOf(a, c), result.kept)
        assertEquals(listOf(b, copy), result.dropped)
        assertEquals(setOf(orphan), result.orphanFileIds)
        assertTrue(result.changedReferences)
        assertFalse(WhyMediaRules.sweep(listOf(a, c), setOf(a.id, c.id)).changedReferences)
        assertEquals(setOf(orphan), WhyMediaRules.sweep(emptyList(), setOf(orphan)).orphanFileIds)
    }

    @Test
    fun refStoresNoPathAndPrintsNoCaption() {
        val ref = ref(scope(ModuleSlot.CUSTOM_2), WhyMediaKind.VIDEO, 42.0, "Lea")
        val stored = SnapshotJson.encodeToJsonElement(WhyMediaRef.serializer(), ref).jsonObject
        assertEquals(setOf("id", "kind", "scope", "createdAt", "durationSeconds", "caption"), stored.keys)
        assertEquals(JsonPrimitive("custom_2"), stored["scope"])
        assertEquals(ref, SnapshotJson.decodeFromJsonElement(WhyMediaRef.serializer(), stored))
        assertFalse("Lea" in ref.toString())
    }

    @Test
    fun scopeIsOneWord() {
        for (scope in ModuleSlot.entries.map(::WhyMediaScope) + WhyMediaScope.general) {
            val text = SnapshotJson.encodeToString(scope)
            assertEquals(scope, SnapshotJson.decodeFromString<WhyMediaScope>(text))
        }
        assertEquals("\"general\"", SnapshotJson.encodeToString(WhyMediaScope.general))
        assertUnreadable("\"custom_9\"") { SnapshotJson.decodeFromString<WhyMediaScope>(it) }
        // In a stored list only that entry is lost.
        val list = lenientList(WhyMediaRef.serializer())
        val text = SnapshotJson.encodeToString(list, listOf(ref(), ref(scope(ModuleSlot.PORN))))
        assertEquals(1, SnapshotJson.decodeFromString(list, text.replace("\"porn\"", "\"crypto\"")).size)
    }
}
