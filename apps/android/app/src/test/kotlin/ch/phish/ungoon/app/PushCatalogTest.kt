package ch.phish.ungoon.app

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.res.Configuration
import androidx.test.core.app.ApplicationProvider
import ch.phish.ungoon.R
import ch.phish.ungoon.state.PushMessage
import ch.phish.ungoon.state.SquadReminderPlan
import ch.phish.ungoon.core.rules.LocalDay
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.io.File
import java.time.Duration
import java.time.Instant
import java.util.Locale

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class PushCatalogTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val manager = context.getSystemService(NotificationManager::class.java)
    private val shown get() = shadowOf(manager).allNotifications

    private fun inLanguage(tag: String) = context.createConfigurationContext(
        Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(tag)) },
    )

    /** The contract with the server; the file also feeds the server's own test. */
    @Test fun everyPushOfTheServerHasItsTextAndChannel() {
        val file = generateSequence(File("").absoluteFile) { it.parentFile }
            .map { File(it, "backend/android-push-keys.json") }.first(File::exists)
        val messages = Json.parseToJsonElement(file.readText()).jsonObject.getValue("messages").jsonObject
        assertEquals(messages.keys, PushCatalog.texts.keys)
        val names = context.resources
        messages.forEach { (type, message) ->
            val text = PushCatalog.texts.getValue(type)
            fun word(key: String) = message.jsonObject[key]?.jsonPrimitive?.content
            assertEquals(type, word("body"), names.getResourceEntryName(text.body))
            assertEquals(type, word("title"), text.title?.let(names::getResourceEntryName))
            assertEquals(type, word("channel"), text.channel.id)
        }
    }

    @Test fun noPushTextHasAPlaceholderAndBothLanguagesDiffer() {
        val german = inLanguage("de-CH")
        PushCatalog.texts.values.forEach {
            assertFalse("%" in context.getString(it.body))
            assertFalse(context.getString(it.body) == german.getString(it.body))
        }
    }

    @Test fun aPushInTheOpenAppSaysNoMoreThanAndroidWould() {
        val notices = Notices(context)
        Channel.createAll(context)
        notices.push(PushMessage("from_a_newer_server"))
        assertTrue(shown.isEmpty())
        notices.push(PushMessage("sos"))
        notices.push(PushMessage("sos"))
        val notification = shown.single()
        assertEquals("hard_moment", notification.channelId)
        assertEquals(context.getString(R.string.push_sos_title), notification.extras.getString(Notification.EXTRA_TITLE))
        val intent = shadowOf(notification.contentIntent).savedIntent
        assertEquals(setOf(PushMessage.KEY_TYPE, PushMessage.KEY_REQUEST), intent.extras!!.keySet())
        assertEquals("sos", intent.getStringExtra(PushMessage.KEY_TYPE))
    }

    @Test fun aDiscreetReminderNamesNoSquad() {
        Channel.createAll(context)
        Notices(context).squadReminder(isDiscreet = true)
        val notification = shown.single()
        assertEquals("reminder", notification.channelId)
        assertFalse("squad" in notification.extras.getString(Notification.EXTRA_TEXT)!!.lowercase())
    }

    @Test fun remindersArePlannedReplacedAndCancelled() {
        val alarms = Alarms(context) { Instant.parse("2026-12-16T12:00:00Z") }
        val manager = shadowOf(context.getSystemService(android.app.AlarmManager::class.java))
        alarms.planCheckInReminders(listOf(Duration.ofHours(24), Duration.ofHours(30)))
        alarms.planCheckInReminders(listOf(Duration.ofHours(3)))
        assertEquals(1, manager.scheduledAlarms.size)
        alarms.planCheckInReminders(emptyList())
        assertEquals(0, manager.scheduledAlarms.size)
        val plan = SquadReminderPlan(
            listOf(LocalDay(2026, 12, 13), LocalDay(2026, 12, 20)), 18, isDiscreet = true, "Europe/Zurich", clearsShown = true,
        )
        alarms.planSquadReminders(plan)
        // The past one is left out.
        assertEquals(Instant.parse("2026-12-20T17:00:00Z").toEpochMilli(), manager.scheduledAlarms.single().triggerAtMs)
        alarms.planSquadReminders(plan.copy(days = emptyList()))
        assertNull(manager.scheduledAlarms.firstOrNull())
    }
}
