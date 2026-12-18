package ch.phish.ungoon.features.unlock

import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.ViewModelStore
import androidx.lifecycle.ViewModelStoreOwner
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.viewmodel.compose.LocalViewModelStoreOwner
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.NavHostController
import androidx.navigation.NavDestination.Companion.hasRoute
import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.features.help.closeHelp
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.ui.PHONE
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.state.runtime
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.Duration

/** Lifecycle, rebuilds and navigation of the S screens: what review found missing. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = PHONE)
class UnlockLifeTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val app = FakeApp.standard()
    private val core = app.core

    private fun themed(content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(LocalClockRuns provides false) { LoggoutTheme(darkTheme = false) { content() } }
    }

    /** A screen's own lifecycle, moved by the test. */
    private class Screen : LifecycleOwner {
        val registry = LifecycleRegistry.createUnsafe(this)
        override val lifecycle: Lifecycle get() = registry
    }

    @Test fun pollingStopsInTheBackgroundAndReadsOnceOnReturn() {
        val screen = Screen().apply { registry.currentState = Lifecycle.State.RESUMED }
        var reads = 0
        var polls = 0
        compose.mainClock.autoAdvance = false
        compose.setContent {
            CompositionLocalProvider(LocalLifecycleOwner provides screen) {
                OnEachResume { reads++ }
                PollWhileResumed(enabled = true, millis = 5_000) { polls++ }
            }
        }
        compose.mainClock.advanceTimeBy(11_000)
        assertEquals(1, reads)
        assertEquals(2, polls)
        compose.runOnIdle { screen.registry.currentState = Lifecycle.State.CREATED }
        compose.mainClock.advanceTimeBy(60_000)
        assertEquals("no server reads in the background", 2, polls)
        compose.runOnIdle { screen.registry.currentState = Lifecycle.State.RESUMED }
        compose.mainClock.advanceTimeBy(100)
        assertEquals(2, reads)
    }

    /**
     * e2e a3: the poll's read finds "approved" and stores it, S9 stops polling, and the poll must still finish the
     * check: the approval is applied while S9 stays in front (iOS: `checkUnlockRequest` applies in the same call).
     */
    @Test fun anApprovalFoundByThePollOpensWhileS9StaysInFront() {
        val screen = Screen().apply { registry.currentState = Lifecycle.State.RESUMED }
        runBlocking { assertTrue(AskPartnerModel(core, ModuleSlot.PORN).send()) }
        val model = UnlockStatusModel(core, ModuleSlot.PORN)
        compose.mainClock.autoAdvance = false
        compose.setContent {
            CompositionLocalProvider(LocalLifecycleOwner provides screen) {
                LoggoutTheme(darkTheme = false) { UnlockStatusScreen(core, model, UnlockStatusExits({}, {}, {}, {}, {})) }
            }
        }
        compose.mainClock.advanceTimeBy(1_000)
        assertEquals("S9-Waiting", model.stateId(core.device.now()))
        // Each read of the server takes a moment, as on a phone: the screen draws again in between.
        app.partners.duringUnlockRead = { kotlinx.coroutines.delay(300) }
        app.partners.answerMine(core.unlocks.request(ModuleSlot.PORN)!!.id, isApproved = true, minutes = 5)
        repeat(30) { compose.mainClock.advanceTimeBy(500) }
        assertEquals("S9-Active", model.stateId(core.device.now()))
        assertEquals(null, model.problem)
    }

    @Test fun theModelOutlivesARebuildOfTheScreen() {
        val store = object : ViewModelStoreOwner {
            override val viewModelStore = ViewModelStore()
        }
        var shown by mutableStateOf(true)
        val seen = mutableListOf<AskPartnerModel>()
        compose.setContent {
            CompositionLocalProvider(LocalViewModelStoreOwner provides store) {
                if (shown) seen += rememberScreenModel("porn") { AskPartnerModel(core, ModuleSlot.PORN) }
            }
        }
        compose.runOnIdle { shown = false }
        compose.runOnIdle { shown = true }
        compose.waitForIdle()
        assertSame(seen.first(), seen.last())
    }

    @Test fun s10DoneStaysDoneAfterARotation() {
        core.blockScreens.tapped(BlockScreenTap.Second(ModuleSlot.SOCIAL, "com.example.photos"))
        val tester = StateRestorationTester(compose)
        tester.setContent(
            themed {
                val model = rememberScreenModel("social") { NudgePauseModel(core, ModuleSlot.SOCIAL) }
                NudgePauseScreen(core, model, {}, {})
            },
        )
        app.clock.advance(Duration.ofSeconds(8))
        tester.emulateSavedInstanceStateRestore() // draws again with the new time
        compose.onNodeWithContentDescription("Open for 10 minutes").performClick()
        compose.onNodeWithText("Social is open until", substring = true).assertExists()
        tester.emulateSavedInstanceStateRestore()
        compose.onNodeWithText("Social is open until", substring = true).assertExists()
        assertEquals(1, core.device.snapshot!!.runtime(ModuleSlot.SOCIAL, core.device.now(), app.calendar).usage.nudgeOpens)
    }

    @Test fun s6DoneStaysDoneAfterARotation() {
        core.blockScreens.tapped(BlockScreenTap.Second(ModuleSlot.GAMING, "com.example.blocks"))
        val tester = StateRestorationTester(compose)
        lateinit var model: CommitReasonModel
        tester.setContent(
            themed {
                model = rememberScreenModel("gaming") { CommitReasonModel(core, ModuleSlot.GAMING) }
                CommitReasonScreen(core, model, {}, {})
            },
        )
        compose.runOnIdle { model.type("ranked match with Tim, then bed") }
        app.clock.advance(Duration.ofSeconds(30))
        tester.emulateSavedInstanceStateRestore() // draws again with the new time
        compose.onNodeWithContentDescription("Open for 10 minutes").performClick()
        compose.onNodeWithText("Gaming is open until", substring = true).assertExists()
        tester.emulateSavedInstanceStateRestore()
        compose.onNodeWithText("Gaming is open until", substring = true).assertExists()
        assertEquals(1, core.device.snapshot!!.runtime(ModuleSlot.GAMING, core.device.now(), app.calendar).usage.commitOpens)
    }

    @Test fun aSendThatEndsWhileTheScreenIsGoneStillShowsS9() {
        var shown by mutableStateOf(true)
        var sent = 0
        lateinit var model: AskPartnerModel
        compose.setContent(
            themed {
                if (shown) {
                    model = rememberScreenModel("porn") { AskPartnerModel(core, ModuleSlot.PORN) }
                    AskPartnerScreen(core, model, {}, {}, { sent++ })
                }
            },
        )
        compose.runOnIdle { shown = false } // rotated while sending
        runBlocking { assertTrue(model.send()) }
        compose.runOnIdle { shown = true }
        compose.waitForIdle()
        assertEquals(1, sent)
    }

    @Test fun systemBackDoesNothingWhileSending() {
        val held = heldApp()
        val model = AskPartnerModel(held.core, ModuleSlot.PORN)
        held.holdStore()
        var left = 0
        compose.setContent(themed { AskPartnerScreen(held.core, model, { left++ }, {}, {}) })
        compose.onNodeWithText("Send").performClick() // the stored part waits, so it stays on its way
        compose.waitForIdle()
        assertEquals(AskPartnerModel.Phase.Sending, model.phase)
        compose.runOnUiThread { compose.activity.onBackPressedDispatcher.onBackPressed() }
        assertFalse(compose.activity.isFinishing)
        assertEquals(0, left)
    }

    private fun navHost(): NavHostController {
        lateinit var nav: NavHostController
        compose.setContent {
            nav = rememberNavController()
            NavHost(nav, startDestination = Home) {
                composable<Home> {}
                composable<GetHelp> {}
                composable<PauseToOpen> {}
            }
        }
        compose.waitForIdle()
        return nav
    }

    private fun NavHostController.helps() = currentBackStack.value.count { it.destination.hasRoute(GetHelp::class) }

    @Test fun getHelpGoesBackToTheX1ItCameFrom() {
        val nav = navHost()
        compose.runOnIdle {
            nav.navigate(GetHelp(ModuleSlot.SOCIAL))
            nav.navigate(PauseToOpen(ModuleSlot.SOCIAL))
            nav.toHelp(ModuleSlot.SOCIAL)
        }
        compose.runOnIdle {
            assertTrue(nav.currentDestination!!.hasRoute(GetHelp::class))
            assertEquals(1, nav.helps())
        }
    }

    @Test fun getHelpFromTheBlockScreenOpensOneX1() {
        val nav = navHost()
        compose.runOnIdle {
            nav.navigate(PauseToOpen(ModuleSlot.SOCIAL))
            nav.toHelp(ModuleSlot.SOCIAL)
        }
        compose.runOnIdle {
            assertTrue(nav.currentDestination!!.hasRoute(GetHelp::class))
            assertEquals(1, nav.helps())
        }
    }

    @Test fun notNowClosesGetHelpToo() {
        val nav = navHost()
        compose.runOnIdle {
            nav.navigate(GetHelp(ModuleSlot.SOCIAL))
            nav.navigate(PauseToOpen(ModuleSlot.SOCIAL))
            nav.closeHelp()
        }
        compose.runOnIdle { assertTrue(nav.currentDestination!!.hasRoute(Home::class)) }
    }

    @Test fun notNowFromTheBlockScreenGoesBackOneStep() {
        val nav = navHost()
        compose.runOnIdle {
            nav.navigate(PauseToOpen(ModuleSlot.SOCIAL))
            nav.closeHelp()
        }
        compose.runOnIdle { assertTrue(nav.currentDestination!!.hasRoute(Home::class)) }
    }

    /** Gate 2 N9: one closeHelp for help and unlock; with nothing under it, it lands on Home. */
    @Test fun closeHelpWithNothingUnderItLandsOnHome() {
        val nav = navHost()
        compose.runOnIdle {
            nav.navigate(PauseToOpen(ModuleSlot.SOCIAL)) { popUpTo(0) }
            nav.closeHelp()
        }
        compose.runOnIdle { assertTrue(nav.currentDestination!!.hasRoute(Home::class)) }
    }
}
