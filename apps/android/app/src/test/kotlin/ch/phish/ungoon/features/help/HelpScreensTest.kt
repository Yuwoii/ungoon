package ch.phish.ungoon.features.help

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavHostController
import androidx.navigation.compose.rememberNavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.LoggoutShell
import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.core.help.UrgeOutcome
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.ui.theme.LoggoutTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class HelpScreensTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var nav: NavHostController

    private fun show(app: FakeApp, then: NavHostController.() -> Unit = {}) {
        compose.setContent {
            nav = rememberNavController()
            LoggoutTheme { LoggoutShell(app.core, askForNotifications = {}, nav) }
        }
        compose.waitForIdle()
        compose.runOnIdle { nav.then() }
        compose.waitForIdle()
    }

    private fun text(id: Int, vararg values: Any) = compose.activity.getString(id, *values)
    private fun node(id: Int, vararg values: Any) = compose.onNodeWithText(text(id, *values)).performScrollTo()
    private fun tap(id: Int, vararg values: Any) = node(id, *values).performClick().also { compose.waitForIdle() }

    @Test fun getHelpWorksWithoutAnAccountAndShowsTheHelplinesAndEmergencyNumbers() {
        show(FakeApp.standard(paired = false)) { navigate(GetHelp()) }
        node(R.string.help_get_through_the_urge_10_min)
        node(R.string.common_add_a_partner)
        node(R.string.help_isnt_a_crisis_service_in_danger_right, text(R.string.app_name))
        compose.onAllNodesWithText("144", substring = true).onFirst().performScrollTo()
        compose.onAllNodesWithText("112", substring = true).onFirst().performScrollTo()
    }

    @Test fun offlineTheMessageIsNotSentAndNothingIsPromised() {
        val app = FakeApp.standard()
        app.partners.isOffline = true
        show(app) { navigate(GetHelp()) }
        tap(R.string.common_message_x, "Sam")
        node(R.string.help_android_offline_not_sent)
        assertEquals(0, app.partners.hardMoments.size)
    }

    @Test fun onlineThePartnerGetsTheMessage() {
        val app = FakeApp.standard()
        show(app) { navigate(GetHelp()) }
        tap(R.string.common_message_x, "Sam")
        node(R.string.help_got_is_having_a_hard_moment, "Sam", "Alex")
        assertEquals(1, app.partners.hardMoments.size)
    }

    @Test fun fromTheBlockScreenTheCardOffersThePause() {
        val app = FakeApp.standard(paired = false)
        show(app)
        compose.runOnIdle { app.core.blockScreens.tapped(BlockScreenTap.GetHelp(ModuleSlot.SOCIAL, "com.example.photos")) }
        compose.waitForIdle()
        tap(R.string.help_pause_then_open)
        // S10 is the unlock feature's screen (the one pause of the app): breathing first, the open button off.
        assertTrue(nav.currentDestination!!.hasRoute(ch.phish.ungoon.features.unlock.PauseToOpen::class))
        node(R.string.help_open_for_min, 10).assertIsNotEnabled()
    }

    @Test fun theGuideAsksHowItWentAndSavesOnThisPhone() {
        val app = FakeApp.standard(paired = false)
        show(app) { navigate(UrgeGuide) }
        tap(R.string.help_stop)
        tap(R.string.help_weaker)
        tap(R.string.help_yes_i_did)
        node(R.string.help_urge_still_strong_get_help)
        assertEquals(UrgeOutcome.GOT_THROUGH, app.core.journal.now.urgeRecords.last().outcome)
    }

    @Test fun theWhyIsWrittenAndShown() {
        val app = FakeApp.standard(paired = false)
        show(app) { navigate(MyWhy) }
        tap(R.string.help_write_one)
        compose.onNode(hasSetTextAction()).performTextInput("For my evenings")
        tap(R.string.common_save)
        compose.onNodeWithText("For my evenings").performScrollTo()
        assertEquals("For my evenings", app.core.journal.now.whyNote)
    }
}
