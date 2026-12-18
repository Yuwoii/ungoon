package ch.phish.ungoon.features.help

import ch.phish.ungoon.core.rules.ModuleKind
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** The copy in the app must be the reviewed iPhone file, byte for byte, until the file is bundled as an asset. */
class BundledHelplinesTest {
    private val iosFile = File("../../ios/App/Resources/helplines.json")

    @Test fun isTheSameAsTheIphoneFile() {
        assertTrue("run from the app module: ${iosFile.absoluteFile}", iosFile.exists())
        assertEquals(iosFile.readText(), BUNDLED_HELPLINES_JSON)
    }

    @Test fun loadsWithoutErrors() {
        assertNotNull(BundledHelplines.catalog.file)
    }

    @Test fun gamblingPutsSosSpielsuchtFirstAndOthers143() {
        assertEquals("sos-spielsucht", BundledHelplines.catalog.ordered(ModuleKind.GAMBLING).first().id)
        assertEquals("dargebotene-hand-143", BundledHelplines.catalog.ordered(null).first().id)
        assertEquals("dargebotene-hand-143", BundledHelplines.catalog.ordered(ModuleKind.SOCIAL).first().id)
    }

    @Test fun emergencyNumbersAreAlwaysThere() {
        val numbers = BundledHelplines.catalog.emergency.mapNotNull { it.phoneDisplay }
        assertTrue(numbers.toString(), "144" in numbers && "112" in numbers)
    }
}
