package ch.phish.ungoon.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.Spacing
import org.junit.rules.ExternalResource
import org.robolectric.RuntimeEnvironment

const val PHONE = "en-w360dp-h740dp-hdpi"
const val FRAME_TAG = "frame"

/** Sets the window and the font size before the activity of the Compose rule starts. */
class WindowRule(private val fontScale: Float, private val tall: Boolean, private val width: Int? = null) :
    ExternalResource() {
    override fun before() {
        if (width != null) RuntimeEnvironment.setQualifiers("+w${width}dp")
        if (tall) RuntimeEnvironment.setQualifiers("+h3000dp")
        RuntimeEnvironment.setFontScale(fontScale)
    }
}

/** A sample on the app's ground. Parts take the height they need, screens fill the window. */
@Composable
fun GroundFrame(dark: Boolean, fullScreen: Boolean, reducedMotion: Boolean = true, content: @Composable () -> Unit) {
    LoggoutTheme(darkTheme = dark, highContrast = false, reducedMotion = reducedMotion) {
        if (fullScreen) {
            Box(Modifier.testTag(FRAME_TAG)) { content() }
        } else {
            Box(
                Modifier.testTag(FRAME_TAG).fillMaxWidth().background(LoggoutTheme.colors.ground).padding(Spacing.m),
            ) { content() }
        }
    }
}
