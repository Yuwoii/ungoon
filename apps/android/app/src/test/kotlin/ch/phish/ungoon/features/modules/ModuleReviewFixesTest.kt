package ch.phish.ungoon.features.modules

import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.test.assertHasNoClickAction
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.semantics.SemanticsActions
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.DayOutcome
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.PendingChange
import ch.phish.ungoon.core.rules.StreakDay
import ch.phish.ungoon.data.state.RepairNotice
import ch.phish.ungoon.features.onboarding.BlockingAccess
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.state.module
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
import java.time.Duration

/** One test (or more) per finding of the two reviews of packet "modules". */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class ModuleReviewFixesTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val opened = mutableListOf<String>()
    private val none = {}

    private fun text(id: Int, vararg values: Any) = compose.activity.getString(id, *values)

    private fun homeActions() = HomeActions(
        help = {}, add = { opened += "add" }, module = {}, streak = {}, pickApps = { opened += "pick ${it.code}" },
        access = {}, protectionInfo = { opened += "info" }, partnerTab = { opened += "partner" },
        friend = {}, request = { opened += "request" }, supporterStart = { opened += "supporter" },
    )

    private fun detailActions() = DetailActions(
        help = none, back = { opened += "back" }, pickApps = { opened += "pick" }, websites = none,
        level = { opened += "level" }, lockPeriod = { opened += "lock" }, pending = none, streak = none,
        protectionInfo = none,
    )

    private fun show(content: @androidx.compose.runtime.Composable () -> Unit) {
        compose.mainClock.autoAdvance = false
        compose.setContent { LoggoutTheme { content() } }
        compose.mainClock.advanceTimeBy(300)
    }

    /** The semantic click: works below the fold too, without scrolling (the clock stands still on purpose). */
    private fun click(label: String) {
        compose.onNodeWithText(label).performSemanticsAction(SemanticsActions.OnClick)
        compose.mainClock.advanceTimeBy(300)
    }

    // O6

    @Test fun addingAModuleEndsInO6Protected() = runBlocking {
        val app = FakeApp.standard()
        app.seedModules(app.standardModules().filter { it.id != ModuleSlot.GAMING })
        val o6 = FirstProtection(app.core, Module(ModuleSlot.GAMING, targets = FakeApp.targets("com.example.blocks")), null)
        o6.run()
        assertEquals(ApplyPhase.Protected, o6.phase)
        assertTrue(app.core.device.snapshot!!.module(ModuleSlot.GAMING)!!.isEnabled)
    }

    @Test fun o6NeverSaysProtectedWithoutAnInstalledApp() = runBlocking {
        val app = FakeApp.standard()
        app.seedModules(app.standardModules().filter { it.id != ModuleSlot.GAMING })
        val o6 = FirstProtection(app.core, Module(ModuleSlot.GAMING, targets = FakeApp.targets("not.installed")), null)
        o6.run()
        assertTrue(o6.phase is ApplyPhase.Partial)
    }

    // Saving rule of the add flow

    @Test fun leavingTheAccessScreenWithoutARefusalSavesNothing() {
        val app = FakeApp.standard()
        runBlocking { app.seedModules(emptyList()) }
        val draft = AddModuleDraft().apply { choose(ModuleSlot.GAMING); step = AddStep.ACCESS }
        draft.take(app.core, BlockingAccess.CANCELLED)
        assertFalse(draft.returned(isApproved = false))
        assertNull(app.core.device.snapshot!!.module(ModuleSlot.GAMING))
    }

    @Test fun aRefusalKeepsTheModuleOffAndWaiting() {
        val app = FakeApp.standard()
        runBlocking { app.seedModules(emptyList()) }
        val draft = AddModuleDraft().apply { choose(ModuleSlot.GAMING); step = AddStep.ACCESS }
        draft.take(app.core, BlockingAccess.DENIED)
        val saved = app.core.device.snapshot!!
        assertEquals(false, saved.module(ModuleSlot.GAMING)?.isEnabled)
        assertTrue(ModuleSlot.GAMING in saved.awaitingAccessSlots)
    }

    @Test fun anApprovalGoesOnToThePicker() {
        val draft = AddModuleDraft().apply { choose(ModuleSlot.GAMING); step = AddStep.ACCESS }
        draft.take(FakeApp.standard().core, BlockingAccess.APPROVED)
        assertTrue(draft.returned(isApproved = false))
        assertEquals(AddStep.PICK, draft.step)
    }

    // M1

    @Test fun startOffersThePartnerAndTheCode() {
        val app = FakeApp.standard()
        runBlocking { app.seedModules(emptyList()) }
        show { HomeScreen(app.core, homeActions()) }
        click(text(R.string.common_add_a_partner))
        click(text(R.string.common_enter_a_code))
        assertEquals(listOf("partner", "supporter"), opened)
    }

    @Test fun supporterRowsSayStateCheckInAndTheAlertLine() {
        val app = FakeApp.standard(paired = false)
        runBlocking {
            app.seedModules(emptyList())
            app.befriend("Jo")
            app.core.partners.refresh()
        }
        show { HomeScreen(app.core, homeActions()) }
        compose.onNodeWithText(text(R.string.common_no_check_in_yet), substring = true).assertExists()
        compose.onNodeWithText(text(R.string.common_youre_alerted_if_theres_no_check_in, "36"), substring = true).assertExists()
        click(text(R.string.modules_want_help_for_yourself_too))
        assertEquals(listOf("add"), opened)
    }

    @Test fun accessOffWithoutModulesShowsTheRedNoticeAndNoStart() {
        val app = FakeApp.standard()
        runBlocking { app.seedModules(emptyList()) }
        app.blocking.setPermissions(ch.phish.ungoon.blocking.api.BlockingPermissions(usageAccess = false, overlay = true))
        runBlocking { app.core.lifecycle.refresh() }
        show { HomeScreen(app.core, homeActions()) }
        compose.onNodeWithText(text(R.string.common_turn_back_on)).assertExists()
        compose.onAllNodesWithText(text(R.string.modules_start)).fetchSemanticsNodes().let { assertTrue(it.isEmpty()) }
    }

    @Test fun theRepairedNoticeNamesTheModuleAndOpensDetails() {
        val app = FakeApp.standard()
        runBlocking { app.seed { it.copy(repairNotice = RepairNotice(setOf(ModuleSlot.GAMING), app.clock.wall)) } }
        show { HomeScreen(app.core, homeActions()) }
        compose.onNodeWithText(
            text(R.string.modules_protection_repaired_s_shield_was_missing_and, text(R.string.common_gaming)),
        ).assertExists()
        click(text(R.string.modules_details))
        assertEquals(listOf("info"), opened)
    }

    // M4

    @Test fun lockdownWithoutAPartnerOffersThreeChoices() {
        val app = FakeApp.standard(paired = false)
        // Lockdown tapped: the tap lives in the screen's view model (survives rotation), so set it there.
        androidx.lifecycle.ViewModelProvider(compose.activity)[EditHolder::class.java].level = Level.LOCKDOWN
        show { LevelScreen(app.core, ModuleSlot.SOCIAL, none, { opened += "lock" }, { opened += "partner" }, none) }
        compose.onNodeWithText(text(R.string.modules_set_a_lock_period)).assertExists()
        click(text(R.string.modules_add_a_partner_first))
        assertEquals(listOf("partner"), opened)
        compose.mainClock.autoAdvance = true
        compose.onNodeWithText(text(R.string.modules_lower_to_commit)).performScrollTo().performClick()
        compose.waitForIdle()
        assertEquals(Level.COMMIT, androidx.lifecycle.ViewModelProvider(compose.activity)[EditHolder::class.java].level)
        compose.onNodeWithText(text(R.string.modules_make_stricter_now)).assertExists()
    }

    // M2

    @Test fun aDroppedChangeIsToldOnceOnM2() {
        val app = FakeApp.standard()
        runBlocking {
            val social = app.core.device.snapshot!!.module(ModuleSlot.SOCIAL)!!
            // Started for an older version of the module: it can never apply and is dropped when it matures.
            val stale = PendingChange(social.copy(level = Level.COMMIT), social.copy(isEnabled = false), app.clock.wall)
            app.seed { it.copy(pending = it.pending.submit(stale)) }
            app.clock.advance(Duration.ofHours(25))
            app.core.modules.applyMatured()
        }
        assertTrue(ModuleSlot.SOCIAL in app.core.modules.matured.value.dropped)
        show { ModuleDetailScreen(app.core, ModuleSlot.SOCIAL, detailActions()) }
        val line = text(R.string.modules_android_change_dropped, text(R.string.common_social))
        compose.onNodeWithText(line).assertExists()
        click(text(R.string.common_ok))
        assertFalse(ModuleSlot.SOCIAL in app.core.modules.matured.value.dropped)
    }

    @Test fun lockedDisablesTurningOffAndTheLevelRow() {
        val app = FakeApp.standard()
        show { ModuleDetailScreen(app.core, ModuleSlot.GAMBLING, detailActions()) }
        val turnOff = text(R.string.modules_turn_off_locked_until, "").trimEnd(')', ' ')
        compose.onNodeWithText(turnOff, substring = true).assertIsNotEnabled()
        // The level row only shows while locked: no tap action at all.
        compose.onNodeWithText(text(R.string.common_lockdown)).assertHasNoClickAction()
    }

    @Test fun lockdownWithoutPartnerOrLockAsksForOne() {
        val app = FakeApp.standard(paired = false)
        show { ModuleDetailScreen(app.core, ModuleSlot.PORN, detailActions()) }
        compose.onNodeWithText(text(R.string.modules_lockdown_without_a_partner_needs_a_lock)).assertExists()
        click(text(R.string.modules_set_lock_period))
        click(text(R.string.common_lower_the_level))
        assertEquals(listOf("lock", "level"), opened)
    }

    @Test fun aPendingChangeCanBeCancelledOnM2() {
        val app = FakeApp.standard()
        val porn = app.core.device.snapshot!!.module(ModuleSlot.PORN)!!
        runBlocking { app.core.modules.startWaiting(porn.copy(level = Level.COMMIT)) }
        show { ModuleDetailScreen(app.core, ModuleSlot.PORN, detailActions()) }
        compose.onNodeWithText(text(R.string.modules_your_partner_was_told), substring = true).assertExists()
        click(text(R.string.modules_cancel_change))
        assertTrue(app.core.device.snapshot!!.pending.bySlot.isEmpty())
    }

    @Test fun m3SavedSaysWhatTheModuleCoversNow() {
        val app = FakeApp.standard()
        show {
            ModuleDetailScreen(app.core, ModuleSlot.SOCIAL, detailActions(), kotlinx.coroutines.flow.MutableStateFlow(2))
        }
        val apps = compose.activity.resources.getQuantityString(R.plurals.modules_n_apps, 2, 2)
        compose.onNodeWithText(text(R.string.modules_saved_now_covers, text(R.string.common_social), apps)).assertExists()
    }

    // M7

    @Test fun cancellingAfterTheWaitStartedShowsTheConfirmation() {
        val app = FakeApp.standard()
        var closed = false
        val porn = app.core.device.snapshot!!.module(ModuleSlot.PORN)!!
        val proposed = porn.copy(level = Level.COMMIT)
        val model = GateModel(app.core, GateRequest(porn, proposed, app.core.modules.gate(proposed)!!))
        show { GateScreen(app.core, model, none, onClose = { closed = true }, onDone = none) }
        click(text(R.string.modules_wait_24_hours))
        click(text(R.string.modules_cancel_change))
        compose.onNodeWithText(text(R.string.modules_change_cancelled_stays_as_it_is, text(R.string.common_porn))).assertExists()
        assertFalse(closed)
    }

    @Test fun askChosenInGetHelpFromTheGateStartsTheAskOnce() {
        val app = FakeApp.standard()
        val porn = app.core.device.snapshot!!.module(ModuleSlot.PORN)!!
        val proposed = porn.copy(level = Level.COMMIT)
        val model = GateModel(app.core, GateRequest(porn, proposed, app.core.modules.gate(proposed)!!))
        assertTrue(model.canAsk)
        val asks = kotlinx.coroutines.flow.MutableStateFlow<String?>(null)
        var helpOpened = 0
        val gateHelp = GateHelp(open = { helpOpened++ }, asks = asks, take = { asks.value = null })
        show {
            androidx.compose.runtime.CompositionLocalProvider(LocalGateHelp provides gateHelp) {
                GateScreen(app.core, model, onHelp = { opened += "plain help" }, onClose = none, onDone = none)
            }
        }
        compose.onNodeWithText(text(R.string.common_get_help)).performSemanticsAction(SemanticsActions.OnClick)
        assertEquals("M7's Get help is the gate's X1", 1, helpOpened)
        assertTrue(opened.isEmpty())
        // X1 "Ask Sam" closed help and left the slot for M7 (GetHelp.GATE_ASK).
        compose.runOnIdle { asks.value = ModuleSlot.PORN.code }
        compose.mainClock.advanceTimeBy(300)
        compose.waitForIdle()
        assertTrue(model.phase is GatePhase.Sent)
        assertNull("read once", asks.value)
        assertEquals(1, app.partners.weakeningPayloads.size)
    }

    @Test fun anAskForAnotherSlotIsIgnored() = runBlocking {
        val app = FakeApp.standard()
        val porn = app.core.device.snapshot!!.module(ModuleSlot.PORN)!!
        val proposed = porn.copy(level = Level.COMMIT)
        val model = GateModel(app.core, GateRequest(porn, proposed, app.core.modules.gate(proposed)!!))
        model.askFromHelp(ModuleSlot.GAMBLING.code)
        assertTrue(model.phase is GatePhase.LockdownChoice)
    }

    // Rotation

    @Test fun thePickedAppsSurviveARecreation() {
        val app = FakeApp.standard()
        val restore = StateRestorationTester(compose)
        restore.setContent { LoggoutTheme { PickAppsScreen(app.core, ModuleSlot.GAMING, none, {}, none) } }
        compose.waitUntil(5_000) { compose.onAllNodesWithText("Example Photos").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("Example Photos").performScrollTo().performClick()
        compose.waitForIdle()
        val photos = compose.onNodeWithText("Example Photos")
        assertEquals(ToggleableState.On, photos.fetchSemanticsNode().config[SemanticsProperties.ToggleableState])
        restore.emulateSavedInstanceStateRestore()
        compose.waitUntil(5_000) { compose.onAllNodesWithText("Example Photos").fetchSemanticsNodes().isNotEmpty() }
        val after = compose.onNodeWithText("Example Photos").fetchSemanticsNode().config
        assertEquals(ToggleableState.On, after[SemanticsProperties.ToggleableState])
    }

    @Test fun anOpenGateSurvivesARecreation() {
        val app = FakeApp.standard()
        val restore = StateRestorationTester(compose)
        compose.mainClock.autoAdvance = false
        restore.setContent { LoggoutTheme { ModuleDetailScreen(app.core, ModuleSlot.SOCIAL, detailActions()) } }
        compose.mainClock.advanceTimeBy(300)
        click(text(R.string.modules_turn_off, text(R.string.common_social)))
        compose.onNodeWithText(text(R.string.modules_keep_it_as_it_is)).assertExists()
        restore.emulateSavedInstanceStateRestore()
        compose.mainClock.advanceTimeBy(300)
        compose.onNodeWithText(text(R.string.modules_keep_it_as_it_is)).assertExists()
    }

    // Privacy of custom labels

    @Test fun everyScreenWithACustomLabelIsPrivate() {
        val app = FakeApp.standard()
        runBlocking {
            app.seedModules(app.standardModules() + Module(ModuleSlot.CUSTOM_1, customLabel = "Shopping"))
        }
        show { LevelScreen(app.core, ModuleSlot.CUSTOM_1, none, none, none, none) }
        val flags = compose.activity.window.attributes.flags
        assertTrue(flags and WindowManager.LayoutParams.FLAG_SECURE != 0)
    }

    @Test fun aPresetModuleScreenStaysShareable() {
        val app = FakeApp.standard()
        show { LevelScreen(app.core, ModuleSlot.GAMING, none, none, none, none) }
        val flags = compose.activity.window.attributes.flags
        assertTrue(flags and WindowManager.LayoutParams.FLAG_SECURE == 0)
    }

    // M10

    @Test fun streakHistoryIsPrivateWithPresetModulesOnly() {
        // It shows the person's own typed reasons: private even without a custom label.
        show { StreakHistoryScreen(FakeApp.standard().core, ModuleSlot.GAMING, none, none) }
        val flags = compose.activity.window.attributes.flags
        assertTrue(flags and WindowManager.LayoutParams.FLAG_SECURE != 0)
    }

    @Test fun streaksWithoutClosedDaysShowTheEmptyState() {
        show { StreakHistoryScreen(FakeApp.standard().core, ModuleSlot.GAMING, none, none) }
        compose.onNodeWithText(text(R.string.modules_no_days_yet)).assertExists()
    }

    @Test fun streaksShowTheDaysAndCounts() {
        val app = FakeApp.standard()
        val today = app.calendar.day(app.clock.wall)
        runBlocking {
            app.seed {
                it.copy(streakDays = mapOf(ModuleSlot.GAMING to listOf(StreakDay(today.adding(days = -1), DayOutcome.CLEAN))))
            }
        }
        show { StreakHistoryScreen(app.core, ModuleSlot.GAMING, none, none) }
        compose.onNodeWithText(text(R.string.modules_now_d_best_d, "1", "1")).assertExists()
        compose.onNodeWithText(text(R.string.modules_last_7_days)).assertExists()
        compose.onNodeWithText(text(R.string.modules_no_reasons_in_the_last_90_days)).assertExists()
    }

}
