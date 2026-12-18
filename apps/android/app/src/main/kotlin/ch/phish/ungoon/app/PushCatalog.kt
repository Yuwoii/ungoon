package ch.phish.ungoon.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import androidx.annotation.StringRes
import ch.phish.ungoon.R

/**
 * ON-7. The ids of the first four are part of the contract with the server (`backend/android-push-keys.json`); the two
 * of the blocking service are made there. Never change the id of one that was released: the person's choice hangs on it.
 */
enum class Channel(val id: String, @StringRes val title: Int, @StringRes val about: Int, val importance: Int) {
    REQUEST(
        "request", R.string.android_channel_request, R.string.android_channel_request_about,
        NotificationManager.IMPORTANCE_HIGH,
    ),
    PARTNER(
        "partner", R.string.android_channel_partner, R.string.android_channel_partner_about,
        NotificationManager.IMPORTANCE_DEFAULT,
    ),
    HARD_MOMENT(
        "hard_moment", R.string.android_channel_hard_moment, R.string.android_channel_hard_moment_about,
        NotificationManager.IMPORTANCE_HIGH,
    ),
    SQUAD(
        "squad", R.string.android_channel_squad, R.string.android_channel_squad_about,
        NotificationManager.IMPORTANCE_DEFAULT,
    ),
    REMINDER(
        "reminder", R.string.android_channel_reminder, R.string.android_channel_reminder_about,
        NotificationManager.IMPORTANCE_DEFAULT,
    ),
    ;

    companion object {
        /** Every time the app starts: a new language gets the new names. */
        fun createAll(context: Context) = context.getSystemService(NotificationManager::class.java)
            .createNotificationChannels(
                entries.map { channel ->
                    NotificationChannel(channel.id, context.getString(channel.title), channel.importance)
                        .apply { description = context.getString(channel.about) }
                },
            )
    }
}

/** The words for one type of push. */
data class PushText(@StringRes val body: Int, val channel: Channel, @StringRes val title: Int? = null)

/**
 * The text of every push, for one that arrives while the app is open (else Android shows it by the key). No argument
 * ever: Google can read a push. `PushCatalogTest` compares this with the server's list.
 */
object PushCatalog {
    val texts: Map<String, PushText> = mapOf(
        "unlock_requested" to PushText(R.string.push_unlock_requested_discreet_generic, Channel.REQUEST),
        "unlock_approved" to PushText(R.string.push_unlock_approved_discreet_generic, Channel.REQUEST),
        "unlock_denied" to PushText(R.string.push_unlock_denied_discreet_generic, Channel.REQUEST),
        "unlock_expired" to PushText(R.string.push_unlock_expired_discreet_generic, Channel.REQUEST),
        "weakening_requested" to PushText(R.string.push_weakening_requested_discreet_change_generic, Channel.REQUEST),
        "weakening_approved" to PushText(R.string.push_weakening_approved_discreet_generic, Channel.REQUEST),
        "weakening_denied" to PushText(R.string.push_weakening_denied_discreet_generic, Channel.REQUEST),
        "weakening_expired" to PushText(R.string.push_weakening_expired_discreet_generic, Channel.REQUEST),
        "partner_paired" to PushText(R.string.push_partner_paired_generic, Channel.PARTNER),
        "partner_back_requested" to PushText(R.string.push_partner_back_requested_generic, Channel.PARTNER),
        "partner_unpaired" to PushText(R.string.push_partner_unpaired_generic, Channel.PARTNER),
        "auth_revoked" to PushText(R.string.push_auth_revoked_generic, Channel.PARTNER),
        "web_blocker_off" to PushText(R.string.push_module_weakened_discreet_change_generic, Channel.PARTNER),
        "heartbeat_missing" to PushText(R.string.push_heartbeat_missing_generic, Channel.PARTNER),
        "back_online" to PushText(R.string.push_back_online_generic, Channel.PARTNER),
        "protection_restored" to PushText(R.string.push_protection_restored_generic, Channel.PARTNER),
        "module_weakened" to PushText(R.string.push_module_weakened_discreet_change_generic, Channel.PARTNER),
        "weakening_started" to PushText(R.string.push_weakening_started_discreet_change_generic, Channel.PARTNER),
        "weakening_cancelled" to PushText(R.string.push_weakening_cancelled_discreet_change_generic, Channel.PARTNER),
        "threshold_raised" to PushText(R.string.push_threshold_raised_generic, Channel.PARTNER),
        "sos" to PushText(R.string.push_sos_none_generic, Channel.HARD_MOMENT, R.string.push_sos_title),
        "squad_member_joined" to PushText(R.string.push_squad_member_joined_generic, Channel.SQUAD),
        "squad_rough_week" to PushText(R.string.push_squad_rough_week_discreet, Channel.SQUAD),
        "squad_cheer" to PushText(R.string.push_squad_cheer_generic, Channel.SQUAD),
        "squad_removed" to PushText(R.string.push_squad_removed, Channel.SQUAD),
        "squad_week_complete" to PushText(R.string.push_squad_week_complete_generic, Channel.SQUAD),
    )
}
