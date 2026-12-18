package ch.phish.ungoon.features

import androidx.activity.ComponentActivity
import androidx.annotation.StringRes
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.rememberNavController
import ch.phish.ungoon.R
import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.features.modules.AddModule
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.features.onboarding.BlockingAccess
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.theme.LoggoutTheme
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The add flow (modules) over the real O2 / O3 (onboarding), through the one `BlockingAccess` contract: nothing is
 * stored before apps are picked, except when O3 says a permission was refused (AddModuleFlowStore's saving rule).
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class AddModuleAccessTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var nav: NavHostController

    private fun app(isOn: Boolean) = runBlocking {
        FakeApp(permissions = BlockingPermissions(usageAccess = isOn, overlay = isOn)).apply {
            seedModules(emptyList())
            core.lifecycle.refresh()
        }
    }

    /** Home, then "Add module", then Gaming at its suggested level. */
    private fun addGaming(app: FakeApp) {
        compose.setContent {
            nav = rememberNavController()
            LoggoutTheme { NavHost(nav, Home) { featureGraph(FeatureContext(nav, app.core)) } }
        }
        compose.runOnIdle { nav.navigate(AddModule) }
        compose.waitForIdle()
        tap(R.string.common_gaming)
        tap(R.string.common_continue)
    }

    private fun tap(@StringRes id: Int) {
        compose.onNodeWithText(compose.activity.getString(id)).performScrollTo().performClick()
        compose.waitForIdle()
    }

    private fun isAt(destination: Any) = nav.currentDestination!!.hasRoute(destination::class)

    @Test fun aRefusalOnTheRealAccessScreenKeepsTheModuleOffAndWaiting() {
        val app = app(isOn = false)
        addGaming(app)
        assertTrue(isAt(BlockingAccess()))
        assertNull("nothing is stored before O3", app.core.device.snapshot!!.module(ModuleSlot.GAMING))
        tap(R.string.common_continue) // O2-PreAlert
        tap(R.string.common_not_now) // usage access is required: O3-Denied
        compose.onNodeWithText(compose.activity.getString(R.string.onboarding_a_permission_is_missing)).assertExists()
        val saved = app.core.device.snapshot!!
        assertEquals(false, saved.module(ModuleSlot.GAMING)?.isEnabled)
        assertTrue(ModuleSlot.GAMING in saved.awaitingAccessSlots)
    }

    @Test fun leavingTheRealAccessScreenBeforeARefusalSavesNothing() {
        val app = app(isOn = false)
        addGaming(app)
        assertTrue(isAt(BlockingAccess()))
        compose.runOnIdle { compose.activity.onBackPressedDispatcher.onBackPressed() } // O2: "cancelled"
        compose.waitForIdle()
        assertTrue("the flow ends on Home", isAt(Home))
        assertNull(app.core.device.snapshot!!.module(ModuleSlot.GAMING))
    }

    @Test fun withAccessApprovedTheAddFlowGoesStraightToThePicker() {
        val app = app(isOn = true)
        assertEquals(BlockingAuthorization.APPROVED, app.core.access.state.value.authorization)
        addGaming(app)
        assertTrue("O2 is never opened", isAt(AddModule))
        assertNotEquals(true, nav.currentBackStack.value.any { it.destination.hasRoute(BlockingAccess::class) })
        assertNull("picking comes first", app.core.device.snapshot!!.module(ModuleSlot.GAMING))
    }
}
