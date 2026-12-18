package ch.phish.ungoon.features.partner

import androidx.compose.runtime.Composable
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.rememberNavController
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.featureGraph
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.theme.LoggoutTheme
import org.junit.rules.ExternalResource
import org.robolectric.RuntimeEnvironment
import java.util.TimeZone

/** The whole feature graph with [start] open, as the shell would show it (without the tab bar). */
@Composable
internal fun PartnerHost(core: AppCore, start: Any, dark: Boolean = false, onNav: (NavHostController) -> Unit = {}) {
    val nav = rememberNavController()
    onNav(nav)
    LoggoutTheme(darkTheme = dark, highContrast = false, reducedMotion = true) {
        NavHost(nav, start) { featureGraph(FeatureContext(nav, core)) }
    }
}

/** Language, font size and zone before the activity starts: times in the pictures are the same on every machine. */
class LookRule(private val german: Boolean = false, private val fontScale: Float = 1f) : ExternalResource() {
    private var zone: TimeZone? = null

    override fun before() {
        zone = TimeZone.getDefault()
        TimeZone.setDefault(TimeZone.getTimeZone("Europe/Zurich"))
        if (german) RuntimeEnvironment.setQualifiers("+de")
        RuntimeEnvironment.setFontScale(fontScale)
    }

    override fun after() {
        TimeZone.setDefault(zone)
    }
}
