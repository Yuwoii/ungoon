package ch.phish.ungoon.blocking.service

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import ch.phish.ungoon.blocking.EngineLog
import ch.phish.ungoon.blocking.cover.OverlayWindow
import ch.phish.ungoon.blocking.kind

/**
 * Brings the service back, from wherever we are woken up. Android 12+ refuses that from the background, with a few
 * exceptions: after a boot or an update, with an exemption from battery saving, from a screen of ours. Android 15+
 * also accepts it **while an overlay of ours is visible**, so a small dot is shown for a moment when the direct way
 * fails. The settings hide overlays; then a notification asks, and the watchdog tries again later, less and less often.
 * With the display off there is nothing to block and nobody to ask: the alarm comes soon after it is switched on.
 *
 * Main thread only.
 */
internal class ServiceStarter(
    private val context: Context,
    private val isNeeded: () -> Boolean,
    private val isRunning: () -> Boolean,
    private val isScreenOn: () -> Boolean,
    private val mayUseOverlay: () -> Boolean,
    private val notice: ServiceNotice,
    private val watchdog: Watchdog,
) {
    private val main = Handler(Looper.getMainLooper())
    private var waiting = mutableListOf<() -> Unit>()
    private var isTrying = false
    private var failures = 0

    /** [done] runs when the try is over, however it ended. Receivers wait for it. */
    fun ensure(from: String, done: () -> Unit = {}) {
        if (!isNeeded() || isRunning()) {
            if (!isNeeded()) watchdog.cancel()
            return done()
        }
        waiting += done
        if (isTrying) return
        isTrying = true
        // If we are stopped in the middle of this, the alarm is our second chance.
        watchdog.push()
        when {
            start("$from-direct") -> finish(isStarted = true)
            isScreenOn() && mayUseOverlay() -> startBehindDot(from)
            else -> finish(isStarted = false)
        }
    }

    private fun startBehindDot(from: String) {
        val dot = OverlayWindow(context)
        var tries = 0
        val attempt = object : Runnable {
            override fun run() {
                tries++
                val isStarted = start("$from-overlay")
                if (!isStarted && tries < TRIES) {
                    main.postDelayed(this, TRY_EVERY_MS)
                    return
                }
                // The dot has to stay until the service is in the foreground.
                main.postDelayed({ dot.remove() }, if (isStarted) DOT_STAYS_MS else 0)
                finish(isStarted)
            }
        }
        // Only a window that was really drawn counts, so the tries start with its first frame, or soon anyway.
        var isBegun = false
        fun begin() {
            if (isBegun) return
            isBegun = true
            attempt.run()
        }
        if (!dot.dot(DOT_PX, Color.GRAY, onDrawn = { main.post(::begin) })) return finish(isStarted = false)
        main.postDelayed(::begin, TRY_EVERY_MS * 3)
    }

    private fun start(how: String): Boolean = try {
        context.startForegroundService(Intent(context, WatchService::class.java))
        EngineLog.write { "ev=service_start how=$how ok=true" }
        true
    } catch (e: RuntimeException) {
        // Includes ForegroundServiceStartNotAllowedException (an IllegalStateException).
        EngineLog.write { "ev=service_start how=$how ok=false kind=${e.kind}" }
        false
    }

    private fun finish(isStarted: Boolean) {
        isTrying = false
        if (isStarted) {
            // The notification goes when the service really runs.
            failures = 0
        } else if (isScreenOn()) {
            failures++
            watchdog.push(pauseAfter(failures))
            notice.askToResume()
        }
        waiting.also { waiting = mutableListOf() }.forEach { it() }
    }

    private fun pauseAfter(failures: Int): Long =
        minOf(Watchdog.AFTER_MS shl (failures - PATIENCE).coerceIn(0, 3), MAX_PAUSE_MS)

    private companion object {
        /** So many tries at the usual pace. */
        const val PATIENCE = 3
        const val MAX_PAUSE_MS = 5 * 60_000L
        const val DOT_PX = 24
        const val TRIES = 30
        const val TRY_EVERY_MS = 100L
        const val DOT_STAYS_MS = 1_000L
    }
}
