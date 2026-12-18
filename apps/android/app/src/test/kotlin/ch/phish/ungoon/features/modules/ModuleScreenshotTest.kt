package ch.phish.ungoon.features.modules

import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import ch.phish.ungoon.core.rules.DayOutcome
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.StreakDay
import ch.phish.ungoon.ui.components.LoggoutScreen
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.FRAME_TAG
import ch.phish.ungoon.ui.GroundFrame
import ch.phish.ungoon.ui.PHONE
import ch.phish.ungoon.ui.screenshotOptions
import com.github.takahirom.roborazzi.captureRoboImage
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * The module screens with the fake app, as pictures: light, dark, German, German at 200 %. Compared with
 * src/test/screenshots on every run; `:app:recordRoborazziDebug` writes them after a wanted change.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = PHONE)
class ModuleScreenshotTest(private val screen: Screen, private val look: ModuleLook) {
    @get:Rule(order = 0) val window = object : ExternalResource() {
        override fun before() {
            if (look.german) RuntimeEnvironment.setQualifiers("de")
            RuntimeEnvironment.setQualifiers("+h2000dp")
            RuntimeEnvironment.setFontScale(look.fontScale)
        }
    }

    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun matchesTheReference() {
        val app = FakeApp.standard()
        screen.prepare(app)
        compose.mainClock.autoAdvance = false
        compose.setContent { GroundFrame(look.dark, fullScreen = true) { screen.content(app.core) } }
        compose.mainClock.advanceTimeBy(FRAMES)
        compose.onNodeWithTag(FRAME_TAG).captureRoboImage("src/test/screenshots/modules-${screen.id}-${look.suffix}.png", screenshotOptions)
    }

    companion object {
        /** Enough for the apps and icons that load in the background, not for a ticking clock to matter. */
        private const val FRAMES = 500L

        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}-{1}")
        fun shots(): List<Array<Any>> = Screen.entries.flatMap { screen -> ModuleLook.entries.map { arrayOf(screen, it) } }
    }
}

enum class ModuleLook(val suffix: String, val german: Boolean = false, val dark: Boolean = false, val fontScale: Float = 1f) {
    Light("light"),
    Dark("dark", dark = true),
    German("de", german = true),
    Large("de-200", german = true, fontScale = 2f),
    ;

    override fun toString() = suffix
}

private val none = {}

enum class Screen(val id: String, val prepare: (FakeApp) -> Unit = {}, val content: @Composable (AppCore) -> Unit) {
    HOME("home", content = { HomeScreen(it, homeActions) }),
    HOME_NOT_COVERED(
        "home-not-covered",
        prepare = { it.blocking.setNotCovered(setOf(NotCoveredReason.NOT_WATCHING, NotCoveredReason.BLOCK_SCREEN_REFUSED)) },
        content = { HomeScreen(it, homeActions) },
    ),
    HOME_START("home-start", prepare = { runBlocking { it.seedModules(emptyList()) } }, content = { HomeScreen(it, homeActions) }),
    DETAIL("detail", content = { ModuleDetailScreen(it, ModuleSlot.GAMBLING, detailActions) }),
    LEVEL("level", content = { LevelScreen(it, ModuleSlot.GAMING, none, none, none, none) }),
    GATE_COMMIT("gate-commit", content = { core ->
        val gaming = core.device.snapshot!!.module(ModuleSlot.GAMING)!!
        val proposed = gaming.copy(level = Level.NUDGE)
        GateScreen(core, GateModel(core, GateRequest(gaming, proposed, core.modules.gate(proposed)!!)), none, none, none)
    }),
    GATE_LOCKDOWN("gate-lockdown", content = { core ->
        val porn = core.device.snapshot!!.module(ModuleSlot.PORN)!!
        val proposed = porn.copy(level = Level.COMMIT)
        GateScreen(core, GateModel(core, GateRequest(porn, proposed, core.modules.gate(proposed)!!)), none, none, none)
    }),
    LOCK("lock", content = { LockPeriodScreen(it, ModuleSlot.SOCIAL, none, none, none) }),
    PICKER("picker", content = { PickAppsScreen(it, ModuleSlot.SOCIAL, none, {}, none) }),
    WEBSITES("websites", content = { WebsitesScreen(it, ModuleSlot.PORN, none, none, none) }),
    HOME_SUPPORTER(
        "home-supporter",
        prepare = { runBlocking { it.seedModules(emptyList()); it.befriend("Jo"); it.core.partners.refresh() } },
        content = { HomeScreen(it, homeActions) },
    ),
    STREAKS(
        "streaks",
        prepare = { app ->
            val today = app.calendar.day(app.clock.wall)
            val days = (1..20).map { back ->
                val outcome = when (back % 7) { 3 -> DayOutcome.BROKEN; 5 -> DayOutcome.ASSISTED; else -> DayOutcome.CLEAN }
                StreakDay(today.adding(days = -back), outcome)
            }
            runBlocking { app.seed { it.copy(streakDays = mapOf(ModuleSlot.GAMING to days)) } }
        },
        content = { StreakHistoryScreen(it, ModuleSlot.GAMING, none, none) },
    ),
    O6(
        "o6-protected",
        content = { core ->
            val o6 = remember {
                FirstProtection(core, Module(ModuleSlot.CUSTOM_1, targets = FakeApp.targets("com.example.blocks")), null)
                    .also { runBlocking { it.run() } }
            }
            LoggoutScreen(title = "", help = null) {
                FirstProtectionContent(core, o6, "Custom 1", none, FirstProtectionLinks(hasPartner = false, none, none))
            }
        },
    ),
    ADD("add", content = { AddModuleScreen(it, none, {}, none, none, none, AddModuleDraft()) }),
    ;

    override fun toString() = id
}

private val homeActions = HomeActions(none, none, {}, {}, {}, {}, none, none, {}, {}, none)
private val detailActions = DetailActions(none, none, none, none, none, none, none, none, none)
