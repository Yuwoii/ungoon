package ch.phish.ungoon.blocking.service

import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Process
import android.os.SystemClock
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import ch.phish.ungoon.blocking.Engine
import ch.phish.ungoon.blocking.EngineLog
import ch.phish.ungoon.blocking.Watcher
import ch.phish.ungoon.blocking.kind

/**
 * Looks every [POLL_MS] which apps are in front, and only while the display is on. Runs from the plan file alone; the
 * app does not have to be open, or ever have been since the phone started.
 */
internal class WatchService : Service() {
    private val engine by lazy { Engine.get(this) }
    private lateinit var thread: HandlerThread
    private lateinit var worker: Handler
    private lateinit var watcher: Watcher
    private var isInForeground = false
    private var isWatching = false
    private var pushedAt = 0L
    private var hurryUntil = 0L

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        thread = HandlerThread("blocking", Process.THREAD_PRIORITY_DISPLAY).apply { start() }
        worker = Handler(thread.looper)
        watcher = engine.newWatcher()
        engine.covers.onClose = { worker.post(::closePressed) }
        engine.covers.onSmallWindowsEnded = { worker.post { watcher.smallWindowsEnded() } }
        ContextCompat.registerReceiver(this, screen, screenEvents, ContextCompat.RECEIVER_NOT_EXPORTED)
        ContextCompat.registerReceiver(this, screen, unlockEvents, ContextCompat.RECEIVER_EXPORTED)
        ContextCompat.registerReceiver(this, packages, packageEvents, ContextCompat.RECEIVER_NOT_EXPORTED)
        getSystemService(DisplayManager::class.java).registerDisplayListener(displays, worker)
        engine.serviceCreated(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Always first, also when there is nothing to do: the system kills an app that skips it.
        if (!enterForeground()) {
            engine.notice.askToResume()
            stopSelf()
            return START_NOT_STICKY
        }
        if (!engine.isNeeded) {
            end()
            return START_NOT_STICKY
        }
        engine.serviceRuns(true)
        worker.post { if (engine.phone.isScreenOn) startWatching() }
        return START_STICKY
    }

    override fun onDestroy() {
        unregisterReceiver(screen)
        unregisterReceiver(packages)
        getSystemService(DisplayManager::class.java).unregisterDisplayListener(displays)
        engine.covers.onClose = {}
        engine.covers.onSmallWindowsEnded = {}
        worker.removeCallbacksAndMessages(null)
        thread.quitSafely()
        engine.serviceGone(this)
        super.onDestroy()
    }

    /** Look now: the plan or a permission changed. */
    fun lookNow() {
        worker.post { if (isWatching) lookAtOnce() }
    }

    fun end() {
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun enterForeground(): Boolean = try {
        val type = if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0
        val hasPermissions = engine.health.permissions.value.isApproved
        ServiceCompat.startForeground(this, ServiceNotice.RUNNING_ID, engine.notice.running(hasPermissions), type)
        isInForeground = true
        true
    } catch (e: RuntimeException) {
        EngineLog.write { "ev=foreground_refused kind=${e.kind}" }
        // A refusal while we already are in the foreground changes nothing.
        isInForeground
    }

    // On the worker thread

    private val round = object : Runnable {
        override fun run() {
            if (!isWatching) return
            val began = SystemClock.elapsedRealtime()
            look()
            val every = if (began < hurryUntil) HURRY_MS else POLL_MS
            val took = SystemClock.elapsedRealtime() - began
            worker.postDelayed(this, (every - took).coerceAtLeast(MIN_PAUSE_MS))
        }
    }

    private fun look() {
        watcher.tick()
        if (watcher.failures >= Watcher.HOPELESS_ROUNDS) {
            // Perhaps it is our own state that is broken. The report stays until a round works.
            EngineLog.write { "ev=watcher_rebuilt" }
            watcher = engine.newWatcher()
        }
        // Also after a round that failed: the alarm is for a service that is gone, and would do nothing for this one.
        val now = SystemClock.elapsedRealtime()
        if (now - pushedAt >= Watchdog.PUSH_EVERY_MS) {
            pushedAt = now
            engine.watchdog.push()
            EngineLog.write { "ev=alive cpu=${Process.getElapsedCpuTime()}" }
        }
    }

    private fun lookAtOnce() {
        worker.removeCallbacks(round)
        round.run()
    }

    private fun startWatching() {
        isWatching = true
        lookAtOnce()
    }

    private fun stopWatching() {
        isWatching = false
        worker.removeCallbacks(round)
        EngineLog.write { "ev=idle cpu=${Process.getElapsedCpuTime()}" }
    }

    private fun closePressed() {
        watcher.closeRequested()
        hurryUntil = SystemClock.elapsedRealtime() + HURRY_FOR_MS
        if (isWatching) lookAtOnce()
    }

    private val screen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            worker.post {
                when (intent.action) {
                    Intent.ACTION_SCREEN_OFF -> stopWatching()
                    Intent.ACTION_USER_PRESENT -> {
                        EngineLog.write { "ev=user_present" }
                        watcher.unlocked()
                        startWatching()
                    }
                    Intent.ACTION_SCREEN_ON -> startWatching()
                    // The clock was moved: look at once, the loop notices the jump by itself.
                    else -> if (isWatching) lookAtOnce()
                }
            }
        }
    }

    private val packages = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val pkg = intent.data?.schemeSpecificPart
            worker.post {
                watcher.packageChanged(pkg, isGone = intent.action == Intent.ACTION_PACKAGE_REMOVED)
                engine.packagesChanged()
            }
        }
    }

    private val displays = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(displayId: Int) = changed()
        override fun onDisplayRemoved(displayId: Int) = changed()
        override fun onDisplayChanged(displayId: Int) = Unit
        private fun changed() {
            if (isWatching) lookAtOnce()
        }
    }

    internal companion object {
        const val POLL_MS = 500L

        /** After "Close", until the home screen is there and the overlay may go. */
        const val HURRY_MS = 100L
        const val HURRY_FOR_MS = 2_000L
        const val MIN_PAUSE_MS = 50L

        val screenEvents = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_TIME_CHANGED)
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
        }

        /**
         * Sent by the lock screen's own app, not by the system process: "not exported" never gets it (seen on API 36
         * and 37). Nobody else can send it, the system protects this action. So nothing else may go in here.
         */
        val unlockEvents = IntentFilter(Intent.ACTION_USER_PRESENT)
        val packageEvents = IntentFilter().apply {
            addAction(Intent.ACTION_PACKAGE_ADDED)
            addAction(Intent.ACTION_PACKAGE_REMOVED)
            addAction(Intent.ACTION_PACKAGE_CHANGED)
            addDataScheme("package")
        }
    }
}
