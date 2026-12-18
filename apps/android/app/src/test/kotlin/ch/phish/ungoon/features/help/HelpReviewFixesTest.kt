package ch.phish.ungoon.features.help

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavHostController
import androidx.navigation.compose.rememberNavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.LoggoutShell
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.features.modules.ModuleDetail
import ch.phish.ungoon.ui.theme.LoggoutTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The findings of the review of the help package: the M7 ask, and what must survive a rotation. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class HelpReviewFixesTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var nav: NavHostController
    private val restoration by lazy { StateRestorationTester(compose) }

    /** Through the restoration tester, so a rotation can be played. */
    private fun show(app: FakeApp, then: NavHostController.() -> Unit = {}) {
        restoration.setContent {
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

    private fun rotate() {
        restoration.emulateSavedInstanceStateRestore()
        compose.waitForIdle()
    }

    @Test fun fromM7WithAPartnerAskClosesHelpAndHandsTheAskToM7() {
        val app = FakeApp.standard()
        // Porn is at Lockdown without a lock period: lowering it is wait or ask.
        show(app) {
            navigate(ModuleDetail(ModuleSlot.PORN))
            navigate(GetHelp(ModuleSlot.PORN.code, isGate = true))
        }
        node(R.string.help_wait_24_h_then_it_changes)
        tap(R.string.common_ask_x, "Sam")
        assertTrue(nav.currentDestination!!.hasRoute(ModuleDetail::class))
        assertEquals("porn", nav.currentBackStackEntry!!.savedStateHandle.get<String>(GetHelp.GATE_ASK))
    }

    @Test fun fromM7WithoutAPartnerThereIsNoAsk() {
        val app = FakeApp.standard(paired = false)
        show(app) {
            navigate(ModuleDetail(ModuleSlot.PORN))
            navigate(GetHelp(ModuleSlot.PORN.code, isGate = true))
        }
        node(R.string.help_wait_24_h_then_it_changes)
        compose.onNodeWithText(text(R.string.common_ask_x, text(R.string.common_your_partner))).assertDoesNotExist()
    }

    @Test fun aRotationOnTheSavedSummaryStartsNoNewGuide() {
        val app = FakeApp.standard(paired = false)
        show(app) { navigate(UrgeGuide) }
        tap(R.string.help_stop)
        tap(R.string.help_weaker)
        tap(R.string.help_yes_i_did)
        node(R.string.help_urge_still_strong_get_help)
        assertNull(app.core.journal.urgeTimer())
        rotate()
        assertNull("a new guide started after restore", app.core.journal.urgeTimer())
        node(R.string.help_urge_still_strong_get_help)
    }

    @Test fun theMessageResultSurvivesARotation() {
        val app = FakeApp.standard()
        show(app) { navigate(GetHelp()) }
        tap(R.string.common_message_x, "Sam")
        node(R.string.help_got_is_having_a_hard_moment, "Sam", "Alex")
        rotate()
        node(R.string.help_got_is_having_a_hard_moment, "Sam", "Alex")
        assertEquals(1, app.partners.hardMoments.size)
    }
}
