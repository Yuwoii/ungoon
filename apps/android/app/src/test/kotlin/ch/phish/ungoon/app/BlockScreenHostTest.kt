package ch.phish.ungoon.app

import android.app.Application
import androidx.test.core.app.ApplicationProvider
import ch.phish.ungoon.features.unlock.UnlockBlockScreenHost
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The engine's two windows (overlay and block activity) show the unlock feature's S1 … S3, through the graph. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = Application::class)
class BlockScreenHostTest {
    @Test fun theEngineGetsTheUnlockFeaturesBlockScreen() {
        val app = ApplicationProvider.getApplicationContext<Application>()
        ClientChoice(app).isFake = true // no keystore, no server
        val graph = AppGraph(app)
        assertTrue(graph.blockScreenHost is UnlockBlockScreenHost)
    }
}
