package ch.phish.ungoon.blocking

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/** `:blocking` cannot reach the texts of `:app`, so it has its own copy of a few. They must not drift apart. */
class EngineResourcesTest {
    private fun strings(path: String): Map<String, String> {
        val document = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File(path))
        val nodes = document.getElementsByTagName("string")
        return (0 until nodes.length).associate {
            nodes.item(it).attributes.getNamedItem("name").nodeValue to nodes.item(it).textContent
        }
    }

    @Test
    fun `texts are the same as in the app, in both languages`() {
        for (folder in listOf("values", "values-de")) {
            val ours = strings("src/main/res/$folder/strings_blocking.xml")
            val app = strings("../app/src/main/res/$folder/strings_android.xml")
            val shared = ours.filterKeys { it.startsWith("android_") }
            assertEquals(shared, app.filterKeys { it in shared })
            assertFalse(ours.values.any { "ß" in it })
        }
        assertEquals(
            strings("src/main/res/values/strings_blocking.xml").keys,
            strings("src/main/res/values-de/strings_blocking.xml").keys,
        )
    }

    @Test
    fun `the status icon is the app's`() {
        val name = "src/main/res/drawable/ic_notification.xml"
        assertEquals(File("../app/$name").readText(), File(name).readText())
    }
}
