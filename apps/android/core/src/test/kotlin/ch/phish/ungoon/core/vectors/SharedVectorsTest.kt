package ch.phish.ungoon.core.vectors

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.Parameterized
import java.io.File

object Vectors {
    val repo = File(System.getProperty("ungoon.repo") ?: throw AssertionError("ungoon.repo is not set"))
    val directory: File = repo.resolve("testvectors")

    val answers: Map<String, (In) -> JsonElement> = mapOf(
        "unlock" to ::answerUnlock,
        "gate" to ::answerGate,
        "pending" to ::answerPending,
        "cooldown" to ::answerCooldown,
        "time" to ::answerTime,
        "runtime" to ::answerRuntime,
        "lock" to ::answerLock,
        "days" to ::answerDays,
        "requests" to ::answerRequests,
        "phase" to ::answerPhase,
        "streaks" to ::answerStreaks,
        "squad-week" to ::answerSquadWeek,
        "squad-rules" to ::answerSquadRules,
        "squad-streak" to ::answerSquadStreak,
        "invite" to ::answerInvite,
        "payloads" to ::answerPayload,
        "consent" to ::answerConsent,
        "helplines" to ::answerHelplines,
        "text" to ::answerText,
        "constants" to ::answerConstants,
    )

    fun read(name: String): JsonObject = Json.parseToJsonElement(directory.resolve("$name.json").readText()).jsonObject

    val JsonElement?.text: String get() = this!!.jsonPrimitive.content
}

/**
 * The same cases as Swift's `SharedVectorTests`, with the answers Swift gave (`testvectors/`, see
 * `VectorHarnessTests.swift` for the format). A difference means the two apps would treat someone differently: look
 * up the rule, then fix the side that is wrong. Never change a file by hand.
 */
@RunWith(Parameterized::class)
class SharedVectorsTest(private val area: String) {
    @Test
    fun `Kotlin gives the answers Swift gave`() {
        val file = Vectors.read(area)
        assertEquals(setOf("area", "seed", "cases"), file.keys)
        assertEquals(area, with(Vectors) { file["area"].text })
        val cases = file.getValue("cases").jsonArray.map { it.jsonObject }
        val names = cases.map { with(Vectors) { it["name"].text } }
        assertEquals("names are unique", names.size, names.toSet().size)
        assertEquals("cases in index.json", Vectors.read("index")[area]?.jsonPrimitive?.int, cases.size)

        val problems = cases.mapNotNull { case ->
            problem(case)?.let { "${case["name"]}: $it\n  in: ${case["in"]}" }
        }
        assertTrue(
            "$area: ${problems.size} of ${cases.size} cases differ\n" + problems.take(10).joinToString("\n"),
            problems.isEmpty(),
        )
    }

    private fun problem(case: JsonObject): String? {
        if (!setOf("name", "in", "out", "android", "note").containsAll(case.keys)) return "unknown field in ${case.keys}"
        val input = In(case.getValue("in"))
        val android = case["android"]
        if ((android == null) != (case["note"] == null)) return "an answer of its own needs a note"
        // Where Swift is wrong, or Android differs on purpose, the file holds both answers and the reason.
        val expected = android ?: case.getValue("out")
        val actual = try {
            Vectors.answers.getValue(area)(input)
        } catch (error: Throwable) {
            return "threw $error at ${error.stackTrace.firstOrNull { "ungoon" in it.className }}"
        }
        val unread = input.unread()
        return when {
            expected != actual -> "\n  file:   $expected\n  Kotlin: $actual"
            unread.isNotEmpty() -> "Kotlin does not know $unread"
            else -> null
        }
    }

    companion object {
        @JvmStatic
        @Parameterized.Parameters(name = "{0}")
        fun areas(): List<String> = Vectors.answers.keys.toList()
    }
}

class SharedVectorFilesTest {
    /** A new area from Swift must not be skipped just because Kotlin has no answer for it. */
    @Test
    fun `every file has an answer and every answer a file`() {
        val files = Vectors.directory.list { _, name -> name.endsWith(".json") }!!.map { it.removeSuffix(".json") }
        assertEquals((Vectors.answers.keys + "index").toSortedSet(), files.toSortedSet())
        assertEquals(Vectors.answers.keys.toSortedSet(), Vectors.read("index").keys.toSortedSet())
    }
}
