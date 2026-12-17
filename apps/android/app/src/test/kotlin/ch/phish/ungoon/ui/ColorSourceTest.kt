package ch.phish.ungoon.ui

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Screens take colours from the theme only; that is what makes the contrast test in :core cover them. */
class ColorSourceTest {
    @Test fun noColourIsWrittenIntoAScreen() {
        val files = File("src/main/kotlin").walk().filter { it.extension == "kt" && it.name != "Color.kt" }.toList()
        assertTrue(files.size > 10)
        val literal = Regex("""Color\((0x|red|\d)|Color\.(?!Transparent|Unspecified)[A-Z]\w+|\.copy\(alpha|colorResource""")
        val found = files.flatMap { file -> literal.findAll(file.readText()).map { "${file.name}: ${it.value}" } }
        assertEquals(emptyList<String>(), found)
    }
}
