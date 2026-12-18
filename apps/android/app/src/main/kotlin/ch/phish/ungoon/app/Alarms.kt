package ch.phish.ungoon.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import ch.phish.ungoon.state.SquadReminderPlan
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import java.time.DateTimeException
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * Our own alarms, never "exact" ones (no permission for that; a few minutes do not matter). Android forgets all of them
 * at a restart of the phone and at an update; [StartReceiver] then plans them again.
 */
class Alarms(private val context: Context, private val wallClock: () -> Instant = Instant::now) {
    private val manager = context.getSystemService(AlarmManager::class.java)

    /** TA-3b: the safety net behind the 8-hour job, for phones that hold jobs back. */
    fun planCheckIn(isWanted: Boolean) {
        val alarm = alarm(CHECK_IN)
        if (isWanted) after(CHECK_IN_AFTER, alarm) else manager.cancel(alarm)
    }

    /** TA-3a. */
    fun planCheckInReminders(after: List<Duration>) = REMINDERS.forEachIndexed { place, action ->
        val alarm = alarm(action)
        after.getOrNull(place)?.let { after(it, alarm) } ?: manager.cancel(alarm)
    }

    /** SQ-6: by the clock on the wall, so 18:00 stays 18:00 over a change to summer time. */
    fun planSquadReminders(plan: SquadReminderPlan) = SUNDAYS.forEachIndexed { place, action ->
        // The wording is in the intent: the app's state may not be readable when it rings.
        val alarm = alarm(action) { putExtra(IS_DISCREET, plan.isDiscreet) }
        val at = plan.days.getOrNull(place)?.let { day ->
            try {
                LocalDate.of(day.year, day.month, day.day).atTime(plan.hour, 0).atZone(ZoneId.of(plan.zone)).toInstant()
            } catch (_: DateTimeException) {
                null
            }
        }
        if (at != null && at > wallClock()) {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at.toEpochMilli(), alarm)
        } else {
            manager.cancel(alarm)
        }
    }

    private fun after(delay: Duration, alarm: PendingIntent) = manager.setAndAllowWhileIdle(
        AlarmManager.ELAPSED_REALTIME_WAKEUP, SystemClock.elapsedRealtime() + delay.toMillis(), alarm,
    )

    private fun alarm(action: String, extras: Intent.() -> Unit = {}): PendingIntent = PendingIntent.getBroadcast(
        context, 0, Intent(context, AlarmReceiver::class.java).setAction(action).apply(extras),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    internal companion object {
        val CHECK_IN_AFTER: Duration = Duration.ofHours(14)
        const val CHECK_IN = "check-in"
        val REMINDERS = listOf("check-in-reminder.0", "check-in-reminder.1")
        val SUNDAYS = List(4) { "squad-reminder.$it" }
        const val IS_DISCREET = "discreet"
    }
}

/** Not exported: only our own alarms reach it. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val graph = context.graph
        when (intent.action) {
            Alarms.CHECK_IN -> {
                // First, so that a slow network cannot cost the next one.
                graph.alarms.planCheckIn(isWanted = true)
                val pending = goAsync()
                graph.scope.launch {
                    try {
                        // Android gives a receiver about 10 s, also in deep sleep.
                        withTimeoutOrNull(RECEIVER_MILLIS) { graph.core.lifecycle.checkInFromBackground() }
                    } finally {
                        pending.finish()
                    }
                }
            }
            in Alarms.REMINDERS -> graph.notices.checkInReminder()
            in Alarms.SUNDAYS -> graph.notices.squadReminder(intent.getBooleanExtra(Alarms.IS_DISCREET, true))
        }
    }

    private companion object {
        const val RECEIVER_MILLIS = 9_000L
    }
}
