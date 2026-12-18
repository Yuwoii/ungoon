package ch.phish.ungoon.features.unlock

import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import ch.phish.ungoon.R
import ch.phish.ungoon.blocking.api.BlockScreenRequest
import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.blocking.api.BlockedApp
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.state.AppRoute
import ch.phish.ungoon.ui.PHONE
import ch.phish.ungoon.ui.theme.LoggoutTheme
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.time.Duration

/** What a person can do on the S screens, with TalkBack's names, on the real state layer. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = PHONE)
class UnlockScreensTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val app = FakeApp.standard()
    private val core = app.core

    private fun show(content: @androidx.compose.runtime.Composable () -> Unit) = compose.setContent {
        CompositionLocalProvider(LocalClockRuns provides false) { LoggoutTheme(darkTheme = false) { content() } }
    }

    @Test fun theBlockScreenHandsSlotAndAppOverInMemoryOnly() {
        val taps = mutableListOf<BlockScreenTap>()
        val host = UnlockBlockScreenHost(compose.activity, core)
        show { host.BlockScreen(BlockScreenRequest(BlockedApp("com.example.photos", ModuleSlot.SOCIAL, Level.NUDGE))) { taps += it } }
        compose.onNodeWithText("Social: pause first").assertExists()
        compose.onNodeWithText("Open after 8 seconds").performClick()
        compose.onNodeWithText("Close").performClick()
        compose.onNodeWithContentDescription("Get help").performClick()
        assertEquals(
            listOf(
                BlockScreenTap.Second(ModuleSlot.SOCIAL, "com.example.photos"),
                BlockScreenTap.Close(ModuleSlot.SOCIAL, "com.example.photos"),
                BlockScreenTap.GetHelp(ModuleSlot.SOCIAL, "com.example.photos"),
            ),
            taps,
        )
        // The way into the app names only our screen; the app stays in memory.
        val intent = host.onTap(taps.first())
        assertNotNull(intent)
        assertNull(intent!!.extras)
        assertEquals(compose.activity.packageName, intent.component?.packageName)
        assertEquals("com.example.photos", core.presenter.blockedApp?.pkg)
        assertTrue(core.presenter.state.value.route?.route is AppRoute.PauseToOpen)
        assertNull(host.onTap(BlockScreenTap.Close(ModuleSlot.SOCIAL, "com.example.photos")))
    }

    @Test fun aWaitingRequestIsOnTheBlockScreen() {
        runBlocking { AskPartnerModel(core, ModuleSlot.PORN).send() }
        val host = UnlockBlockScreenHost(compose.activity, core)
        show { host.BlockScreen(BlockScreenRequest(BlockedApp("com.example.browser", ModuleSlot.PORN, Level.LOCKDOWN))) {} }
        compose.onNodeWithText("Porn is locked").assertExists()
        compose.onNodeWithText("Request sent at", substring = true).assertExists()
    }

    @Test fun openWorksOnlyAfterThePause() {
        core.blockScreens.tapped(BlockScreenTap.Second(ModuleSlot.SOCIAL, "com.example.photos"))
        val model = NudgePauseModel(core, ModuleSlot.SOCIAL)
        var frame by mutableIntStateOf(0)
        show { key(frame) { NudgePauseScreen(core, model, {}, {}) } }
        compose.onNodeWithContentDescription("Open for 10 minutes").assertIsNotEnabled()
        compose.onNodeWithText("10 opens left today").assertExists()
        app.clock.advance(Duration.ofSeconds(8))
        frame += 1 // the clock is read again when the screen is drawn
        compose.onNodeWithText("Still want it?").assertExists()
        compose.onNodeWithContentDescription("Open for 10 minutes").assertIsEnabled().performClick()
        compose.waitForIdle()
        compose.onNodeWithText("Social is open until", substring = true).assertExists()
        // Android starts the app itself.
        assertEquals("com.example.photos", shadowOf(compose.activity).nextStartedActivity?.`package`)
    }

    @Test fun theReasonButtonNeedsTheWaitAndTheWords() {
        core.blockScreens.tapped(BlockScreenTap.Second(ModuleSlot.GAMING, "com.example.blocks"))
        val model = CommitReasonModel(core, ModuleSlot.GAMING)
        runBlocking { model.resumed() }
        show { CommitReasonScreen(core, model, {}, {}) }
        compose.onNodeWithText("Write your reason while you wait.").assertExists()
        compose.onNodeWithContentDescription("Open for 10 minutes").assertIsNotEnabled()
        compose.onNodeWithContentDescription("0 of 15 characters").assertExists()
    }

    /** S6: TalkBack hears the whole minutes left, then once that the wait is over, with words that are new. */
    @Test fun theWaitIsAnnouncedByTheMinuteAndAtItsEnd() {
        core.blockScreens.tapped(BlockScreenTap.Second(ModuleSlot.GAMING, "com.example.blocks"))
        val model = CommitReasonModel(core, ModuleSlot.GAMING)
        runBlocking { model.resumed() }
        var frame by mutableIntStateOf(0)
        show { key(frame) { CommitReasonScreen(core, model, {}, {}) } }
        fun announced() = compose.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion), useUnmergedTree = true)
            .fetchSemanticsNodes().map { it.config[SemanticsProperties.ContentDescription].single() }
        val left = model.remainingSeconds(core.device.now())
        val minutes = (left + 59) / 60
        val words = compose.activity.resources
        assertEquals(listOf(words.getQuantityString(R.plurals.help_minutes_left, minutes, minutes)), announced())
        compose.runOnIdle { model.type("I promised to play with my brother tonight") }
        app.clock.advance(Duration.ofSeconds(left.toLong()))
        frame += 1
        compose.waitForIdle()
        assertEquals(listOf(words.getString(R.string.help_the_wait_is_over_you_can_open)), announced())
    }

    @Test fun offlineSaysNothingWasKept() {
        app.partners.isOffline = true
        val model = AskPartnerModel(core, ModuleSlot.PORN)
        show { AskPartnerScreen(core, model, {}, {}, {}) }
        compose.onNodeWithText("Send").performClick()
        compose.waitForIdle()
        compose.onNodeWithText("Requests aren't saved for later", substring = true).assertExists()
        assertTrue(app.partners.unlockPayloads.isEmpty())
    }

    @Test fun thePreviewSaysWhatThePartnerReads() {
        val model = AskPartnerModel(core, ModuleSlot.PORN)
        show { AskPartnerScreen(core, model, {}, {}, {}) }
        // Without consent to show kinds, the partner reads "a module" (PA-8).
        compose.onNodeWithText("Sam sees", substring = true).assertExists()
        compose.onNodeWithText("Never which app.", substring = true).assertExists()
    }
}
