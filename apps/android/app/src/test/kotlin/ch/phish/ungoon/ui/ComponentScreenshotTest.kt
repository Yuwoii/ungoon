package ch.phish.ungoon.ui

import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.LayoutDirection
import ch.phish.ungoon.ui.gallery.GallerySample
import ch.phish.ungoon.ui.gallery.Words
import ch.phish.ungoon.ui.gallery.gallerySamples
import com.github.takahirom.roborazzi.ExperimentalRoborazziApi
import com.github.takahirom.roborazzi.RoborazziOptions
import com.github.takahirom.roborazzi.RoborazziTaskType
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Every gallery sample as a picture, compared with src/test/screenshots on each test run. Tolerance: a pixel counts as
 * changed above 0.7 % colour distance (Roborazzi's default), and at most [MAX_CHANGED_PIXELS] pixels may change. An
 * absolute number, not a share: one dot of a level is less than 0.1 % of a picture.
 *
 * After a wanted change: `scripts/android/gradle.sh :app:recordRoborazziDebug`, look at the pictures, commit them.
 * Differences are written to build/reports/screenshots.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = PHONE)
class ComponentScreenshotTest(private val shot: Shot) {
    // Before the activity starts: the font size, and a tall window for parts so that nothing is cut off.
    @get:Rule(order = 0) val window = WindowRule(shot.look.fontScale, tall = !shot.sample.fullScreen)

    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun matchesTheReference() {
        compose.setContent { SampleFrame(shot.sample, shot.look) }
        compose.onNodeWithTag(FRAME_TAG).captureRoboImage("src/test/screenshots/${shot}.png", screenshotOptions)
    }

    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun shots(): List<Shot> = gallerySamples.flatMap { sample -> Look.of(sample).map { Shot(sample, it) } }
    }
}

class Shot(val sample: GallerySample, val look: Look) {
    override fun toString() = "${sample.name}-${look.suffix}"
}

enum class Look(
    val suffix: String,
    val german: Boolean = false,
    val dark: Boolean = false,
    val fontScale: Float = 1f,
    val rightToLeft: Boolean = false,
) {
    Light("light"),
    Dark("dark", dark = true),
    German("de", german = true),
    Large("de-200", german = true, fontScale = 2f),
    RightToLeft("rtl", rightToLeft = true);

    companion object {
        private val mirrored = setOf("home", "module-rows", "signals", "rows", "countdown", "block-screen")

        fun of(sample: GallerySample) = entries.filter { it != RightToLeft || sample.name in mirrored }
    }
}

@Composable
fun SampleFrame(sample: GallerySample, look: Look) {
    val direction = if (look.rightToLeft) LayoutDirection.Rtl else LayoutDirection.Ltr
    CompositionLocalProvider(LocalLayoutDirection provides direction) {
        GroundFrame(look.dark, sample.fullScreen) { sample.content(Words(look.german)) }
    }
}

/** Drawing is the same on every machine (Robolectric brings its own renderer), so this only forgives rounding. */
private const val MAX_CHANGED_PIXELS = 8

/** A plain test run compares, so nobody can forget it; only the record task writes pictures. */
@OptIn(ExperimentalRoborazziApi::class)
val screenshotOptions = RoborazziOptions().let { fromGradle ->
    fromGradle.copy(
        taskType = if (fromGradle.taskType == RoborazziTaskType.None) RoborazziTaskType.Verify else fromGradle.taskType,
        compareOptions = RoborazziOptions.CompareOptions(
            outputDirectoryPath = "build/reports/screenshots",
            resultValidator = { it.pixelDifferences <= MAX_CHANGED_PIXELS },
        ),
    )
}
