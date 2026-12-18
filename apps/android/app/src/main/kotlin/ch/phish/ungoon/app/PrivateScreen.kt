package ch.phish.ungoon.app

import android.app.Activity
import android.view.Window
import android.view.WindowManager
import androidx.activity.compose.LocalActivity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import java.util.WeakHashMap

/**
 * For a screen with private words on it (notes, reasons, the partner's code): no screenshot, no picture in the list of
 * recent apps, nothing on a shared screen. Call it first in the screen. Sheets and dialogs opened from it follow.
 *
 * Counted, because during a change of screens both are there.
 */
@Composable
fun PrivateScreen() {
    val activity: Activity = LocalActivity.current ?: return // a preview
    DisposableEffect(activity) {
        val window = activity.window
        PrivateWindows.enter(window)
        onDispose { PrivateWindows.leave(window) }
    }
}

internal object PrivateWindows {
    private val counts = WeakHashMap<Window, Int>()

    fun enter(window: Window) {
        counts[window] = (counts[window] ?: 0) + 1
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    fun leave(window: Window) {
        val left = (counts[window] ?: 0) - 1
        if (left > 0) {
            counts[window] = left
        } else {
            counts.remove(window)
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }
}
