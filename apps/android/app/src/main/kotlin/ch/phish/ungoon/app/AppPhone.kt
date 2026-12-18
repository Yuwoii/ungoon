package ch.phish.ungoon.app

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import ch.phish.ungoon.data.account.PushAddress
import ch.phish.ungoon.state.NotificationPermission
import ch.phish.ungoon.state.Phone
import ch.phish.ungoon.state.SquadReminderPlan
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.Duration

/** [Phone] on a real phone. */
class AppPhone(
    private val context: Context,
    private val alarms: Alarms,
    private val jobs: CheckInJobs,
    private val notices: Notices,
    private val push: PushTransport,
) : Phone {
    private val notifications = context.getSystemService(NotificationManager::class.java)

    /** Android does not say whether it has asked before. Harmless when lost: it is asked once more. */
    private val notes by lazy { context.getSharedPreferences("phone", Context.MODE_PRIVATE) }

    override suspend fun notificationPermission(): NotificationPermission = when {
        notifications.areNotificationsEnabled() -> NotificationPermission.ALLOWED
        // Before Android 13 nobody is asked: off means switched off in the settings.
        Build.VERSION.SDK_INT < 33 || wasAsked() || isGranted() -> NotificationPermission.DENIED
        else -> NotificationPermission.NOT_ASKED
    }

    private suspend fun wasAsked() = withContext(Dispatchers.IO) { notes.getBoolean(WAS_ASKED, false) }

    fun notificationsWereAsked() = notes.edit().putBoolean(WAS_ASKED, true).apply()

    private fun isGranted() = Build.VERSION.SDK_INT >= 33 &&
        context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    override fun planCheckIns(isWanted: Boolean) {
        jobs.plan(isWanted)
        alarms.planCheckIn(isWanted)
    }

    override fun planSecondLook(after: Duration) = jobs.runSoon(after)

    override fun planCheckInReminders(after: List<Duration>) = alarms.planCheckInReminders(after)

    override fun clearCheckInReminder() = notices.clearCheckInReminder()

    override fun planSquadReminders(plan: SquadReminderPlan) {
        if (plan.clearsShown) notices.clearSquadReminder()
        alarms.planSquadReminders(plan)
    }

    override suspend fun pushAddress(): PushAddress? = push.address()

    private companion object {
        const val WAS_ASKED = "notifications-asked"
    }
}
