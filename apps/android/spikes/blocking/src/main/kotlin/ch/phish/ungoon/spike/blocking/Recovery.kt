package ch.phish.ungoon.spike.blocking

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.view.View

/** Writes every extra into the config; the running service is told. */
fun Context.configure(b: Bundle?) {
    if (b == null || b.isEmpty) return
    val e = cfg.edit()
    for (k in b.keySet()) @Suppress("DEPRECATION") when (val v = b.get(k)) {
        is String -> e.putString(k, v); is Int -> e.putInt(k, v); is Boolean -> e.putBoolean(k, v); else -> {}
    }
    e.commit()
    log("ev=config ${b.keySet().joinToString(" ") { k -> @Suppress("DEPRECATION") "$k=${b.get(k)}" }}")
    Watchdog.schedule(this)
    WatchService.instance?.configChanged()
}

class ConfigReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        c.configure(i.extras)
        when (i.getStringExtra("do")) {
            "expand" -> WatchService.instance?.expandVictim()
            "direct" -> Repair.direct(c, "cmd")
            "overlay" -> Repair.viaOverlay(c, "cmd") {}
            "block" -> WatchService.launchBlock(c, "cmd")
        }
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        log("ev=boot action=${i.action} ${c.perms()}")
        Watchdog.schedule(c)
        if (c.cfg.getBoolean("on", false)) WatchService.start(c, "boot")
    }
}

/** One-shot job and while-idle alarm, re-armed on every run; interval in seconds from "wd" (0 = off). */
object Watchdog {
    fun schedule(c: Context) {
        val s = c.cfg.getInt("wd", 0)
        if (s <= 0) return
        c.getSystemService(JobScheduler::class.java).schedule(
            JobInfo.Builder(7, ComponentName(c, WatchdogJob::class.java))
                .setMinimumLatency(s * 1000L).setOverrideDeadline(s * 1000L + 5000).build())
        val pi = PendingIntent.getBroadcast(c, 7, Intent(c, AlarmReceiver::class.java), PendingIntent.FLAG_IMMUTABLE)
        c.getSystemService(AlarmManager::class.java)
            .setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, SystemClock.elapsedRealtime() + s * 1000L, pi)
    }
}

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val alive = WatchService.instance != null
        log("ev=alarm service=$alive")
        Watchdog.schedule(c)
        if (!alive && c.cfg.getBoolean("on", false)) Repair.run(c, "alarm") {}
    }
}

class WatchdogJob : JobService() {
    override fun onStartJob(p: JobParameters): Boolean {
        val alive = WatchService.instance != null
        log("ev=job service=$alive")
        if (alive || !cfg.getBoolean("on", false)) { Watchdog.schedule(this); return false }
        Repair.run(this, "job") { Watchdog.schedule(this); jobFinished(p, false) }
        return true
    }
    override fun onStopJob(p: JobParameters): Boolean { log("ev=job_stopped reason"); return false }
}

object Repair {
    private val main = Handler(Looper.getMainLooper())

    /** "repair" = none | direct | overlay */
    fun run(c: Context, from: String, done: () -> Unit) {
        val exempt = c.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(c.packageName)
        log("ev=repair from=$from exempt=$exempt how=${c.cfg.getString("repair", "none")}")
        when (c.cfg.getString("repair", "none")) {
            "direct" -> { direct(c, from); done() }
            "overlay" -> if (direct(c, from)) done() else viaOverlay(c, from, done)
            else -> done()
        }
    }

    fun direct(c: Context, from: String) = WatchService.start(c, "$from-direct")

    /** Show a tiny overlay, then start the service as soon as the system accepts it. */
    fun viaOverlay(c: Context, from: String, done: () -> Unit) {
        val app = c.applicationContext
        val view = View(app).apply { setBackgroundColor(OVERLAY_COLOR) }
        val t0 = SystemClock.elapsedRealtime()
        try { Overlay.add(app, view, 24, 24) } catch (e: Exception) { log("ev=repair_overlay_failed e=$e"); return done() }
        view.viewTreeObserver.registerFrameCommitCallback { log("ev=repair_overlay_drawn ms=${SystemClock.elapsedRealtime() - t0}") }
        val attempt = object : Runnable {
            var n = 0
            override fun run() {
                n++
                val ok = WatchService.start(app, "$from-overlay#$n")
                if (!ok && n < 40) { main.postDelayed(this, 100); return }
                log("ev=repair_done ok=$ok tries=$n ms=${SystemClock.elapsedRealtime() - t0}")
                main.postDelayed({ Overlay.remove(app, view); done() }, 1000)
            }
        }
        main.post(attempt)
    }
}
