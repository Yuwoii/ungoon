package ch.phish.ungoon.spike.blocking

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageEvents.Event
import android.app.usage.UsageStatsManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.PowerManager
import android.os.Process
import android.os.SystemClock
import android.view.Display
import android.view.View
import android.view.WindowManager
import androidx.core.app.ServiceCompat

object Overlay {
    private fun wm(c: Context): WindowManager {
        val ctx = if (Build.VERSION.SDK_INT >= 31) {
            val d = c.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY)
            c.createDisplayContext(d).createWindowContext(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, null)
        } else c
        return ctx.getSystemService(WindowManager::class.java)
    }
    private var manager: WindowManager? = null
    fun add(c: Context, v: View, w: Int, h: Int) {
        val p = WindowManager.LayoutParams(w, h, WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED, PixelFormat.OPAQUE)
        p.title = "SpikeOverlay"
        if (w > 0) p.flags = p.flags or WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
        if (Build.VERSION.SDK_INT >= 30) {
            p.fitInsetsTypes = 0
            p.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
        }
        (manager ?: wm(c).also { manager = it }).addView(v, p)
    }
    fun remove(c: Context, v: View) { try { manager?.removeView(v) } catch (e: Exception) { log("ev=ov_remove_failed e=$e") } }
}

/**
 * Polls usage events while the screen is on and keeps the set of possibly visible activities.
 * mode A = activity only, B = overlay only, C = activity, overlay as fallback, D = overlay and activity together, overlay leaves once the app has stopped.
 */
class WatchService : Service() {
    private enum class S { RESUMED, PAUSED }

    private val main = Handler(Looper.getMainLooper())
    private lateinit var worker: Handler
    private lateinit var usage: UsageStatsManager
    private val visible = HashMap<String, S>()
    private val seen = LinkedHashSet<String>()
    private var first = true
    private var polls = 0L
    private var poll = 500L
    private var mode = "C"
    private var pipFix = false
    private var blocked = setOf(VICTIM)
    private var hitSince = 0L
    private var pausedSince = 0L
    private var lastLaunch = 0L
    private var lastExpand = 0L
    private var usageOk = true
    private var overlay: View? = null
    @Volatile private var ticking = false

    private val screen = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            log("ev=screen action=${i.action?.substringAfterLast('.')} polls=$polls")
            if (i.action == Intent.ACTION_SCREEN_OFF) worker.post { stopTicking() } else worker.post { startTicking() }
        }
    }

    override fun onBind(i: Intent?) = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        usage = getSystemService(UsageStatsManager::class.java)
        worker = Handler(HandlerThread("watch").apply { start() }.looper)
        configChanged()
        registerReceiver(screen, IntentFilter(Intent.ACTION_SCREEN_OFF).apply {
            addAction(Intent.ACTION_SCREEN_ON); addAction(Intent.ACTION_USER_PRESENT)
        })
        worker.post { if (getSystemService(PowerManager::class.java).isInteractive) startTicking() }
    }

    override fun onStartCommand(i: Intent?, flags: Int, id: Int): Int {
        val from = i?.getStringExtra("from") ?: "STICKY"
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel("w", "Blocker", NotificationManager.IMPORTANCE_LOW))
        val n = Notification.Builder(this, "w").setSmallIcon(android.R.drawable.ic_lock_lock).setContentTitle("SPIKE WATCHING").build()
        try {
            ServiceCompat.startForeground(this, 1, n, if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0)
            log("ev=service from=$from fg=true")
        } catch (e: Exception) { log("ev=service from=$from fg=false e=${e.javaClass.simpleName}") }
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) { log("ev=taskremoved") }
    override fun onDestroy() { log("ev=service_destroy"); instance = null; unregisterReceiver(screen); worker.looper.quitSafely(); main.post { hideOverlay("destroy") }; super.onDestroy() }

    fun configChanged() {
        val p = cfg
        mode = p.getString("mode", "C")!!
        poll = p.getInt("poll", 500).toLong()
        pipFix = p.getBoolean("pipfix", false)
        blocked = p.getString("block", VICTIM)!!.split(",").toSet()
        if (!p.getBoolean("on", true)) { log("ev=off"); ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE); stopSelf() }
        main.post { hideOverlay("config") }
    }

    private fun startTicking() { if (!ticking) { ticking = true; worker.post(tick) } }
    private fun stopTicking() { ticking = false; worker.removeCallbacks(tick); log("ev=poll_stop polls=$polls cpu=${Process.getElapsedCpuTime()}") }

    private val tick = object : Runnable {
        override fun run() {
            if (!ticking) return
            try { poll() } catch (e: Exception) { log("ev=poll_error e=$e") }
            worker.postDelayed(this, poll)
        }
    }

    private fun poll() {
        polls++
        if (polls % 120 == 0L) log("ev=stat polls=$polls cpu=${Process.getElapsedCpuTime()}")
        val ok = usageAllowed()
        if (ok != usageOk) { usageOk = ok; log("ev=usage_changed ok=$ok") }
        val wall = System.currentTimeMillis()
        val toElapsed = SystemClock.elapsedRealtime() - wall
        // First tick replays history to rebuild the visible set; later ticks overlap 10 s and drop duplicates.
        val events: UsageEvents? = usage.queryEvents(wall - if (first) 6 * 3600_000L else 10_000L, wall + 1000)
        if (events == null) { log("ev=events_null"); return }
        val e = Event()
        while (events.getNextEvent(e)) {
            val key = "${e.timeStamp}|${e.eventType}|${e.className}"
            if (!seen.add(key)) continue
            val act = "${e.packageName}/${e.className}"
            when (e.eventType) {
                Event.ACTIVITY_RESUMED -> visible[act] = S.RESUMED
                Event.ACTIVITY_PAUSED -> if (act in visible) visible[act] = S.PAUSED
                // A stop of an OLD instance can arrive after the resume of a new one: only a paused entry may leave.
                Event.ACTIVITY_STOPPED -> if (visible[act] == S.PAUSED) visible.remove(act)
                Event.DEVICE_SHUTDOWN, Event.DEVICE_STARTUP -> visible.clear()
                else -> continue
            }
            if (!first) log("ev=usage type=${e.eventType} at=${e.timeStamp + toElapsed} lag=${wall - e.timeStamp} act=${e.className?.substringAfterLast('.')} pkg=${e.packageName}")
        }
        while (seen.size > 500) seen.remove(seen.first())
        first = false
        evaluate()
    }

    private fun evaluate() {
        val now = SystemClock.elapsedRealtime()
        val hits = visible.filterKeys { it.substringBefore('/') in blocked }
        if (hits.isEmpty()) {
            if (hitSince != 0L) { hitSince = 0; pausedSince = 0; log("ev=clear") ; main.post { hideOverlay("clear") } }
            return
        }
        val front = hits.values.any { it == S.RESUMED }
        if (hitSince == 0L) { hitSince = now; log("ev=hit front=$front") }
        when (mode) {
            "A" -> launch(now, front)
            "B" -> main.post { showOverlay("B") }
            "C", "D" -> {
                if (mode == "D") main.post { showOverlay("D") }
                launch(now, front)
                // Counted from our own first frame: a slow phone may need seconds to report the stop.
                if (front || !BlockActivity.drawn) pausedSince = 0 else if (pausedSince == 0L) pausedSince = now
                // Paused for long but never stopped, although our activity is up = picture-in-picture.
                if (pipFix && pausedSince != 0L && now - pausedSince > 2500 && now - lastExpand > 5000) {
                    lastExpand = now; expandVictim()
                } else if (now - hitSince > 1500) main.post { showOverlay(if (front) "still_resumed" else "still_visible") }
            }
        }
    }

    private fun launch(now: Long, front: Boolean) {
        if (BlockActivity.resumed || now - lastLaunch < 1000) return
        if (!front && now - hitSince > 100) return  // paused leftovers (PiP) are handled by the fallback
        lastLaunch = now
        launchBlock(this, "hit")
        if (mode == "C") main.postDelayed({
            if (!BlockActivity.drawn && hitSince != 0L) showOverlay("activity_late")
        }, 500)
    }

    /** Starting a PiP app's launcher activity brings it back to full screen, where the block activity can cover it. */
    fun expandVictim() {
        val i = packageManager.getLaunchIntentForPackage(blocked.first()) ?: return log("ev=expand_no_intent")
        log("ev=expand"); startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    private fun showOverlay(why: String) {
        if (overlay != null) return
        val v = BlockView(this, "BLOCKED (overlay)", OVERLAY_COLOR, { log("ev=ov_drawn") }, { goHome() })
        try {
            Overlay.add(this, v, WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT)
            overlay = v
            log("ev=ov_add why=$why")
        } catch (e: Exception) { log("ev=ov_failed e=${e.javaClass.simpleName}") }
    }

    private fun hideOverlay(why: String) {
        val v = overlay ?: return
        overlay = null
        Overlay.remove(this, v)
        log("ev=ov_remove why=$why")
    }

    companion object {
        @Volatile var instance: WatchService? = null

        fun start(c: Context, from: String): Boolean = try {
            c.startForegroundService(Intent(c, WatchService::class.java).putExtra("from", from))
            log("ev=start_ok from=$from"); true
        } catch (e: Exception) { log("ev=start_failed from=$from e=${e.javaClass.simpleName}"); false }

        fun launchBlock(c: Context, why: String) {
            log("ev=launch why=$why")
            try {
                c.startActivity(Intent(c, BlockActivity::class.java).addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION or Intent.FLAG_ACTIVITY_NO_USER_ACTION))
            } catch (e: Exception) { log("ev=launch_failed e=$e") }
        }
    }
}
