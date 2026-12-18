package ch.phish.ungoon.blocking

import android.app.ActivityManager
import android.content.Context
import android.os.Build

/** One start of our process. [id] tells it from the others. */
internal data class StartRecord(val id: String, val wasForceStopped: Boolean)

/** Newest first, only the last few. Empty when the system does not say. */
internal fun interface StartRecords {
    fun read(): List<StartRecord>
}

/**
 * Finds out that we were force-stopped. The system writes down each start of our process, but the record of the running
 * one can come after the process already asks (seen once on API 36). So this is asked more than once and looks at
 * every record since the last time, not only at the newest.
 */
internal class ForceStops(private val records: StartRecords, private val memory: ForceStopMemory) {
    /** True = one that has not been found before. */
    @Synchronized
    fun look(): Boolean {
        val all = records.read()
        val seen = memory.lastSeenStart
        // The first time ever, older ones say nothing: there was no blocking to stop.
        val fresh = if (seen == null) all.take(1) else all.takeWhile { it.id != seen }
        val isFound = fresh.any { it.wasForceStopped }
        EngineLog.write { "ev=start_records all=${all.size} new=${fresh.size} force_stopped=$isFound" }
        all.firstOrNull()?.let { if (it.id != seen) memory.lastSeenStart = it.id }
        return isFound
    }
}

/** Only Android 15+ says so for certain. On older versions the reasons look like many harmless ones: no claim. */
internal class AndroidStartRecords(context: Context) : StartRecords {
    private val activities = context.getSystemService(ActivityManager::class.java)

    override fun read(): List<StartRecord> {
        if (Build.VERSION.SDK_INT < 35) return emptyList()
        return try {
            activities.getHistoricalProcessStartReasons(MAX).map {
                val began = it.startupTimestamps.values.minOrNull() ?: 0
                StartRecord("${it.pid}-$began", it.wasForceStopped())
            }
        } catch (e: RuntimeException) {
            EngineLog.write { "ev=start_records_failed kind=${e.kind}" }
            emptyList()
        }
    }

    private companion object {
        const val MAX = 10
    }
}
