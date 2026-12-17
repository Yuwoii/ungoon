package ch.phish.ungoon.core

import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.vectors.Vectors
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.xml.sax.Attributes
import org.xml.sax.helpers.DefaultHandler
import java.io.DataInputStream
import java.io.File
import javax.xml.parsers.SAXParserFactory

/**
 * `:core` is a plain JVM module, so Android's lint never checks it and the tests run on a newer Java than old phones
 * have. This reads the compiled classes and looks up every `java.*` member in the SDK's own list of versions.
 */
class ApiLevelTest {
    private data class Member(val owner: String, val name: String)

    private class ApiClass(val since: Int) {
        val parents = mutableListOf<String>()
        val members = mutableMapOf<String, Int>()
    }

    private val sdk = File(System.getenv("ANDROID_HOME") ?: throw AssertionError("ANDROID_HOME is not set"))

    private val minSdk = Vectors.repo.resolve("apps/android/gradle/libs.versions.toml").readText()
        .let { checkNotNull(Regex("minSdk = \"(\\d+)\"").find(it)) }.groupValues[1].toInt()

    private val api: Map<String, ApiClass> by lazy {
        // Also skips folders such as android-36-ext19, which hold an extension of a version that is there anyway.
        val versions = sdk.resolve("platforms").listFiles().orEmpty()
            .mapNotNull { dir -> dir.name.removePrefix("android-").toDoubleOrNull()?.let { it to dir.resolve("data/api-versions.xml") } }
            .filter { it.second.exists() }.maxBy { it.first }.second
        val classes = mutableMapOf<String, ApiClass>()
        SAXParserFactory.newInstance().newSAXParser().parse(versions, object : DefaultHandler() {
            private var current = ApiClass(1)

            override fun startElement(uri: String, local: String, tag: String, attributes: Attributes) {
                val name = attributes.getValue("name") ?: return
                val since = attributes.getValue("since")?.substringBefore('.')?.toInt()
                when (tag) {
                    "class" -> current = ApiClass(since ?: 1).also { classes[name] = it }
                    "extends", "implements" -> current.parents += name
                    "method", "field" -> current.members[name] = since ?: current.since
                }
            }
        })
        classes
    }

    /** The version that brought this member, inherited ones included; null = Android does not have it. */
    private fun since(owner: String, name: String): Int? {
        val type = api[owner] ?: return null
        val own = type.members[name]?.let { maxOf(it, type.since) }
        return (listOfNotNull(own) + type.parents.mapNotNull { since(it, name) }).minOrNull()
    }

    /** What a class file refers to: its constant pool names every class, method and field it uses. */
    private fun references(file: File): Set<Member> = DataInputStream(file.inputStream().buffered()).use { input ->
        check(input.readInt() == 0xCAFEBABE.toInt())
        input.skipBytes(4)
        val size = input.readUnsignedShort()
        val text = arrayOfNulls<String>(size)
        val first = IntArray(size)
        val second = IntArray(size)
        val uses = mutableListOf<Int>()
        var index = 1
        while (index < size) {
            when (val tag = input.readUnsignedByte()) {
                1 -> text[index] = input.readUTF()
                3, 4 -> input.skipBytes(4)
                5, 6 -> {
                    input.skipBytes(8)
                    index++
                }
                7, 8, 16, 19, 20 -> first[index] = input.readUnsignedShort()
                9, 10, 11, 12, 17, 18 -> {
                    first[index] = input.readUnsignedShort()
                    second[index] = input.readUnsignedShort()
                    if (tag in 9..11) uses += index
                }
                15 -> input.skipBytes(3)
                else -> error("constant $tag in ${file.name}")
            }
            index++
        }
        uses.mapTo(mutableSetOf()) {
            val name = checkNotNull(text[first[second[it]]])
            val type = checkNotNull(text[second[second[it]]])
            Member(checkNotNull(text[first[first[it]]]), if (type.startsWith("(")) name + type else name)
        }
    }

    private fun newerThanMinSdk(classes: List<File>): List<String> = classes.flatMap(::references).toSet()
        .filter { (it.owner.startsWith("java/") || it.owner.startsWith("javax/")) && it.owner !in replacedByD8 }
        .mapNotNull { use ->
            val since = since(use.owner, use.name)
            "${use.owner}.${use.name}: ${since ?: "not on Android"}".takeIf { since == null || since > minSdk }
        }.sorted()

    @Test
    fun everyJavaCallExistsOnTheOldestSupportedAndroid() {
        val core = File(ClockReading::class.java.protectionDomain.codeSource.location.toURI())
        val classes = core.walk().filter { it.extension == "class" }.toList()
        assertTrue("$core", classes.size > 100)
        assertEquals(emptyList<String>(), newerThanMinSdk(classes))
    }

    /** The check itself must be able to fail. */
    @Test
    fun theListKnowsANewerMethod() {
        assertEquals(31, since("java/time/Duration", "dividedBy(Ljava/time/Duration;)J"))
        assertEquals(26, since("java/time/Duration", "dividedBy(J)Ljava/time/Duration;"))
        assertEquals(1, since("java/util/ArrayList", "hashCode()I"))
    }

    private companion object {
        /** The compiler's own helpers; D8 turns them into plain code. */
        val replacedByD8 = setOf("java/lang/invoke/LambdaMetafactory", "java/lang/invoke/StringConcatFactory")
    }
}
