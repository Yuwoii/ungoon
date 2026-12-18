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
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.features.modules.ModuleDetail
import ch.phish.ungoon.features.onboarding.BlockingAccess
import ch.phish.ungoon.features.partner.AnswerRequest
import ch.phish.ungoon.features.settings.SettingsHome
import ch.phish.ungoon.features.squad.SquadHome
import ch.phish.ungoon.features.unlock.AskPartner
import ch.phish.ungoon.features.unlock.PauseToOpen
import ch.phish.ungoon.features.unlock.ReasonToOpen
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class FeatureGraphTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var nav: NavHostController

    private fun open(destination: Any) {
        compose.runOnIdle { nav.navigate(destination) }
        compose.waitForIdle()
        assertTrue("$destination", nav.currentDestination!!.hasRoute(destination::class))
    }

    @Test fun everyFeatureIsRegisteredAndArgumentsArrive() {
        compose.setContent {
            nav = rememberNavController()
            NavHost(nav, startDestination = Home) { featureGraph(FeatureContext(nav, FakeApp.standard().core)) }
        }
        listOf(
            BlockingAccess(ModuleSlot.PORN), ModuleDetail(ModuleSlot.SOCIAL), AskPartner(ModuleSlot.GAMBLING),
            AnswerRequest("a-request"), SquadHome, PauseToOpen(ModuleSlot.SOCIAL), SettingsHome, GetHelp(),
        ).forEach(::open)
        assertNull(nav.currentBackStackEntry!!.toRoute<GetHelp>().slot)
        open(ReasonToOpen(ModuleSlot.CUSTOM_2))
        assertEquals(ModuleSlot.CUSTOM_2, nav.currentBackStackEntry!!.toRoute<ReasonToOpen>().slot)
        assertNull(ModuleDetail("from a newer version").slot)
    }
}
