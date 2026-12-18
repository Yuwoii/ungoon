package ch.phish.ungoon.ui

import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.text.TextLayoutResult
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.components.LoggoutTabBar
import ch.phish.ungoon.ui.components.TabItem
import ch.phish.ungoon.ui.theme.LoggoutTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/** At 200 % text the tab labels must not stay small: the selected one grows, all stay named for TalkBack. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = PHONE)
class TabBarLargeTextTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val tabs = listOf("Overview", "Partner", "Settings").map { TabItem(it, R.drawable.ic_add, R.drawable.ic_add) }

    private fun show(fontScale: Float) {
        RuntimeEnvironment.setFontScale(fontScale)
        compose.setContent { LoggoutTheme { LoggoutTabBar(tabs, selected = 0, onSelect = {}) } }
    }

    /** The label's size in sp at 100 %: caption 12 sp times what it grew by. */
    private fun sizeOf(label: String): Float {
        val results = mutableListOf<TextLayoutResult>()
        compose.onNodeWithText(label, useUnmergedTree = true).fetchSemanticsNode()
            .config[SemanticsActions.GetTextLayoutResult].action!!.invoke(results)
        val input = results.single().layoutInput
        return input.style.fontSize.value * input.density.fontScale
    }

    @Test fun theSelectedLabelGrowsToTwiceTheSize() {
        show(2f)
        assertEquals(24f, sizeOf("Overview"), 0.3f)
        // Not shown, but still the name TalkBack reads.
        for (label in listOf("Partner", "Settings")) {
            assertEquals(label, 1, compose.onAllNodesWithText(label).fetchSemanticsNodes().size)
        }
    }

    @Test fun atNormalSizesEveryLabelStays() {
        show(1.3f)
        for (label in listOf("Overview", "Partner", "Settings")) assertEquals(15.6f, sizeOf(label), 0.1f)
    }
}
