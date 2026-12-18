package ch.phish.ungoon.blocking.cover

import android.content.Context
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.os.Build
import android.view.Display
import android.view.View
import android.view.WindowManager
import android.view.WindowManager.LayoutParams
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.setViewTreeLifecycleOwner
import androidx.savedstate.SavedStateRegistryController
import androidx.savedstate.SavedStateRegistryOwner
import androidx.savedstate.setViewTreeSavedStateRegistryOwner
import ch.phish.ungoon.blocking.EngineLog
import ch.phish.ungoon.blocking.kind

/** One overlay window on the main display. Main thread only. */
internal class OverlayWindow(context: Context) {
    private val windowContext: Context = context.forOverlays()
    private val windows = windowContext.getSystemService(WindowManager::class.java)
    private var root: View? = null
    private var owner: Owner? = null

    val isShown: Boolean get() = root != null

    /** Covers the whole display, status bar included. False = the system refused: the permission is gone. */
    fun cover(content: (Context) -> CoverRoot): Boolean =
        add(content, params(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)) { view ->
            view.viewTreeObserver.registerFrameCommitCallback { EngineLog.write { "ev=overlay_drawn" } }
        }

    /** A small visible window, for starting the service. [onDrawn] when it is really on the screen. */
    fun dot(sizePx: Int, color: Int, onDrawn: () -> Unit): Boolean = add(
        content = { View(it).apply { setBackgroundColor(color) } },
        params = params(sizePx, sizePx).apply {
            flags = flags or LayoutParams.FLAG_NOT_FOCUSABLE or LayoutParams.FLAG_NOT_TOUCH_MODAL
        },
    ) { view ->
        view.viewTreeObserver.registerFrameCommitCallback(onDrawn)
    }

    fun remove() {
        val view = root ?: return
        root = null
        owner?.end()
        owner = null
        try {
            // "Immediate": the window is gone when this returns, not a frame later.
            windows.removeViewImmediate(view)
        } catch (e: RuntimeException) {
            EngineLog.write { "ev=overlay_remove_failed kind=${e.kind}" }
        }
    }

    private fun add(content: (Context) -> View, params: LayoutParams, onAdded: (View) -> Unit): Boolean {
        if (root != null) return true
        val view = content(windowContext)
        val life = Owner()
        view.setViewTreeLifecycleOwner(life)
        view.setViewTreeSavedStateRegistryOwner(life)
        return try {
            windows.addView(view, params)
            root = view
            owner = life
            life.begin()
            onAdded(view)
            true
        } catch (e: RuntimeException) {
            EngineLog.write { "ev=overlay_refused kind=${e.kind}" }
            life.end()
            false
        }
    }

    private fun params(width: Int, height: Int) = LayoutParams(
        width, height, LayoutParams.TYPE_APPLICATION_OVERLAY,
        LayoutParams.FLAG_LAYOUT_IN_SCREEN or LayoutParams.FLAG_LAYOUT_NO_LIMITS or
            LayoutParams.FLAG_HARDWARE_ACCELERATED,
        PixelFormat.OPAQUE,
    ).apply {
        // Seen by the person in no place, only in the system's own dumps.
        title = "LoggoutCover"
        if (Build.VERSION.SDK_INT >= 30) {
            fitInsetsTypes = 0
            layoutInDisplayCutoutMode = LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
        } else {
            layoutInDisplayCutoutMode = LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    private fun Context.forOverlays(): Context {
        val display = getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY)
        val onDisplay = createDisplayContext(display)
        return if (Build.VERSION.SDK_INT >= 30) {
            onDisplay.createWindowContext(LayoutParams.TYPE_APPLICATION_OVERLAY, null)
        } else {
            onDisplay
        }
    }

    /** Compose asks for a lifecycle, which only activities bring along. */
    private class Owner : LifecycleOwner, SavedStateRegistryOwner {
        private val registry = LifecycleRegistry(this)
        private val saved = SavedStateRegistryController.create(this)
        override val lifecycle: Lifecycle get() = registry
        override val savedStateRegistry get() = saved.savedStateRegistry

        init {
            saved.performRestore(null)
            registry.currentState = Lifecycle.State.CREATED
        }

        fun begin() {
            registry.currentState = Lifecycle.State.RESUMED
        }

        fun end() {
            registry.currentState = Lifecycle.State.DESTROYED
        }
    }
}
