package ch.phish.ungoon.spike.blocking

import android.app.ActivityManager
import android.app.AppOpsManager
import android.app.Application
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.Process
import android.os.StrictMode
import android.os.SystemClock
import android.provider.Settings
import android.util.Log

const val VICTIM = "ch.phish.ungoon.spike.victim"

fun log(msg: String) { Log.i("SPIKE", "t=${SystemClock.elapsedRealtime()} $msg") }

val Context.cfg: SharedPreferences get() = getSharedPreferences("cfg", Context.MODE_PRIVATE)

fun Context.usageAllowed(): Boolean = getSystemService(AppOpsManager::class.java)
    .unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName) == AppOpsManager.MODE_ALLOWED

fun Context.perms() = "usage=${usageAllowed()} overlay=${Settings.canDrawOverlays(this)}"

class App : Application() {
    override fun onCreate() {
        super.onCreate()
        val am = getSystemService(ActivityManager::class.java)
        log("ev=process pid=${Process.myPid()} on=${cfg.getBoolean("on", false)} ${perms()}")
        if (Build.VERSION.SDK_INT >= 30) am.getHistoricalProcessExitReasons(packageName, 0, 1).firstOrNull()?.let {
            log("ev=lastexit pid=${it.pid} reason=${it.reason} sub=${it.description} ageMs=${System.currentTimeMillis() - it.timestamp}")
        }
        if (Build.VERSION.SDK_INT >= 35) am.getHistoricalProcessStartReasons(1).firstOrNull()?.let {
            log("ev=startinfo reason=${it.reason} forceStopped=${it.wasForceStopped()}")
        }
        if (Build.VERSION.SDK_INT >= 36) StrictMode.setVmPolicy(
            StrictMode.VmPolicy.Builder().detectBlockedBackgroundActivityLaunch().penaltyLog()
                .penaltyListener(mainExecutor) { log("ev=strict v=${it.javaClass.simpleName}") }.build()
        )
        val ops = getSystemService(AppOpsManager::class.java)
        for (op in listOf(AppOpsManager.OPSTR_GET_USAGE_STATS, AppOpsManager.OPSTR_SYSTEM_ALERT_WINDOW)) {
            ops.startWatchingMode(op, packageName) { changed, pkg -> log("ev=opchanged op=$changed pkg=$pkg ${perms()}") }
        }
    }
}
