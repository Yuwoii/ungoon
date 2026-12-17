package ch.phish.ungoon.core.help

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.value
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** Twin of Swift's `HelplineCatalogTests`, on the very file the iPhone app ships. */
class HelplineCatalogTest {
    private val bundled = File(checkNotNull(System.getProperty("ungoon.repo")), "apps/ios/App/Resources/helplines.json")
        .readText()
    private val root = Json.parseToJsonElement(bundled).jsonObject
    private val file = HelplineFile.decode(bundled).value

    private fun json(text: String): JsonElement = Json.parseToJsonElement(text)

    private fun edited(vararg fields: Pair<String, JsonElement?>): String = root.with(*fields).toString()

    private fun JsonObject.with(vararg fields: Pair<String, JsonElement?>) = JsonObject(
        (this - fields.map { it.first }.toSet()) + fields.mapNotNull { (key, value) -> value?.let { key to it } },
    )

    private fun editedLine(index: Int, vararg fields: Pair<String, String>): String {
        val lines = root.getValue("helplines").jsonArray.toMutableList()
        lines[index] = lines[index].jsonObject.with(*fields.map { it.first to json(it.second) }.toTypedArray())
        return edited("helplines" to JsonArray(lines))
    }

    private fun assertRefused(error: HelplineError, text: String) =
        assertEquals(error, HelplineFile.decode(text).errorOrNull)

    @Test
    fun decodesTheBundledFile() {
        assertEquals(2, file.version)
        assertEquals("2026-12-05", file.checked)
        assertEquals(
            listOf("sos-spielsucht", "dargebotene-hand-143", "pro-juventute-147", "safezone"),
            file.helplines.map { it.id },
        )
        val sos = file.helplines.first()
        assertEquals("0800 040 080", sos.first(HelplineChannel.Kind.PHONE)?.phoneDisplay)
        assertEquals("tel:0800040080", sos.first(HelplineChannel.Kind.PHONE)?.link)
        assertTrue(sos.free && sos.anonymous)
        assertEquals(
            listOf("sos-spielsucht.ch", "sos-jeu.ch"),
            sos.channels(HelplineChannel.Kind.WEB).map { it.displayHost },
        )
    }

    @Test
    fun line143IsNotFreeAndHasTheEnglishLine() {
        val line = file.helplines[1]
        assertFalse(line.free)
        assertTrue(line.anonymous)
        assertEquals("tel:143", line.first(HelplineChannel.Kind.PHONE)?.link)
        val english = line.channels(HelplineChannel.Kind.PHONE).last()
        assertEquals("0800143000", english.phone)
        assertEquals(listOf("en"), english.languages)
        assertEquals("6–11 pm", english.hours?.resolved("en"))
        assertEquals("143.ch", line.first(HelplineChannel.Kind.CHAT)?.displayHost)
        assertTrue(line.first(HelplineChannel.Kind.MAIL)?.link.orEmpty().startsWith("https://"))
    }

    @Test
    fun line147IsForYoungPeople() {
        val line = file.helplines[2]
        assertEquals("For young people", line.audienceNote?.resolved("en"))
        assertEquals("Für junge Menschen", line.audienceNote?.resolved("de-CH"))
        assertEquals("https://wa.me/41800147000", line.first(HelplineChannel.Kind.WHATSAPP)?.link)
        assertEquals("mailto:beratung@147.ch", line.first(HelplineChannel.Kind.MAIL)?.link)
        assertNull(line.first(HelplineChannel.Kind.MAIL)?.displayHost)
        assertEquals("Reply within 3 working days", file.helplines.last().hours.resolved("en"))
        assertEquals(listOf(HelplineChannel.Kind.WEB), file.helplines.last().channels.map { it.kind })
    }

    @Test
    fun emergencyAlwaysShows() {
        assertEquals(listOf("144", "112"), file.emergencyChannels.map { it.phone })
        assertEquals(HelplineEmergency.fallback, file.emergency)
        for (text in listOf(null, "", "not json", edited("version" to JsonPrimitive(9)), edited("helplines" to null))) {
            val catalog = HelplineCatalog.load(text)
            assertNull(catalog.file)
            assertTrue(catalog.ordered(ModuleKind.GAMBLING).isEmpty())
            assertEquals(listOf("144", "112"), catalog.emergency.map { it.phone })
        }
        assertEquals(4, HelplineCatalog.load(bundled).ordered(null).size)
    }

    @Test
    fun everyLineIsInEnglishAndGermanAndListedEverywhere() {
        for (line in file.helplines) {
            assertTrue(line.id, line.purpose.isComplete && line.hours.isComplete)
            assertFalse(line.purpose.resolved("de") == line.purpose.resolved("en"))
            // Swiss spelling.
            assertFalse('\u00DF' in line.purpose.resolved("de"))
        }
        for (kind in ModuleKind.entries) {
            assertEquals(file.helplines.toSet(), file.ordered(kind).toSet())
        }
    }

    @Test
    fun gamblingPutsItsOwnLineFirstAndEverythingElse143() {
        val sos = listOf("sos-spielsucht", "dargebotene-hand-143", "pro-juventute-147", "safezone")
        val hand = listOf("dargebotene-hand-143", "sos-spielsucht", "pro-juventute-147", "safezone")
        for (kind in ModuleKind.entries + null) {
            assertEquals(if (kind == ModuleKind.GAMBLING) sos else hand, file.ordered(kind).map { it.id })
        }
    }

    @Test
    fun lineNotListedForAModuleIsLeftOut() {
        val edited = HelplineFile.decode(editedLine(3, "modules" to """["gambling"]""")).value
        assertFalse("safezone" in edited.ordered(ModuleKind.PORN).map { it.id })
        assertTrue("safezone" in edited.ordered(ModuleKind.GAMBLING).map { it.id })
        assertTrue("safezone" in edited.ordered(null).map { it.id })
    }

    @Test
    fun refusesOtherVersions() {
        assertRefused(HelplineError.UnsupportedVersion(1), """{"version":1,"helplines":[{"id":"x"}]}""")
        assertRefused(HelplineError.UnsupportedVersion(3), edited("version" to JsonPrimitive(3)))
    }

    @Test
    fun refusesLinksThatAreNotHttps() {
        for (bad in listOf("http://www.sos-spielsucht.ch/", "javascript:alert(1)", "tel:0800040080", "https://")) {
            assertRefused(
                HelplineError.Link("sos-spielsucht"),
                editedLine(0, "channels" to """[{"kind":"web","url":"$bad"}]"""),
            )
        }
        assertRefused(
            HelplineError.Link("pro-juventute-147"),
            editedLine(2, "channels" to """[{"kind":"whatsapp","url":"whatsapp://send?phone=41800147000"}]"""),
        )
        assertRefused(
            HelplineError.Link("dargebotene-hand-143"),
            editedLine(1, "channels" to """[{"kind":"mail","url":"http://www.143.ch/"}]"""),
        )
    }

    @Test
    fun refusesNumbersThatCannotBeDialledAndBadMail() {
        val numbers = listOf(
            "0800 040 080" to "0800 040 080", "0800CALL" to "0800CALL", "08" to "08",
            "0800040080" to "0800 040 081", "1234567890123456" to "1234567890123456",
        )
        for ((phone, display) in numbers) {
            val channel = """[{"kind":"phone","phone":"$phone","phoneDisplay":"$display"}]"""
            assertRefused(HelplineError.Phone("sos-spielsucht"), editedLine(0, "channels" to channel))
        }
        for (address in listOf("beratung147.ch", "a@b", "a b@147.ch", "a@@147.ch", "a@147.ch?cc=x", "a@.ch", "a@b.")) {
            assertRefused(
                HelplineError.Mail("pro-juventute-147"),
                editedLine(2, "channels" to """[{"kind":"mail","address":"$address"}]"""),
            )
        }
    }

    @Test
    fun refusesMissingParts() {
        val id = "sos-spielsucht"
        assertRefused(HelplineError.NoChannel(id), editedLine(0, "channels" to "[]"))
        assertRefused(HelplineError.DuplicateId(id), editedLine(1, "id" to "\"$id\""))
        assertRefused(HelplineError.MissingText(id), editedLine(0, "purpose" to """{"en":"Gambling"}"""))
        assertRefused(HelplineError.MissingText(id), editedLine(0, "purpose" to """{"en":"Gambling","de":" "}"""))
        assertRefused(HelplineError.EmptyName(id), editedLine(0, "name" to "\"  \""))
        assertRefused(HelplineError.NoModules(id), editedLine(0, "modules" to "[]"))
        assertRefused(HelplineError.NoLanguages(id), editedLine(0, "languages" to "[]"))
        assertRefused(HelplineError.NoLanguages(id), editedLine(0, "languages" to """["German"]"""))
        assertRefused(HelplineError.NoHelplines, edited("helplines" to json("[]")))
        assertRefused(HelplineError.CheckedDate("5.12.2026"), edited("checked" to JsonPrimitive("5.12.2026")))
        assertRefused(HelplineError.CheckedDate("2026-02-30"), edited("checked" to JsonPrimitive("2026-02-30")))
    }

    @Test
    fun refusesAMissingEmergency() {
        assertRefused(HelplineError.MissingEmergency, edited("emergency" to null))
        val bad = listOf("", """{"kind":"web","url":"https://www.ch.ch/"}""",
            """{"kind":"phone","phone":"144","phoneDisplay":"144"}""")
        bad.forEach { assertRefused(HelplineError.Emergency, edited("emergency" to json("""{"channels":[$it]}"""))) }
    }

    @Test
    fun everyContextNeedsExactlyOneFirstLine() {
        val gambling = HelplineError.Primary(HelplineContext(ModuleKind.GAMBLING))
        assertRefused(gambling, editedLine(0, "primaryFor" to "[]"))
        assertRefused(
            HelplineError.Primary(HelplineContext.home),
            editedLine(0, "primaryFor" to """["gambling","home"]"""),
        )
        assertRefused(gambling, editedLine(0, "modules" to """["social"]"""))
        assertRefused(HelplineError.Unreadable, editedLine(0, "primaryFor" to """["casino"]"""))
    }

    @Test
    fun checkedDateAgesInWholeDays() {
        assertEquals(0L, file.daysSinceChecked(TS.date(2026, 12, 5, 23), TS.cal))
        assertEquals(90L, file.daysSinceChecked(TS.date(2027, 3, 5, 9), TS.cal))
        assertFalse(file.isStale(TS.date(2027, 3, 5, 9), TS.cal))
        assertTrue(file.isStale(TS.date(2027, 3, 6, 9), TS.cal))
        assertTrue(file.copy(checked = "soon").isStale(TS.now, TS.cal))
    }

    @Test
    fun localizedTextFallsBackToEnglish() {
        val text = LocalizedText(mapOf("en" to "Ambulance", "de" to "Sanität"))
        assertEquals("Sanität", text.resolved("de_CH"))
        assertEquals("Ambulance", text.resolved("fr"))
        assertEquals("Ambulance", text.resolved(null))
        assertTrue(text.isComplete)
        assertFalse(LocalizedText(mapOf("en" to "Ambulance")).isComplete)
    }
}
