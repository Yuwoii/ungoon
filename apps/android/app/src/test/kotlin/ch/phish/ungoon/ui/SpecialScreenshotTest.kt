package ch.phish.ungoon.ui

import android.graphics.drawable.AdaptiveIconDrawable
import androidx.activity.ComponentActivity
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.gallery.gallerySamples
import ch.phish.ungoon.ui.theme.LoggoutTheme
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The icons, and places where room is tightest: the block screen on its side, module rows on small phones. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = PHONE)
class SpecialScreenshotTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private fun capture(name: String) =
        compose.onNodeWithTag(FRAME_TAG).captureRoboImage("src/test/screenshots/$name.png", screenshotOptions)

    @Test fun icons() {
        compose.setContent {
            GroundFrame(dark = false, fullScreen = false) {
                Row(
                    Modifier.background(LoggoutTheme.colors.fill),
                    Arrangement.spacedBy(16.dp),
                ) {
                    val launcher = ContextCompat.getDrawable(compose.activity, R.mipmap.ic_launcher) as AdaptiveIconDrawable
                    Canvas(Modifier.size(108.dp)) {
                        drawIntoCanvas {
                            launcher.setBounds(0, 0, size.width.toInt(), size.height.toInt())
                            launcher.draw(it.nativeCanvas)
                        }
                    }
                    Icon(painterResource(R.drawable.ic_notification), null, Modifier.size(24.dp))
                    Icon(painterResource(R.drawable.ic_notification), null, Modifier.size(72.dp))
                }
            }
        }
        capture("icons")
    }

    @Test @Config(qualifiers = "en-w740dp-h360dp-land-hdpi") fun blockScreenOnItsSide() = blockScreen("block-screen-land", Look.German)

    @Test @Config(qualifiers = "en-w740dp-h360dp-land-hdpi", fontScale = 2f)
    fun blockScreenOnItsSideWithLargeText() = blockScreen("block-screen-land-200", Look.Large)

    private fun blockScreen(name: String, look: Look) = sample("block-screen", name, look)

    /** Where the parts of a module row just do not fit side by side. */
    @Test @Config(qualifiers = "en-w320dp-h3000dp-hdpi", fontScale = 1.3f)
    fun moduleRowsOnASmallPhone() = sample("module-rows", "module-rows-de-320-130", Look.German)

    @Test @Config(qualifiers = "en-w360dp-h3000dp-hdpi", fontScale = 1.3f)
    fun moduleRowsWithSlightlyLargerText() = sample("module-rows", "module-rows-de-130", Look.German)

    private fun sample(sample: String, name: String, look: Look) {
        compose.setContent { SampleFrame(gallerySamples.first { it.name == sample }, look) }
        capture(name)
    }
}
