package ch.phish.ungoon.blocking.phone

import android.app.usage.UsageEvents
import android.app.usage.UsageEvents.Event
import android.app.usage.UsageEventsQuery
import android.app.usage.UsageStatsManager
import android.content.Context
import android.os.Build
import androidx.annotation.RequiresApi
import ch.phish.ungoon.blocking.EngineLog
import ch.phish.ungoon.blocking.kind
import ch.phish.ungoon.core.blocking.visibility.ReadWindow
import ch.phish.ungoon.core.blocking.visibility.SignalType
import ch.phish.ungoon.core.blocking.visibility.UsageSignal

/** Null = no answer. Ask only with usage access on: without it the system answers with an empty list, not an error. */
internal fun interface UsageReader {
    fun read(window: ReadWindow): List<UsageSignal>?
}

internal class AndroidUsageReader(context: Context) : UsageReader {
    private val usage = context.getSystemService(UsageStatsManager::class.java)

    override fun read(window: ReadWindow): List<UsageSignal>? = try {
        // Null while the phone was not unlocked since it started.
        (if (Build.VERSION.SDK_INT >= 35) query(window) else usage.queryEvents(window.fromMs, window.toMs))?.signals()
    } catch (e: RuntimeException) {
        EngineLog.write { "ev=usage_failed kind=${e.kind}" }
        null
    }

    /** The older call may go away one day, and this one sends only the event types we need. */
    @RequiresApi(35)
    private fun query(window: ReadWindow): UsageEvents? = usage.queryEvents(
        UsageEventsQuery.Builder(window.fromMs, window.toMs).setEventTypes(*signalTypes.keys.toIntArray()).build(),
    )

    private fun UsageEvents.signals(): List<UsageSignal> = buildList {
        val event = Event()
        while (getNextEvent(event)) toSignal(event)?.let(::add)
    }

    internal companion object {
        val signalTypes: Map<Int, SignalType> = mapOf(
            Event.ACTIVITY_RESUMED to SignalType.RESUMED,
            Event.ACTIVITY_PAUSED to SignalType.PAUSED,
            Event.ACTIVITY_STOPPED to SignalType.STOPPED,
            Event.SCREEN_INTERACTIVE to SignalType.SCREEN_ON,
            Event.SCREEN_NON_INTERACTIVE to SignalType.SCREEN_OFF,
            Event.DEVICE_SHUTDOWN to SignalType.SHUTDOWN,
            Event.DEVICE_STARTUP to SignalType.STARTUP,
        )

        fun toSignal(event: Event): UsageSignal? = signalTypes[event.eventType]?.let { type ->
            UsageSignal(type, event.timeStamp, event.packageName.orEmpty(), event.className.orEmpty())
        }
    }
}
