package ch.phish.ungoon.ui

import android.os.Looper
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertRangeInfoEquals
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.hasStateDescription
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.core.design.AppColors
import ch.phish.ungoon.core.design.BrandAppearance
import ch.phish.ungoon.core.design.LevelGlyphSpec
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.ui.components.BreathingCycle
import ch.phish.ungoon.ui.components.BreathingRing
import ch.phish.ungoon.ui.components.CheckRow
import ch.phish.ungoon.ui.components.CodeDisplay
import ch.phish.ungoon.ui.components.CountdownRing
import ch.phish.ungoon.ui.components.HelplineChannel
import ch.phish.ungoon.ui.components.HelplineRow
import ch.phish.ungoon.ui.components.HelplineState
import ch.phish.ungoon.ui.components.IconTile
import ch.phish.ungoon.ui.components.LevelBadge
import ch.phish.ungoon.ui.components.LevelGlyph
import ch.phish.ungoon.ui.components.LoggoutDialog
import ch.phish.ungoon.ui.components.LoggoutSheet
import ch.phish.ungoon.ui.components.LoggoutTabBar
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.ModuleRow
import ch.phish.ungoon.ui.components.ModuleRowState
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.ProtectionLook
import ch.phish.ungoon.ui.components.SegmentedChoice
import ch.phish.ungoon.ui.components.SwitchRow
import ch.phish.ungoon.ui.components.TabBadge
import ch.phish.ungoon.ui.components.TabItem
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.components.color
import ch.phish.ungoon.ui.components.initials
import ch.phish.ungoon.ui.components.spokenCode
import ch.phish.ungoon.ui.gallery.Gallery
import ch.phish.ungoon.ui.gallery.Words
import ch.phish.ungoon.ui.gallery.gallerySamples
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.toLoggoutColors
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = PHONE)
class ComponentBehaviorTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private fun show(content: @Composable () -> Unit) =
        compose.setContent { GroundFrame(dark = false, fullScreen = false, content = content) }

    private fun hasRole(role: Role) = SemanticsMatcher.expectValue(SemanticsProperties.Role, role)

    @Test fun moduleRowIsOneButtonWithItsState() {
        var taps = 0
        val row = ModuleRowState(
            ModuleKind.GAMING, "Gaming", Level.COMMIT, "Commit", "Wait.", "12 d", ProtectionLook.Protected, "Protected",
            "18 of 30 min left", null, "Gaming, Commit, streak 12 days, Protected", "18 of 30 min left",
        )
        show { ModuleRow(row, { taps++ }) }
        compose.onNodeWithContentDescription(row.spoken)
            .assertHasClickAction().assert(hasRole(Role.Button)).assert(hasStateDescription("18 of 30 min left"))
            .performClick()
        assertEquals(1, taps)
        compose.onNodeWithText("Protected").assertDoesNotExist()
    }

    @Test fun moduleRowOffersASecondAction() {
        val calls = mutableListOf<String>()
        val row = ModuleRowState(
            ModuleKind.GAMING, "Gaming", Level.COMMIT, "Commit", null, null, ProtectionLook.Protected, "Protected",
            null, null, "Gaming, Commit", null,
        )
        show { ModuleRow(row, { calls += "open" }, more = UiAction("Streak history") { calls += "history" }) }
        val node = compose.onNodeWithContentDescription("Gaming, Commit")
        node.performClick()
        node.performTouchInput { longClick() }
        assertEquals(listOf("open", "history"), calls)
        val config = node.fetchSemanticsNode().config
        assertEquals("Streak history", config[SemanticsActions.OnLongClick].label)
        val action = config[SemanticsActions.CustomActions].single()
        assertEquals("Streak history", action.label)
        compose.runOnUiThread { assertTrue(action.action()) }
        assertEquals(listOf("open", "history", "history"), calls)
    }

    @Test fun moduleRowWithoutASecondActionHasNoLongPress() {
        val row = ModuleRowState(
            ModuleKind.CUSTOM, "Shop", null, "", null, null, ProtectionLook.Off, "Off", null, null, "Shop, Off", null,
        )
        show { ModuleRow(row, {}) }
        val config = compose.onNodeWithContentDescription("Shop, Off").fetchSemanticsNode().config
        assertFalse(SemanticsActions.OnLongClick in config || SemanticsActions.CustomActions in config)
    }

    @Test fun protectionColoursMeanTheSameEverywhere() {
        for (appearance in BrandAppearance.entries) {
            val colors = AppColors.of(appearance).toLoggoutColors(appearance.isDark)
            val expected = mapOf(
                ProtectionLook.Protected to colors.okStatus.symbol,
                ProtectionLook.NotProtected to colors.faultStatus.symbol,
                ProtectionLook.Repick to colors.warnStatus.symbol,
                ProtectionLook.NothingChosen to colors.neutralStatus.symbol,
                ProtectionLook.Off to colors.neutralStatus.symbol,
                ProtectionLook.ChangePending to colors.warnStatus.symbol,
            )
            assertEquals(expected, ProtectionLook.entries.associateWith { it.color(colors) })
        }
    }

    @Test fun checkRowIsOneCheckbox() {
        var on by mutableStateOf(false)
        show { CheckRow("Puzzle", on, { on = it }, description = "Game") { IconTile(R.drawable.ic_gaming) } }
        compose.onNodeWithText("Puzzle").assert(hasRole(Role.Checkbox)).assertIsOff().performClick()
        compose.onNodeWithText("Puzzle").assertIsOn()
    }

    @Test fun helplineButtonsNameTheLineAndStandSideBySide() {
        val calls = mutableListOf<String>()
        val channels = listOf("Call", "Chat").map { HelplineChannel(it, "$it Line 1 4 3") { calls += it } }
        show { HelplineRow(HelplineState("Line · 143", "Line, 1 4 3", null, "Talk.", "24 h", "All day", channels)) }
        compose.onNodeWithContentDescription("Line, 1 4 3").assert(isHeading())
        val call = compose.onNodeWithContentDescription("Call Line 1 4 3").assert(hasRole(Role.Button)).performClick()
        val chat = compose.onNodeWithContentDescription("Chat Line 1 4 3").performClick()
        assertEquals(listOf("Call", "Chat"), calls)
        val (left, right) = listOf(call, chat).map { it.fetchSemanticsNode().boundsInRoot }
        assertTrue(left.top == right.top && left.right < right.left)
    }

    /** Last resort: in a place narrower than the name the badge keeps its one line and gets smaller letters. */
    @Test fun levelBadgeShrinksRatherThanBreaks() {
        var name by mutableStateOf("Erst Pause")
        show { Box(Modifier.width(90.dp)) { LevelBadge(Level.NUDGE, name, name) } }
        for (next in listOf("Erst Pause", "Lockdown")) {
            compose.runOnUiThread { name = next }
            val results = mutableListOf<TextLayoutResult>()
            val node = compose.onNodeWithText(next, useUnmergedTree = true).fetchSemanticsNode()
            compose.runOnUiThread { node.config[SemanticsActions.GetTextLayoutResult].action?.invoke(results) }
            assertEquals(1, results.single().lineCount)
            assertFalse(next, results.single().hasVisualOverflow)
        }
    }

    /** The navigation bar hides what is in its icon slot, so the number must be said by the tab itself. */
    @Test fun tabSaysItsBadge() {
        val icon = R.drawable.ic_people
        show { LoggoutTabBar(listOf(TabItem("Home", icon, icon), TabItem("Partner", icon, icon, TabBadge("2", "2 requests"))), 0, {}) }
        compose.onNodeWithText("Partner").assert(hasRole(Role.Tab)).assert(hasStateDescription("2 requests"))
    }

    /** The dots carry the level: looks at the centre of each, from the reading side. */
    @Test fun eachLevelFillsItsOwnNumberOfDots() {
        var level by mutableStateOf(Level.NUDGE)
        var rightToLeft by mutableStateOf(false)
        var filled = Color.Unspecified
        show {
            filled = LoggoutTheme.colors.level
            val direction = if (rightToLeft) LayoutDirection.Rtl else LayoutDirection.Ltr
            CompositionLocalProvider(LocalLayoutDirection provides direction) {
                LevelGlyph(level, Modifier.testTag("glyph"), dot = 24.dp)
            }
        }
        fun dots(): List<Boolean> {
            val pixels = compose.onNodeWithTag("glyph").captureToImage().toPixelMap()
            return List(LevelGlyphSpec.DOT_COUNT) { index ->
                val x = (LevelGlyphSpec.dotCentre(index).x * pixels.height).toInt()
                pixels[x, pixels.height / 2] == filled
            }
        }
        val expected = mapOf(
            Level.NUDGE to listOf(true, false, false),
            Level.COMMIT to listOf(true, true, false),
            Level.LOCKDOWN to listOf(true, true, true),
        )
        for ((next, dots) in expected) {
            for (mirrored in listOf(false, true)) {
                compose.runOnUiThread { level = next; rightToLeft = mirrored }
                compose.waitForIdle()
                assertEquals("$next mirrored=$mirrored", if (mirrored) dots.reversed() else dots, dots())
            }
        }
    }

    @Test fun loadingButtonCannotBePressedTwice() {
        var taps = 0
        show { PrimaryButton("Send", { taps++ }, loadingText = "Sending…") }
        compose.onNodeWithText("Send").assertIsNotEnabled().assert(hasStateDescription("Sending…")).performClick()
        assertEquals(0, taps)
    }

    @Test fun switchRowIsOneSwitch() {
        var on by mutableStateOf(false)
        show { SwitchRow("Discreet", on, { on = it }, description = "No names") }
        compose.onNodeWithText("Discreet").assert(hasRole(Role.Switch)).assertIsOff().performClick()
        compose.onNodeWithText("Discreet").assertIsOn()
    }

    @Test fun segmentedChoiceSelects() {
        var selected by mutableStateOf(0)
        show { SegmentedChoice(listOf("5 min", "15 min"), selected, { selected = it }) }
        compose.onNodeWithText("15 min").assert(hasRole(Role.RadioButton)).performClick()
        compose.onNodeWithText("15 min").assertIsSelected()
    }

    @Test fun fieldCarriesLabelAndError() {
        show { LoggoutTextField("", {}, "Invite code", error = "This code does not work.") }
        compose.onNodeWithText("Invite code")
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.Error, "This code does not work."))
    }

    @Test fun countdownSaysTheTimeOnceAndIsNotALiveRegion() {
        show { CountdownRing("7:42", 0.5f, "8 minutes left") }
        val node = compose.onNodeWithContentDescription("8 minutes left")
        node.assertRangeInfoEquals(ProgressBarRangeInfo(0.5f, 0f..1f))
        assertEquals(null, node.fetchSemanticsNode().config.getOrNull(SemanticsProperties.LiveRegion))
    }

    @Test fun reducedMotionKeepsTheRingStill() = assertTrue(ringIsFullSizeAfterBreathingOut(reducedMotion = true))

    @Test fun otherwiseTheRingBreathes() = assertFalse(ringIsFullSizeAfterBreathingOut(reducedMotion = false))

    /** Looks at a pixel just inside the edge of the full circle. */
    private fun ringIsFullSizeAfterBreathingOut(reducedMotion: Boolean): Boolean {
        var inhale by mutableStateOf(true)
        var ring = Color.Unspecified
        compose.setContent {
            GroundFrame(dark = false, fullScreen = false, reducedMotion) {
                ring = LoggoutTheme.colors.primary.fill
                BreathingRing(inhale, "")
            }
        }
        fun edge() = compose.onNodeWithTag(FRAME_TAG).captureToImage().toPixelMap().let { it[it.width / 2, it.height / 10 + 6] }
        assertEquals(ring, edge())
        compose.runOnUiThread { inhale = false }
        compose.waitForIdle()
        return edge() == ring
    }

    @Test fun themeFollowsTheSystemMotionSetting() {
        val resolver = compose.activity.contentResolver
        fun setScale(scale: Float) {
            Settings.Global.putFloat(resolver, Settings.Global.ANIMATOR_DURATION_SCALE, scale)
            shadowOf(Looper.getMainLooper()).idle()
            compose.waitForIdle()
        }
        var still: Boolean? = null
        setScale(1f)
        compose.setContent { LoggoutTheme { still = LoggoutTheme.reducedMotion } }
        compose.waitForIdle()
        assertEquals(false, still)
        setScale(0f)
        assertEquals(true, still)
    }

    @Test fun breathsTakeFourSeconds() {
        assertTrue(BreathingCycle.isBreathingIn(0) && BreathingCycle.isBreathingIn(3_999))
        assertFalse(BreathingCycle.isBreathingIn(4_000) || BreathingCycle.isBreathingIn(7_999))
        assertTrue(BreathingCycle.isBreathingIn(8_000))
    }

    @Test fun codeIsReadLetterByLetter() {
        show { CodeDisplay("K7P2-XQ9M") }
        compose.onNodeWithContentDescription("K, 7, P, 2, X, Q, 9, M").assertExists()
        assertEquals("A, 1", spokenCode("a1".uppercase()))
    }

    @Test fun initialsKeepWholeCharacters() {
        assertEquals("AK", initials("  anna maria Keller "))
        assertEquals("S", initials("Sam"))
        assertEquals("É", initials("élodie").let { java.text.Normalizer.normalize(it, java.text.Normalizer.Form.NFC) })
        assertEquals("🐸B", initials("🐸 Bob"))
        assertEquals("?", initials("  "))
    }

    @Test fun dialogAndSheetOpenAndAnswer() {
        val answers = mutableListOf<String>()
        var sheet by mutableStateOf(false)
        show {
            if (sheet) {
                LoggoutSheet("Title", "Close", { answers += "closed" }) {}
            } else {
                LoggoutDialog("Delete?", "Text", UiAction("Delete") { answers += "yes" }, UiAction("Cancel") { answers += "no" })
            }
        }
        compose.onNodeWithText("Delete?").assert(isHeading())
        compose.onNodeWithText("Cancel").performClick()
        compose.onNodeWithText("Delete").performClick()
        compose.runOnUiThread { sheet = true }
        compose.waitForIdle()
        compose.onNodeWithText("Title").assert(isHeading())
        compose.onNodeWithContentDescription("Close").performClick()
        assertEquals(listOf("no", "yes", "closed"), answers)
    }

    @Test fun everyTabAndBlockScreenSampleOffersHelp() {
        var name by mutableStateOf("home")
        compose.setContent {
            GroundFrame(dark = false, fullScreen = true) {
                gallerySamples.first { it.name == name }.content(Words(german = false))
            }
        }
        for (screen in listOf("home", "inner-screen", "block-screen")) {
            compose.runOnUiThread { name = screen }
            compose.waitForIdle()
            compose.onNodeWithContentDescription(Words(false).help.spoken)
                .assertContentDescriptionEquals(Words(false).help.spoken).assertHasClickAction()
        }
    }

    @Test fun galleryOpens() {
        compose.setContent { Gallery() }
        compose.onNodeWithText("Gallery").assertExists()
    }
}
