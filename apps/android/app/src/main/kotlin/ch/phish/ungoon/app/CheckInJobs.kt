package ch.phish.ungoon.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import ch.phish.ungoon.core.rules.RuleConstants
import java.time.Duration
import java.util.concurrent.TimeUnit

/** TA-3b: the phone checks in without being opened. Best effort: some phones stop every app in the background. */
class CheckInJobs(private val context: Context) {
    private val work get() = WorkManager.getInstance(context)

    fun plan(isWanted: Boolean) {
        if (!isWanted) {
            work.cancelUniqueWork(EVERY_FEW_HOURS)
            return
        }
        val every = RuleConstants.BACKGROUND_HEARTBEAT_EARLIEST_HOURS.toLong()
        val job = PeriodicWorkRequestBuilder<CheckInWorker>(every, TimeUnit.HOURS)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .setInitialDelay(every, TimeUnit.HOURS)
            .build()
        // Keep: planning again at every start must not push it further away.
        work.enqueueUniquePeriodicWork(EVERY_FEW_HOURS, ExistingPeriodicWorkPolicy.KEEP, job)
    }

    /** Without a network too: the reminders have to be planned again in any case. */
    fun runSoon(after: Duration = Duration.ZERO) {
        val job = OneTimeWorkRequestBuilder<CheckInWorker>()
            .setInitialDelay(after.toMillis(), TimeUnit.MILLISECONDS)
            .build()
        // Two names: the second look must not push a run at the start of the phone away, nor the other way round.
        work.enqueueUniqueWork(if (after.isZero) SOON else SECOND_LOOK, ExistingWorkPolicy.REPLACE, job)
    }

    private companion object {
        const val EVERY_FEW_HOURS = "check-in"
        const val SOON = "check-in-soon"
        const val SECOND_LOOK = "second-look"
    }
}

class CheckInWorker(context: Context, parameters: WorkerParameters) : CoroutineWorker(context, parameters) {
    override suspend fun doWork(): Result {
        val graph = applicationContext.graph
        // This job survives battery savers that stop the service, so it also brings blocking back.
        graph.repairBlocking()
        graph.onMain { core.lifecycle.checkInFromBackground() }
        // Never "failure": the next run comes anyway, and a failed periodic job would only be noted.
        return Result.success()
    }
}

/**
 * The phone restarted, the app was updated, or the clock or zone was changed: alarms are gone or wrong. The process
 * start itself has already handed the plan to the engine (`AppGraph.start`).
 */
class StartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action in expected) context.graph.jobs.runSoon()
    }

    private companion object {
        val expected = setOf(
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_TIME_CHANGED,
        )
    }
}
