package ch.phish.ungoon.features.unlock

import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.compose.LocalLifecycleOwner
import ch.phish.ungoon.fake.FakeApp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.Duration
import java.time.Instant

/** The screen clocks wake nothing while their screen is in the background (the process lives on for blocking). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class ScreenClockTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private class Owner : LifecycleOwner {
        val registry = LifecycleRegistry(this)
        override val lifecycle: Lifecycle get() = registry
    }

    @Test fun theClockStandsStillInTheBackgroundAndIsReadAgainAtTheReturn() {
        val app = FakeApp.standard()
        val owner = Owner().apply { registry.currentState = Lifecycle.State.RESUMED }
        var shown: Instant? = null
        compose.setContent {
            CompositionLocalProvider(LocalLifecycleOwner provides owner) { shown = rememberClock(app.core, 1_000) }
        }
        compose.waitForIdle()
        val start = shown!!
        compose.runOnIdle { owner.registry.currentState = Lifecycle.State.CREATED }
        app.clock.advance(Duration.ofSeconds(5))
        compose.mainClock.advanceTimeBy(5_000)
        compose.waitForIdle()
        assertEquals(start, shown)
        compose.runOnIdle { owner.registry.currentState = Lifecycle.State.RESUMED }
        compose.mainClock.advanceTimeBy(100)
        compose.waitForIdle()
        assertEquals(start + Duration.ofSeconds(5), shown)
    }
}
