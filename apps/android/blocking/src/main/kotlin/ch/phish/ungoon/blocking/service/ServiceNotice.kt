package ch.phish.ungoon.blocking.service

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import ch.phish.ungoon.blocking.EngineLog
import ch.phish.ungoon.blocking.R
import ch.phish.ungoon.blocking.kind

/** The service's own notification, and the one that asks to turn blocking back on. Neither ever names an app. */
internal class ServiceNotice(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /** Survives the process: the watchdog may have to start a new one for each try. */
    private val stored = context.getSharedPreferences("blocking_engine", Context.MODE_PRIVATE)

    fun running(hasPermissions: Boolean): Notification {
        createChannels()
        val text = if (hasPermissions) {
            context.getString(R.string.android_service_text, appName)
        } else {
            context.getString(R.string.android_service_permission_missing)
        }
        val title = if (hasPermissions) R.string.android_service_title else R.string.android_paused_title
        return builder(CHANNEL_SERVICE, context.getString(title), text)
            .setOngoing(true)
            .build()
    }

    fun updateRunning(hasPermissions: Boolean) = post(RUNNING_ID, running(hasPermissions))

    /**
     * We may not start the service from the background. A tap on this opens the app, and then we may. Rings **once** per
     * outage: whoever swiped it away has read it.
     */
    fun askToResume() {
        if (stored.getBoolean(KEY_ASKED, false)) return
        stored.edit().putBoolean(KEY_ASKED, true).apply()
        createChannels()
        val title = context.getString(R.string.android_paused_title)
        val text = context.getString(R.string.android_service_tap_to_resume)
        post(PAUSED_ID, builder(CHANNEL_PROBLEM, title, text).setAutoCancel(true).build())
    }

    /** The service runs again, or is not needed any more. */
    fun resumed() {
        if (stored.getBoolean(KEY_ASKED, false)) stored.edit().remove(KEY_ASKED).apply()
        manager.cancel(PAUSED_ID)
    }

    private fun builder(channel: String, title: String, text: String) = Notification.Builder(context, channel)
        .setSmallIcon(R.drawable.ic_notification)
        .setContentTitle(title)
        .setContentText(text)
        .setStyle(Notification.BigTextStyle().bigText(text))
        .setContentIntent(openApp())
        .setOnlyAlertOnce(true)
        .setShowWhen(false)
        .setCategory(Notification.CATEGORY_SERVICE)

    private fun openApp(): PendingIntent? =
        context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?.let { PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_IMMUTABLE) }

    private fun createChannels() {
        fun channel(id: String, name: Int, about: Int, importance: Int) =
            NotificationChannel(id, context.getString(name), importance).apply {
                description = context.getString(about)
                setShowBadge(false)
            }
        manager.createNotificationChannels(
            listOf(
                channel(
                    CHANNEL_SERVICE, R.string.android_channel_service, R.string.android_channel_service_about,
                    NotificationManager.IMPORTANCE_LOW,
                ),
                channel(
                    CHANNEL_PROBLEM, R.string.android_channel_problem, R.string.android_channel_problem_about,
                    NotificationManager.IMPORTANCE_HIGH,
                ),
            ),
        )
    }

    private fun post(id: Int, notification: Notification) = try {
        manager.notify(id, notification)
    } catch (e: RuntimeException) {
        EngineLog.write { "ev=notice_failed kind=${e.kind}" }
    }

    private val appName get() = context.applicationInfo.loadLabel(context.packageManager)

    companion object {
        const val RUNNING_ID = 4101
        const val PAUSED_ID = 4102
        const val CHANNEL_SERVICE = "blocking_status"
        const val CHANNEL_PROBLEM = "blocking_problem"
        private const val KEY_ASKED = "paused_asked"
    }
}
