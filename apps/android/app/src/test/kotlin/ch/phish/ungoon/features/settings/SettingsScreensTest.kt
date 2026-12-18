package ch.phish.ungoon.features.settings

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavHostController
import androidx.navigation.compose.rememberNavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.LoggoutShell
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.ui.theme.LoggoutTheme
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class SettingsScreensTest {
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

    @Test fun theSettingsTabListsItsRows() {
        show(FakeApp.standard(paired = false)) { navigate(SettingsHome) }
        node(R.string.settings_account)
        node(R.string.settings_protection_status)
        tap(R.string.settings_privacy_and_about)
        assertTrue(nav.currentDestination!!.hasRoute(PrivacyInfo::class))
    }

    @Test fun signedOutTheAccountSaysNothingIsSent() {
        show(FakeApp.standard(paired = false)) { navigate(Account) }
        node(R.string.settings_no_account_nothing_is_sent_to_you, text(R.string.app_name))
    }

    @Test fun deletingTheAccountSignsOutAndErasesTheNotes() {
        val app = FakeApp.standard()
        runBlocking { app.core.journal.setWhy("mine") }
        show(app) { navigate(Account) }
        tap(R.string.settings_delete_account)
        compose.onNodeWithText(text(R.string.settings_delete_everything)).performClick()
        compose.waitForIdle()
        node(R.string.settings_your_account_is_being_deleted)
        assertNull(app.core.people.value.account)
        assertEquals("", app.core.journal.now.whyNote)
    }

    @Test fun signingOutLeavesTheBlocksAlone() {
        val app = FakeApp.standard()
        val before = app.core.device.snapshot!!.modules
        show(app) { navigate(Account) }
        tap(R.string.settings_sign_out)
        node(R.string.common_sign_in_to_pair)
        assertEquals(before, app.core.device.snapshot!!.modules)
    }

    @Test fun notNowClosesTheTakeover() {
        val app = FakeApp.standard(paired = false)
        app.blocking.setPermissions(BlockingPermissions(usageAccess = false, overlay = true))
        show(app)
        compose.runOnIdle { app.core.access.openTakeover() }
        compose.waitForIdle()
        node(R.string.common_turn_back_on)
        tap(R.string.common_not_now)
        assertNull(app.core.access.state.value.takeover)
        assertTrue(nav.currentDestination!!.hasRoute(Home::class))
    }

    /** Before the second check nobody was told: T6 must not say so. TalkBack starts on its title. */
    @Test fun theTakeoverSaysWhatWillHappenAndStartsOnItsTitle() {
        val app = FakeApp.standard()
        app.blocking.setPermissions(BlockingPermissions(usageAccess = false, overlay = true))
        show(app)
        compose.runOnIdle { app.core.access.openTakeover() }
        compose.waitForIdle()
        val name = text(R.string.app_name)
        val partner = app.core.people.value.partnerName!!
        node(R.string.settings_android_access_lost_partner_not_yet, name, partner)
        compose.onNodeWithText(text(R.string.settings_access_lost_partner_told, name, partner)).assertDoesNotExist()
        compose.onNodeWithText(text(R.string.settings_protection_is_off)).assertIsFocused()
    }

    @Test fun eraseEmptiesTheWhyOnThisPhone() {
        val app = FakeApp.standard(paired = false)
        runBlocking { app.core.journal.setWhy("mine") }
        show(app) { navigate(PrivacyInfo) }
        tap(R.string.settings_erase_notes_and_photos_on_this_phone)
        compose.onAllNodesWithText(text(R.string.settings_erase)).onLast().performClick()
        compose.waitForIdle()
        node(R.string.settings_erased_from_this_phone)
        assertEquals("", app.core.journal.now.whyNote)
    }

    @Test fun theProtectionStatusChecksOnRequest() {
        val app = FakeApp.standard(paired = false)
        show(app) { navigate(ProtectionStatusInfo) }
        node(R.string.android_usage_title)
        node(R.string.android_battery_title, text(R.string.app_name))
        // The app checked at its start already, so the button offers to check again.
        tap(R.string.settings_check_again)
        assertFalse(app.core.access.state.value.lastCheck == null)
    }

    @Test fun theLicencesAreReadFromTheApp() {
        val licences = readLicences(compose.activity.assets)
        assertTrue(licences.toString(), licences!!.size >= 2)
    }
}
