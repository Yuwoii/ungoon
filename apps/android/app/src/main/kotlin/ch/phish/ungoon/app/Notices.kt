package ch.phish.ungoon.app

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import ch.phish.ungoon.MainActivity
import ch.phish.ungoon.R
import ch.phish.ungoon.state.PushMessage

/** Shows notifications to the person themselves. None names a module, an app or another person. */
class Notices(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)
    private val appName get() = context.getString(R.string.app_name)

    /** A push that arrived while the app is open. An unknown type (newer server) shows nothing. */
    fun push(message: PushMessage) {
        val text = PushCatalog.texts[message.type] ?: return
        val title = text.title?.let(context::getString) ?: appName
        post("push-${message.requestId ?: message.type}", text.channel, title, context.getString(text.body), message)
    }

    /** TA-3a. */
    fun checkInReminder() = post(
        CHECK_IN, Channel.REMINDER, appName, context.getString(R.string.android_checkin_reminder, appName),
        PushMessage(PushMessage.CHECK_IN_REMINDER),
    )

    /** SQ-6. Discreet: says nothing about a squad (PR-5). */
    fun squadReminder(isDiscreet: Boolean) = post(
        SQUAD, if (isDiscreet) Channel.REMINDER else Channel.SQUAD, appName,
        if (isDiscreet) {
            context.getString(R.string.common_you_have_a_weekly_reminder_in, appName)
        } else {
            context.getString(R.string.common_how_was_your_week_your_squads_weekly)
        },
        PushMessage(PushMessage.SQUAD_REMINDER),
    )

    fun clearCheckInReminder() = manager.cancel(CHECK_IN, ID)

    fun clearSquadReminder() = manager.cancel(SQUAD, ID)

    @SuppressLint("MissingPermission") // without the permission Android drops it, which is what the person chose
    private fun post(tag: String, channel: Channel, title: String, text: String, message: PushMessage) {
        val notification = Notification.Builder(context, channel.id)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(open(tag, message))
            .setAutoCancel(true)
            .build()
        manager.notify(tag, ID, notification)
    }

    /** Carries the closed word and the id of the push, nothing else. */
    private fun open(tag: String, message: PushMessage): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction("notice.$tag")
            .putExtra(PushMessage.KEY_TYPE, message.type)
            .putExtra(PushMessage.KEY_REQUEST, message.requestId?.toString())
        return PendingIntent.getActivity(
            context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private companion object {
        const val ID = 1
        const val CHECK_IN = "check-in"
        const val SQUAD = "squad-week"
    }
}
