package ch.phish.ungoon.features.unlock

import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import ch.phish.ungoon.ui.FRAME_TAG
import ch.phish.ungoon.ui.GroundFrame
import ch.phish.ungoon.ui.PHONE
import ch.phish.ungoon.ui.screenshotOptions
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.util.TimeZone

/** The looks every S screen is checked in. German at 200 % gets a tall window, so nothing is cut off. */
enum class UnlockLook(val suffix: String, val dark: Boolean = false, val german: Boolean = false, val fontScale: Float = 1f) {
    Light("light"),
    Dark("dark", dark = true),
    German("de", german = true),
    Large("de-200", german = true, fontScale = 2f),
}

/** Language, font size, window and time zone, before the activity starts. */
class UnlockLookRule(private val look: UnlockLook) : ExternalResource() {
    private val zone = TimeZone.getDefault()

    override fun before() {
        TimeZone.setDefault(TimeZone.getTimeZone("Europe/Zurich"))
        if (look.german) RuntimeEnvironment.setQualifiers("+de")
        if (look.fontScale > 1f) RuntimeEnvironment.setQualifiers("+h1600dp")
        RuntimeEnvironment.setFontScale(look.fontScale)
    }

    override fun after() = TimeZone.setDefault(zone)
}

/**
 * Pictures of S1 … S10 in `src/test/screenshots/unlock/`. A plain `testDebugUnitTest` only draws them; they are
 * compared with the stored ones only by `scripts/android/gradle.sh :app:verifyRoborazziDebug`. Record after a wanted
 * change with `:app:recordRoborazziDebug`, then look at the pictures.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = PHONE)
class UnlockScreenshotTest(private val shot: Pair<UnlockScene, UnlockLook>) {
    @get:Rule(order = 0) val look = UnlockLookRule(shot.second)

    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun matchesTheReference() {
        val (scene, look) = shot
        val app = appFor(scene)
        compose.setContent {
            val content = remember { scene.make(app) }
            CompositionLocalProvider(LocalClockRuns provides false) {
                GroundFrame(dark = look.dark, fullScreen = true) { content() }
            }
        }
        compose.onNodeWithTag(FRAME_TAG)
            .captureRoboImage("src/test/screenshots/unlock/${scene.name}-${look.suffix}.png", screenshotOptions)
    }

    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun shots(): List<Pair<UnlockScene, UnlockLook>> =
            (unlockScenes + usedUpScenes).flatMap { scene -> UnlockLook.entries.map { scene to it } }
    }
}
