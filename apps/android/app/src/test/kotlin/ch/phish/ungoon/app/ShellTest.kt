package ch.phish.ungoon.app

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavHostController
import androidx.navigation.compose.rememberNavController
import ch.phish.ungoon.R
import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.data.state.FirstRunIntent
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.features.onboarding.FirstRun
import ch.phish.ungoon.features.onboarding.SupporterStart
import ch.phish.ungoon.features.partner.PartnerHub
import ch.phish.ungoon.features.settings.AccessLost
import ch.phish.ungoon.features.squad.WeeklyCheckIn
import ch.phish.ungoon.features.unlock.PauseToOpen
import ch.phish.ungoon.state.AppRoute
import ch.phish.ungoon.state.AppSheet
import ch.phish.ungoon.state.NotificationPermission
import ch.phish.ungoon.state.PrePromptTrigger
import ch.phish.ungoon.ui.theme.LoggoutTheme
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.io.path.createDirectory
import kotlin.io.path.deleteExisting
import kotlin.reflect.KClass

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class ShellTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var nav: NavHostController
    private var asked = 0

    private fun show(app: FakeApp) {
        compose.setContent {
            nav = rememberNavController()
            LoggoutTheme { LoggoutShell(app.core, askForNotifications = { asked += 1 }, nav) }
        }
        compose.waitForIdle()
    }

    private fun assertAt(screen: KClass<*>) {
        compose.waitForIdle()
        assertTrue("${nav.currentDestination}", nav.currentDestination!!.hasRoute(screen))
    }

    private fun text(id: Int, vararg values: Any) = compose.activity.getString(id, *values)
    private fun tap(id: Int) = compose.onNodeWithText(text(id), useUnmergedTree = false).performClick()

    @Test fun theTabsOpenAndBackGoesHome() {
        show(FakeApp.standard(paired = false))
        assertAt(Home::class)
        tap(R.string.common_partner)
        assertAt(PartnerHub::class)
        tap(R.string.common_settings)
        compose.runOnIdle { compose.activity.onBackPressedDispatcher.onBackPressed() }
        assertAt(Home::class)
    }

    @Test fun theFirstRunLeadsHomeWhenItIsFinished() {
        val app = FakeApp().also { runBlocking { it.core.lifecycle.refresh() } }
        show(app)
        assertAt(FirstRun::class)
        compose.runOnIdle { runBlocking { app.core.lifecycle.finishOnboarding(FirstRunIntent.entries.first()) } }
        assertAt(Home::class)
        assertNull(nav.previousBackStackEntry)
    }

    @Test fun theSupporterPathOpensFromHomeAfterTheFirstRunAndStays() {
        val app = FakeApp.standard(paired = false)
        val before = app.core.device.snapshot!!.firstRunIntent
        show(app)
        assertAt(Home::class)
        compose.runOnIdle { nav.navigate(SupporterStart) } // M1-Start "Supporting a friend? Enter a code"
        assertAt(SupporterStart::class)
        compose.mainClock.advanceTimeBy(2_000)
        assertAt(SupporterStart::class)
        // "No code yet?" -> "Back to Home" only closes the path; the first run's answer stays.
        tap(R.string.partner_i_dont_have_a_code_yet)
        tap(R.string.onboarding_back_to_home)
        assertAt(Home::class)
        assertEquals(before, app.core.device.snapshot!!.firstRunIntent)
    }

    @Test fun theBlockScreenOpensItsGateAndGetHelpComesOverIt() {
        val app = FakeApp.standard(paired = false)
        show(app)
        compose.runOnIdle { app.core.blockScreens.tapped(BlockScreenTap.Second(ModuleSlot.SOCIAL, "com.example.photos")) }
        assertAt(PauseToOpen::class)
        assertNull(app.core.presenter.state.value.route)
        compose.runOnIdle { app.core.blockScreens.tapped(BlockScreenTap.GetHelp(ModuleSlot.SOCIAL, "com.example.photos")) }
        assertAt(GetHelp::class)
        compose.runOnIdle { nav.popBackStack() }
        assertAt(PauseToOpen::class)
        compose.runOnIdle { nav.popBackStack() }
        assertAt(Home::class)
    }

    @Test fun t6LiesOverEverythingAndAWaitingWishFollows() {
        val app = FakeApp.standard(paired = false)
        show(app)
        compose.runOnIdle { app.core.presenter.go(AppRoute.Takeover) }
        assertAt(AccessLost::class)
        compose.runOnIdle { app.core.presenter.go(AppRoute.PartnerTab) }
        assertAt(AccessLost::class)
        compose.runOnIdle { nav.popBackStack() }
        assertAt(PartnerHub::class)
    }

    @Test fun theSquadReminderOpensTheCheckIn() {
        val app = FakeApp.standard(paired = false)
        show(app)
        compose.runOnIdle { app.core.presenter.go(AppRoute.Squad(opensCheckIn = true)) }
        assertAt(WeeklyCheckIn::class)
    }

    @Test fun theNotificationQuestionIsExplainedOnce() {
        val app = FakeApp.standard(paired = false)
        app.phone.permission = NotificationPermission.NOT_ASKED
        show(app)
        compose.runOnIdle {
            runBlocking {
                app.core.notifications.permissionMayHaveChanged()
                app.core.notifications.offerPrePrompt(PrePromptTrigger.SQUAD)
            }
        }
        compose.onNodeWithText(text(R.string.onboarding_stay_in_touch_with_your_squad)).assertIsDisplayed()
        tap(R.string.common_continue)
        compose.waitForIdle()
        assertEquals(1, asked)
        assertNull(app.core.presenter.state.value.sheet)
    }

    @Test fun anExistingPairIsAskedAboutKinds() {
        val app = FakeApp.standard()
        assertEquals(AppSheet.ConsentExistingPair, app.core.presenter.state.value.sheet)
        show(app)
        compose.onNodeWithText(text(R.string.partner_show_your_module_kinds_to, "Sam")).assertIsDisplayed()
        compose.runOnIdle { runBlocking { app.core.consent.show(app.core.consent.deviceKinds) } }
        compose.waitForIdle()
        assertTrue(app.core.consent.showsKinds)
        assertNull(app.core.presenter.state.value.sheet)
    }

    @Test fun stateThatCannotBeReadIsSaidAndGetHelpStillOpens() {
        val app = FakeApp.standard(paired = false)
        app.restart()
        app.stateFile.deleteExisting()
        app.stateFile.createDirectory()
        runBlocking { app.core.lifecycle.refresh() }
        show(app)
        compose.onNodeWithText(text(R.string.android_state_unreadable_title)).assertIsDisplayed()
        tap(R.string.common_get_help)
        assertAt(GetHelp::class)
    }
}
