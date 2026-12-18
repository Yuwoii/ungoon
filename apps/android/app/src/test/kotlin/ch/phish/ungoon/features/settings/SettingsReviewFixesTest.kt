package ch.phish.ungoon.features.settings

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.performTextInput
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavHostController
import androidx.navigation.compose.rememberNavController
import androidx.navigation.toRoute
import ch.phish.ungoon.R
import ch.phish.ungoon.app.LoggoutShell
import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.features.modules.ModuleDetail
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

/** The findings of the review of the settings package. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class SettingsReviewFixesTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var nav: NavHostController
    private val restoration by lazy { StateRestorationTester(compose) }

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

    @Test fun noRepairsThisMonthHidesTheLine() {
        show(FakeApp.standard(paired = false)) { navigate(ProtectionStatusInfo) }
        node(R.string.android_usage_title)
        compose.onNodeWithText(text(R.string.settings_repairs_this_month, "0")).assertDoesNotExist()
    }

    @Test fun aFailingModuleOffersToPickItsAppsAgain() {
        val app = runBlocking {
            FakeApp().apply {
                // Nothing of what was picked is installed any more: Gaming needs its apps picked again.
                seedModules(listOf(Module(ModuleSlot.SOCIAL, targets = FakeApp.targets("com.example.photos")), Module(ModuleSlot.GAMING, targets = FakeApp.targets("com.example.gone"))))
                core.lifecycle.refresh()
            }
        }
        show(app) { navigate(ProtectionStatusInfo) }
        val buttons = compose.onAllNodesWithText("Pick Gaming apps again", substring = true)
        buttons.onLast().performScrollTo().performClick()
        compose.waitForIdle()
        assertTrue(nav.currentDestination!!.hasRoute(ModuleDetail::class))
        assertEquals(ModuleSlot.GAMING.code, nav.currentBackStackEntry!!.toRoute<ModuleDetail>().slotCode)
    }

    @Test fun backOnTheTakeoverIsNotNow() {
        val app = FakeApp.standard(paired = false)
        app.blocking.setPermissions(BlockingPermissions(usageAccess = false, overlay = true))
        show(app)
        compose.runOnIdle { app.core.access.openTakeover() }
        compose.waitForIdle()
        node(R.string.common_turn_back_on)
        compose.runOnIdle { compose.activity.onBackPressedDispatcher.onBackPressed() }
        compose.waitForIdle()
        assertNull(app.core.access.state.value.takeover)
        assertTrue(app.core.device.snapshot!!.isTakeoverOwed.not())
    }

    @Test fun anEmptyNameCannotBeSavedAndIsNotCalledAFailedSave() {
        show(FakeApp.standard()) { navigate(Account) }
        tap(R.string.common_name)
        val field = compose.onNode(hasSetTextAction())
        field.performTextClearance()
        field.performTextInput("   ")
        compose.onNodeWithText(text(R.string.common_save)).assertIsNotEnabled()
        compose.onNodeWithText(text(R.string.common_couldnt_save_it_try_again)).assertDoesNotExist()
    }

    @Test fun privacyListsTheContact() {
        show(FakeApp.standard(paired = false)) { navigate(PrivacyInfo) }
        node(R.string.settings_contact)
        compose.onNodeWithText(text(R.string.settings_android_contact_address)).performScrollTo()
    }

    @Test fun theDeletedNoticeSurvivesARotation() {
        val app = FakeApp.standard()
        show(app) { navigate(Account) }
        tap(R.string.settings_delete_account)
        compose.onNodeWithText(text(R.string.settings_delete_everything)).performClick()
        compose.waitForIdle()
        node(R.string.settings_your_account_is_being_deleted)
        restoration.emulateSavedInstanceStateRestore()
        compose.waitForIdle()
        node(R.string.settings_your_account_is_being_deleted)
    }
}
