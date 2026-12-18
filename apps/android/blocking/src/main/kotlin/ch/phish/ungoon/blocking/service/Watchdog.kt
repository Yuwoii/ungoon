package ch.phish.ungoon.blocking.service

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.SystemClock

/**
 * A dead man's switch: while the service lives it keeps pushing this alarm ahead, so it only goes off when the service
 * is gone. It survives "Stop" in the list of active apps, which ends the process without a word.
 *
 * Inexact and without waking the phone: with the display off there is nothing to block. Not after a force stop, that
 * clears alarms too.
 */
internal class Watchdog(private val context: Context) {
    private val alarms = context.getSystemService(AlarmManager::class.java)

    fun push(afterMs: Long = AFTER_MS) {
        alarms.set(AlarmManager.ELAPSED_REALTIME, SystemClock.elapsedRealtime() + afterMs, pending())
    }

    fun cancel() = alarms.cancel(pending())

    private fun pending(): PendingIntent = PendingIntent.getBroadcast(
        context, 0, Intent(context, WatchdogReceiver::class.java).setAction(ACTION), PendingIntent.FLAG_IMMUTABLE,
    )

    companion object {
        const val ACTION = "ch.phish.ungoon.blocking.WATCHDOG"
        const val AFTER_MS = 60_000L

        /** The service pushes it ahead this often. */
        const val PUSH_EVERY_MS = 30_000L
    }
}
