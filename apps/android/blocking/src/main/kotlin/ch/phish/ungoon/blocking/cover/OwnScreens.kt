package ch.phish.ungoon.blocking.cover

import android.app.Activity
import android.app.Application
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.Display
import ch.phish.ungoon.core.blocking.visibility.CoverState
import java.lang.ref.WeakReference

/**
 * Which of our own activities is on top of the main display, and since when it is really drawn. The loop treats any of
 * them like the block activity: while one fills the display, no blocked app can be seen behind it, so nothing has to
 * be covered. (Otherwise the block screen would jump over the screen its own button opened.)
 *
 * Written on the main thread, read by the loop.
 */
internal class OwnScreens(private val onFront: (Activity) -> Unit) : Application.ActivityLifecycleCallbacks {
    private var top = WeakReference<Activity>(null)

    @Volatile
    private var isResumed = false

    @Volatile
    private var drawnAt: Long? = null

    fun coverState(isOverlayShown: Boolean) = CoverState(
        isOverlayShown = isOverlayShown,
        isActivityResumed = isResumed,
        activityDrawnAt = drawnAt,
        fillsDisplay = top.get()?.isInMultiWindowMode != true,
    )

    /** One of ours covers the main display right now, for certain. */
    val isCovering: Boolean get() = isResumed && drawnAt != null && top.get()?.isInMultiWindowMode != true

    val isBlockActivityUp: Boolean get() = isResumed && top.get() is BlockActivity

    override fun onActivityResumed(activity: Activity) {
        if (activity is SmallWindowEnder || !activity.isOnMainDisplay()) return
        top = WeakReference(activity)
        isResumed = true
        drawnAt = null
        // `onResume` is only a promise. The first frame that the system took is the proof.
        val root = activity.window.decorView
        root.viewTreeObserver.registerFrameCommitCallback {
            if (top.get() === activity && isResumed) drawnAt = SystemClock.elapsedRealtime()
        }
        root.invalidate()
        onFront(activity)
    }

    override fun onActivityPaused(activity: Activity) {
        if (top.get() === activity) isResumed = false
    }

    override fun onActivityStopped(activity: Activity) {
        if (top.get() === activity) drawnAt = null
    }

    override fun onActivityCreated(activity: Activity, state: Bundle?) = Unit
    override fun onActivityStarted(activity: Activity) = Unit
    override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
    override fun onActivityDestroyed(activity: Activity) = Unit

    private fun Activity.isOnMainDisplay(): Boolean {
        val shown = if (Build.VERSION.SDK_INT >= 30) {
            display
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay
        }
        return (shown?.displayId ?: Display.DEFAULT_DISPLAY) == Display.DEFAULT_DISPLAY
    }
}
