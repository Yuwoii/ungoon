package ch.phish.ungoon.ui

import android.graphics.Paint
import android.text.Layout
import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.ui.gallery.GallerySample
import ch.phish.ungoon.ui.gallery.Words
import ch.phish.ungoon.ui.gallery.gallerySamples
import kotlin.math.roundToInt
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Rules for every component on narrow phones, from normal to 200 % text, also just below the switch to large layouts. */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = PHONE)
class ComponentAccessibilityTest(private val sample: GallerySample, name: String, private val reading: Reading) {
    init {
        require(name.isNotEmpty())
    }

    @get:Rule(order = 0) val window = WindowRule(reading.fontScale, tall = !sample.fullScreen, reading.width)

    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun targetsAreLargeEnoughAndNamedAndNoTextIsCut() {
        compose.setContent { SampleFrame(sample, reading.look) }
        val minimum = with(compose.density) { 48.dp.toPx() } - 1
        val problems = mutableListOf<String>()
        for (node in compose.onAllNodes(hasClickAction()).fetchSemanticsNodes()) {
            // The layout size: nodes scrolled out of view have clipped bounds.
            if (node.size.width < minimum || node.size.height < minimum) problems += "small target: ${node.spoken()} ${node.size}"
            if (node.spoken().isBlank()) problems += "no name: $node"
            if (node.config.getOrNull(SemanticsProperties.Role) == null && SemanticsActions.SetText !in node.config) {
                problems += "no role: ${node.spoken()}"
            }
        }
        val levelNames = Level.entries.map(Words(reading.look.german)::level)
        // The unmerged tree also holds what a row or badge hides from TalkBack.
        for (node in compose.onAllNodes(hasTextLayout, useUnmergedTree = true).fetchSemanticsNodes()) {
            val results = mutableListOf<TextLayoutResult>()
            compose.runOnUiThread { node.config[SemanticsActions.GetTextLayoutResult].action?.invoke(results) }
            for (result in results) {
                val text = result.layoutInput.text.text
                if (result.isCut(node.size)) problems += "cut text: $text"
                if (text in levelNames && result.lineCount > 1) problems += "level name on ${result.lineCount} lines: $text"
                result.wordsBrokenWithoutHyphen().forEach { problems += "broken word: $it" }
            }
        }
        assertEquals(emptyList<String>(), problems)
    }

    /** Measured line by line: `hasVisualOverflow` is also true for a rounding error of a fraction of a pixel. */
    private fun TextLayoutResult.isCut(room: IntSize): Boolean {
        val lines = 0 until lineCount
        val widest = lines.maxOfOrNull { getLineRight(it) - getLineLeft(it) } ?: 0f
        return multiParagraph.didExceedMaxLines || lines.any(::isLineEllipsized) ||
            widest > room.width + 1 || multiParagraph.height > room.height + 1
    }

    /** Words that go on in the next line although no hyphen says so: the column is narrower than a syllable. */
    private fun TextLayoutResult.wordsBrokenWithoutHyphen(): List<String> {
        val text = layoutInput.text.text
        return (0 until lineCount - 1).filter { line ->
            val end = getLineEnd(line)
            text[end - 1].isLetterOrDigit() && text[end].isLetterOrDigit() && !endsWithHyphen(line)
        }.map { line -> text.substring(getLineStart(line), getLineEnd(line)) + "/" + text.substring(getLineEnd(line)) }
    }

    /** Compose does not tell whether a hyphen is drawn at the end of a line; the platform layout inside it does. */
    private fun TextLayoutResult.endsWithHyphen(line: Int): Boolean {
        val infos = multiParagraph.field("paragraphInfoList") as List<*>
        val info = infos.last { (it!!.field("startLineIndex") as Int) <= line }!!
        val layout = info.field("paragraph").field("layout").field("layout") as Layout
        val edit = layout.javaClass.getMethod("getEndHyphenEdit", Int::class.java)
            .invoke(layout, line - info.field("startLineIndex") as Int)
        return edit != Paint.END_HYPHEN_EDIT_NO_EDIT
    }

    private fun Any.field(name: String): Any = javaClass.getDeclaredField(name).apply { isAccessible = true }.get(this)!!

    private val hasTextLayout = SemanticsMatcher.keyIsDefined(SemanticsActions.GetTextLayoutResult)

    private fun SemanticsNode.spoken(): String = listOfNotNull(
        config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(),
        config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text },
    ).joinToString()

    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{1} {2}")
        fun cases(): List<Array<Any>> =
            gallerySamples.flatMap { sample -> readings.map { arrayOf(sample, sample.name, it) } }

        private val readings = listOf(
            Reading(Look.German, 320, 1f),
            Reading(Look.German, 320, 1.3f),
            Reading(Look.German, 320, 1.45f),
            Reading(Look.Light, 320, 1.45f),
            Reading(Look.Large, 320, 2f),
            Reading(Look.German, 360, 1.3f),
            Reading(Look.German, 360, 1.45f),
            Reading(Look.Light, 360, 1.45f),
        )
    }
}

class Reading(val look: Look, val width: Int, val fontScale: Float) {
    override fun toString() = "${if (look.german) "de" else "en"} ${width}dp ${(fontScale * 100).roundToInt()}%"
}
