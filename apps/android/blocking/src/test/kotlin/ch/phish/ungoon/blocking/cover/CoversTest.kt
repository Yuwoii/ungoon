package ch.phish.ungoon.blocking.cover

import android.app.Application
import android.content.Intent
import android.os.Looper
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.view.inspector.WindowInspector
import androidx.compose.runtime.Composable
import ch.phish.ungoon.blocking.api.BlockScreenHost
import ch.phish.ungoon.blocking.api.BlockScreenHostOwner
import ch.phish.ungoon.blocking.api.BlockScreenRequest
import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.blocking.api.BlockedApp
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.util.concurrent.TimeUnit

internal class HostApp : Application(), BlockScreenHostOwner {
    val taps = mutableListOf<BlockScreenTap>()
    var answer: () -> Intent? = { null }

    /** The way to a button without drawing: what the content was given. */
    var press: ((BlockScreenTap) -> Unit)? = null
    override val blockScreenHost = object : BlockScreenHost {
        @Composable
        override fun BlockScreen(request: BlockScreenRequest, onTap: (BlockScreenTap) -> Unit) {
            press = onTap
        }

        override fun onTap(tap: BlockScreenTap): Intent? {
            taps += tap
            return answer()
        }
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(application = HostApp::class)
class CoversTest {
    private val app = RuntimeEnvironment.getApplication() as HostApp
    private var isPinned = false
    private var closes = 0
    private val covers = Covers(app, { isPinned }, { null }, {})
        .also { it.onClose = { closes++ } }
    private val request = BlockScreenRequest(BlockedApp("com.example.photos", ModuleSlot.SOCIAL, Level.NUDGE))
    private val second = BlockScreenTap.Second(ModuleSlot.SOCIAL, "com.example.photos")

    private fun idle(ms: Long = 0) = shadowOf(Looper.getMainLooper()).idleFor(ms, TimeUnit.MILLISECONDS)

    private fun show() {
        covers.show(request, isAfresh = false)
        idle()
    }

    /** The only window of this process. */
    private fun overlayView(): View = WindowInspector.getGlobalWindowViews().single()

    private fun started(): List<Intent> = generateSequence { shadowOf(app).nextStartedActivity }.toList()

    @Test
    fun `overlay and activity come together, and the intent says nothing about the app`() {
        show()
        assertTrue(covers.state.isOverlayShown)
        val intent = started().single()
        assertEquals(BlockActivity::class.java.name, intent.component?.className)
        assertNull(intent.extras)
        assertNull(intent.data)
        assertTrue(intent.flags and Intent.FLAG_ACTIVITY_NEW_TASK != 0)
    }

    /** Starting the one in front again does not put a chat bubble away (recorded on API 37); a new one does. */
    @Test
    fun `an app above our activity gets a new activity, any other start keeps the one there is`() {
        show()
        assertEquals(0, started().single().flags and Intent.FLAG_ACTIVITY_CLEAR_TASK)
        covers.retryActivity(request, isAfresh = false)
        idle()
        assertEquals(0, started().single().flags and Intent.FLAG_ACTIVITY_CLEAR_TASK)
        covers.retryActivity(request, isAfresh = true)
        idle()
        assertTrue(started().single().flags and Intent.FLAG_ACTIVITY_CLEAR_TASK != 0)
    }

    @Test
    fun `close goes home, tells the loop, and the overlay never outlives it for long`() {
        show()
        started()
        covers.closeTapped()
        assertEquals(1, closes)
        assertTrue(started().single().hasCategory(Intent.CATEGORY_HOME))
        assertTrue(app.taps.single() is BlockScreenTap.Close)
        // The home screen never reported itself: out anyway.
        idle(2_000)
        assertFalse(covers.state.isOverlayShown)
    }

    @Test
    fun `while an app is pinned the cover stays, only unpinning helps`() {
        show()
        isPinned = true
        covers.closeTapped()
        idle(5_000)
        assertTrue(covers.state.isOverlayShown)
        isPinned = false
        covers.closeTapped()
        idle(2_000)
        assertFalse(covers.state.isOverlayShown)
    }

    @Test
    fun `the app's own screen opens, and only once`() {
        app.answer = { Intent().setClassName(app.packageName, "ch.phish.ungoon.Pause") }
        show()
        started()
        val press = checkNotNull(app.press)
        press(second)
        press(second)
        assertEquals("ch.phish.ungoon.Pause", started().single().component?.className)
        assertEquals(1, app.taps.size)
        assertEquals(0, closes)
        idle(2_000)
        assertFalse(covers.state.isOverlayShown)
    }

    @Test
    fun `an intent that another app could answer is not started`() {
        app.answer = { Intent(Intent.ACTION_VIEW) }
        show()
        started()
        checkNotNull(app.press)(second)
        assertTrue(started().single().hasCategory(Intent.CATEGORY_HOME))
    }

    @Test
    fun `a fault in the app's code still leads out`() {
        app.answer = { error("boom") }
        show()
        started()
        checkNotNull(app.press)(second)
        assertTrue(started().single().hasCategory(Intent.CATEGORY_HOME))
    }

    @Test
    fun `no overlay without the service`() {
        show()
        covers.serviceEnded()
        idle()
        assertFalse(covers.state.isOverlayShown)
    }

    @Test
    fun `the overlay takes every touch, the back key and the whole display`() {
        show()
        val view = overlayView()
        val params = view.layoutParams as WindowManager.LayoutParams
        assertEquals(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, params.type)
        val passes = WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
        assertEquals(0, params.flags and passes)
        assertTrue(view.isClickable)
        started()
        view.dispatchKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_BACK))
        assertTrue(started().single().hasCategory(Intent.CATEGORY_HOME))
    }
}
