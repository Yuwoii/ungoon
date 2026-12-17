package ch.phish.ungoon.data

import ch.phish.ungoon.core.privacy.OutboundPayloadKeys
import ch.phish.ungoon.core.privacy.SquadPayloadKeys
import ch.phish.ungoon.data.wire.ControlBodies
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** PR-1: what this module can send, compared with the contract of the backend. */
class ContractTest {
    @Test
    fun `every key this module builds itself is in the contract`() {
        val contract = Fixture.contract
        ControlBodies.keys.forEach { key ->
            assertTrue(key, Regex("""\b$key\b""").containsMatchIn(contract))
        }
    }

    @Test
    fun `no key could carry an app, an icon or a site`() {
        val all = ControlBodies.keys + ControlBodies.signInKeys + OutboundPayloadKeys.allowlist +
            SquadPayloadKeys.allowlist
        val forbidden = listOf("package", "bundle", "label", "icon", "domain", "url", "site", "app_name", "host")
        all.forEach { key -> assertTrue(key, forbidden.none { key.contains(it) }) }
    }

    @Test
    fun `the 15 recorded answers are all used`() {
        assertEquals(15, Fixture.names.size)
        val tests = File("src/test/kotlin").walk().filter { it.extension == "kt" }.joinToString("\n") { it.readText() }
        assertEquals(emptyList<String>(), Fixture.names.filterNot { tests.contains("\"$it\"") })
    }
}
