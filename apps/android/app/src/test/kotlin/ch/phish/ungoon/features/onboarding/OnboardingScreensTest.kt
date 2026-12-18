package ch.phish.ungoon.features.onboarding

import androidx.activity.ComponentActivity
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.ui.FRAME_TAG
import ch.phish.ungoon.ui.GroundFrame
import ch.phish.ungoon.ui.PHONE
import ch.phish.ungoon.ui.WindowRule
import ch.phish.ungoon.ui.screenshotOptions
import ch.phish.ungoon.features.signin.SignInActions
import ch.phish.ungoon.features.signin.SignInContent
import ch.phish.ungoon.features.signin.SignInLook
import ch.phish.ungoon.features.signin.SignInState
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.junit.rules.ExternalResource

/** The module name as the app passes it: localized, so German pictures say "Glücksspiel" (Gate 2). */
@Composable
private fun gambling(): String = stringResource(ModuleSlot.GAMBLING.title)

/** The onboarding screens as states, for pictures and checks. Each fills the phone. */
internal val onboardingShots: List<Pair<String, @Composable () -> Unit>> = listOf(
    "o1-page1" to { FirstRunScreen({}) },
    "o1-page2" to { FirstRunScreen({}, pager = rememberPagerState(initialPage = 1) { FIRST_RUN_PAGES }) },
    "o2-prealert" to { AccessScreen(AccessPhase.PreAlert, AccessLook(gambling()), AccessActions()) },
    "o2-usage-still-off" to {
        AccessScreen(
            AccessPhase.Step(AccessStep.USAGE, 1, 4, isOn = false),
            AccessLook(gambling(), mayBeRestricted = true), AccessActions(),
        )
    },
    "o2-battery-samsung" to {
        AccessScreen(AccessPhase.Step(AccessStep.BATTERY, 4, 4), AccessLook(maker = MakerHint.NEVER_SLEEPING), AccessActions())
    },
    "o3-denied" to { AccessScreen(AccessPhase.Denied, AccessLook(gambling()), AccessActions()) },
    "o3-denied-restricted" to {
        AccessScreen(AccessPhase.Denied, AccessLook(gambling(), mayBeRestricted = true), AccessActions())
    },
    "fl09b-nocode" to { SupporterScreen(SupporterState(step = SupporterStep.NO_CODE), SupporterActions()) {} },
    "o3-resume" to { AccessScreen(AccessPhase.Resumed, AccessLook(gambling()), AccessActions()) },
    "fl09b-entry-error" to {
        SupporterScreen(SupporterState(code = "ZZZZZZZZ", error = PartnerError.InvalidCode), SupporterActions()) {}
    },
    "fl09b-confirm" to {
        SupporterScreen(SupporterState(step = SupporterStep.CONFIRM, code = "K7P2XQ9M", inviter = "Alex"), SupporterActions()) {}
    },
    "p2-android" to {
        SupporterScreen(SupporterState(step = SupporterStep.SIGN_IN), SupporterActions()) {
            SignInContent(SignInState(), SignInLook(isGoogleSetUp = false, showsEmailCode = true), SignInActions())
        }
    },
)

enum class OnboardingLook(val suffix: String, val dark: Boolean = false, val german: Boolean = false, val fontScale: Float = 1f) {
    Light("light"),
    Dark("dark", dark = true),
    German("de", german = true),
    Large("de-200", german = true, fontScale = 2f),
}

/** German texts come from values-de: the locale is set before the activity starts. */
class LocaleRule(private val german: Boolean, private val fontScale: Float) : ExternalResource() {
    override fun before() {
        if (german) RuntimeEnvironment.setQualifiers("+de")
        RuntimeEnvironment.setFontScale(fontScale)
    }
}

@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = PHONE)
class OnboardingScreenshotTest(private val name: String, private val look: OnboardingLook) {
    @get:Rule(order = 0) val locale = LocaleRule(look.german, look.fontScale)

    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun matchesTheReference() {
        val content = onboardingShots.toMap().getValue(name)
        compose.setContent { GroundFrame(look.dark, fullScreen = true) { content() } }
        compose.onNodeWithTag(FRAME_TAG).captureRoboImage("src/test/screenshots/$name-${look.suffix}.png", screenshotOptions)
    }

    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}-{1}")
        fun shots(): List<Array<Any>> =
            onboardingShots.flatMap { (name, _) -> OnboardingLook.entries.map { arrayOf<Any>(name, it) } }
    }
}

/** Behaviour and TalkBack: every target 48 dp and named, one button on the pre-alert, pages spoken. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = PHONE)
class OnboardingBehaviorTest {
    @get:Rule(order = 0) val window = WindowRule(2f, tall = true)

    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun o1ExitsAndPagesAreSpoken() {
        val exits = mutableListOf<FirstRunExit>()
        compose.setContent { GroundFrame(false, fullScreen = true) { FirstRunScreen({ exits += it }) } }
        compose.onNodeWithContentDescription("Page 1 of 2").assertExists()
        compose.onNodeWithText("Next").performClick()
        compose.waitForIdle()
        compose.onNodeWithContentDescription("Page 2 of 2").assertExists()
        compose.onNodeWithText("Continue").performClick()
        compose.onNodeWithText("Skip").performClick()
        compose.onNodeWithText("Supporting a friend?").performClick()
        assertEquals(listOf(FirstRunExit.CONTINUE, FirstRunExit.SKIP, FirstRunExit.SUPPORTER), exits)
    }

    @Test fun preAlertHasExactlyOneMainButtonAndGetHelp() {
        var continued = 0
        compose.setContent {
            GroundFrame(false, fullScreen = true) {
                AccessScreen(AccessPhase.PreAlert, AccessLook("Gambling"), AccessActions(continueFromPreAlert = { continued++ }))
            }
        }
        compose.onNodeWithText("Continue").performScrollTo().performClick()
        assertEquals(1, continued)
        compose.onNodeWithText("Get help").assertExists()
        // Back arrow, Get help, Continue: nothing else to press.
        assertEquals(3, compose.onAllNodes(hasClickAction()).fetchSemanticsNodes().size)
    }

    @Test fun reasonComesBeforeTheButtonOnEveryStep() {
        val reasons = mapOf(
            AccessStep.USAGE to "Android then shows",
            AccessStep.OVERLAY to "Lets Loggout put",
            AccessStep.NOTIFICATIONS to "Blocking works without",
            AccessStep.BATTERY to "Some phones stop",
        )
        var step by mutableStateOf(AccessStep.USAGE)
        compose.setContent {
            GroundFrame(false, fullScreen = true) { AccessScreen(AccessPhase.Step(step, 1, 1), AccessLook(), AccessActions()) }
        }
        for ((shown, reason) in reasons) {
            step = shown
            compose.waitForIdle()
            val top = compose.onNodeWithText(reason, substring = true).fetchSemanticsNode().positionInRoot.y
            val label = if (shown == AccessStep.NOTIFICATIONS) "Continue" else "Open the setting"
            val button = compose.onNodeWithText(label).fetchSemanticsNode().positionInRoot.y
            assertTrue("$shown: the reason stands above the button", top < button)
        }
    }

    @Test fun targetsAreLargeEnoughAndNamed() {
        var shot by mutableStateOf(onboardingShots.first())
        compose.setContent { GroundFrame(false, fullScreen = true) { shot.second() } }
        val min = with(compose.density) { 48.dp.roundToPx() }
        for (each in onboardingShots) {
            shot = each
            compose.waitForIdle()
            val nodes = compose.onAllNodes(hasClickAction()).fetchSemanticsNodes()
            val small = nodes.filter { it.size.height < min || it.size.width < min }
            assertTrue("${each.first}: ${small.map { "${it.config.getOrElseNullable(SemanticsProperties.Text) { null }} ${it.size} ${it.boundsInRoot}" }}", small.isEmpty())
            val unnamed = nodes.filter { node ->
                val c = node.config
                c.getOrElseNullable(SemanticsProperties.Text) { null }.isNullOrEmpty() &&
                    c.getOrElseNullable(SemanticsProperties.ContentDescription) { null }.isNullOrEmpty() &&
                    node.children.none { child -> child.config.getOrElseNullable(SemanticsProperties.Text) { null }?.isNotEmpty() == true }
            }
            assertTrue("${each.first}: unnamed ${unnamed.size}", unnamed.isEmpty())
        }
    }

    @Test fun o3HasTheRestrictedSettingHelpOnlyWhenInstalledFromAFile() {
        var restricted by mutableStateOf(true)
        var opened = 0
        compose.setContent {
            GroundFrame(false, fullScreen = true) {
                AccessScreen(AccessPhase.Denied, AccessLook("Gambling", mayBeRestricted = restricted), AccessActions(openAppInfo = { opened++ }))
            }
        }
        compose.onNodeWithText("Restricted setting", substring = true).performScrollTo().performClick()
        compose.onNodeWithText("Open app info", substring = true).performScrollTo().performClick()
        assertEquals(1, opened)
        restricted = false
        compose.waitForIdle()
        compose.onNodeWithText("Restricted setting", substring = true).assertDoesNotExist()
    }

    @Test fun noCodeBackToHomeEndsTheFirstRunNotBack() {
        var home = 0
        var back = 0
        compose.setContent {
            GroundFrame(false, fullScreen = true) {
                SupporterScreen(
                    SupporterState(step = SupporterStep.NO_CODE),
                    SupporterActions(backToHome = { home++ }, leave = { back++ }),
                ) {}
            }
        }
        compose.onNodeWithText("Back to Home").performScrollTo().performClick()
        assertEquals(1 to 0, home to back)
    }

    @Test fun lookingUpACodeDoesNotTalkAboutAnUnlockRequest() {
        compose.setContent {
            GroundFrame(false, fullScreen = true) {
                SupporterScreen(SupporterState(code = "K7P2XQ9M", isWorking = true), SupporterActions()) {}
            }
        }
        compose.onNodeWithText("Checking your request", substring = true).assertDoesNotExist()
        compose.onNode(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Loading…")).assertExists()
    }

    @Test fun googleNotSetUpIsDisabledAndSaysSo() {
        compose.setContent {
            GroundFrame(false, fullScreen = true) {
                SupporterScreen(SupporterState(step = SupporterStep.SIGN_IN), SupporterActions()) {
                    SignInContent(SignInState(), SignInLook(isGoogleSetUp = false, showsEmailCode = false), SignInActions())
                }
            }
        }
        compose.onNodeWithText("Continue with Google").assertIsNotEnabled()
        compose.onNodeWithText("Google sign-in isn't set up", substring = true).assertExists()
        compose.onNodeWithText("Send code").assertDoesNotExist()
    }
}
