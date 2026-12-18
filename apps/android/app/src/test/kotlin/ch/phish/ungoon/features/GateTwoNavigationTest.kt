package ch.phish.ungoon.features

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.rememberNavController
import androidx.navigation.toRoute
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.features.modules.PickApps
import ch.phish.ungoon.features.onboarding.BlockingAccess
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Gate 2 navigation fixes that need the real graph. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class GateTwoNavigationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var nav: NavHostController

    /** N1: "Continue with X" on O3-Resumed, opened from M1-NeedsAccess, goes on to M3 without a second tap on Home. */
    @Test fun anApprovedAnswerOnHomeOpensThePickerOfTheWaitingModule() {
        val app = FakeApp.standard()
        runBlocking { app.seed { it.copy(awaitingAccessSlots = setOf(ModuleSlot.PORN)) } }
        compose.setContent {
            nav = rememberNavController()
            NavHost(nav, startDestination = Home) { featureGraph(FeatureContext(nav, app.core)) }
        }
        compose.runOnIdle { nav.currentBackStackEntry!!.savedStateHandle[BlockingAccess.RESULT] = BlockingAccess.APPROVED }
        compose.waitForIdle()
        assertTrue(nav.currentDestination!!.hasRoute(PickApps::class))
        assertEquals(ModuleSlot.PORN, nav.currentBackStackEntry!!.toRoute<PickApps>().slot)
        assertTrue(nav.previousBackStackEntry!!.destination.hasRoute(Home::class))
    }

    @Test fun aDeniedAnswerLeavesHomeAsItIs() {
        val app = FakeApp.standard()
        runBlocking { app.seed { it.copy(awaitingAccessSlots = setOf(ModuleSlot.PORN)) } }
        compose.setContent {
            nav = rememberNavController()
            NavHost(nav, startDestination = Home) { featureGraph(FeatureContext(nav, app.core)) }
        }
        compose.runOnIdle { nav.currentBackStackEntry!!.savedStateHandle[BlockingAccess.RESULT] = BlockingAccess.DENIED }
        compose.waitForIdle()
        assertTrue(nav.currentDestination!!.hasRoute(Home::class))
    }
}
