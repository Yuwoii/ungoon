package ch.phish.ungoon.blocking.cover

import android.app.Activity
import android.app.PictureInPictureParams
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import ch.phish.ungoon.blocking.Engine
import ch.phish.ungoon.blocking.EngineLog
import ch.phish.ungoon.blocking.kind

/**
 * Ends another app's picture-in-picture window. No app may close it, but a phone shows only **one** at a time: this
 * see-through screen becomes a small window itself, the system puts the other one away, and then this one is gone
 * too. Unlike opening the app, it also reaches a player that is a screen of its own, and shows nothing of the app.
 *
 * It cannot choose: whatever app has the small window loses it, also a video call or a map. So the loop only asks for
 * it when the blocked app is proven to have one (then no other app can): paused over the home screen, or still there
 * under our drawn block screen.
 *
 * Where it does not work (the person switched picture-in-picture off for us, an app is pinned, a system with several
 * such windows) nothing happens, and the loop goes on with the next way.
 */
internal class SmallWindowEnder : Activity() {
    private val main = Handler(Looper.getMainLooper())

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        // Whatever happens, it never stays.
        main.postDelayed(::finishAndRemoveTask, MAX_MS)
    }

    override fun onResume() {
        super.onResume()
        val isEntering = try {
            !isInPictureInPictureMode && enterPictureInPictureMode(PictureInPictureParams.Builder().build())
        } catch (e: RuntimeException) {
            EngineLog.write { "ev=ender_failed kind=${e.kind}" }
            false
        }
        EngineLog.write { "ev=ender entering=$isEntering" }
        if (!isEntering) finishAndRemoveTask()
    }

    override fun onPictureInPictureModeChanged(isIn: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isIn, newConfig)
        EngineLog.write { "ev=ender_window in=$isIn" }
        if (!isIn) return
        Engine.get(this).covers.onSmallWindowsEnded()
        main.postDelayed(::finishAndRemoveTask, SHOWN_MS)
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    internal companion object {
        /** Long enough for the system to stop the other one. */
        private const val SHOWN_MS = 300L
        private const val MAX_MS = 3_000L

        fun intent(context: Context): Intent = Intent(context, SmallWindowEnder::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
    }
}
