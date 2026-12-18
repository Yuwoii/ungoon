package ch.phish.ungoon.blocking

import android.app.ActivityManager
import android.app.ApplicationStartInfo
import android.content.Context
import android.os.Build
import java.util.concurrent.Executors
import java.util.function.Consumer

/**
 * One start of ours. [id] tells it from the others. [process] is set for a screen that started in a process that was
 * already running (warm or hot start): its [wasForceStopped] repeats the one of that process's own start.
 */
internal data class StartRecord(val id: String, val wasForceStopped: Boolean, val process: Int? = null)

/** Newest first, only the last few. Empty when the system does not say. */
internal interface StartRecords {
    fun read(): List<StartRecord>

    /** [then] runs once, on any thread, when the system has finished the record of one of our starts. */
    fun whenOneIsDone(then: () -> Unit) {}
}

/**
 * Finds out that we were force-stopped. The system writes down each start of our process, but late: the record of an
 * activity start is only added once the launch is known, and it is then sorted by the time the start began, so it can
 * land below the record of a later start that came first. So this is asked more than once and looks at every record
 * it has not seen before, wherever it is in the list, not only at those above the newest it knew.
 */
internal class ForceStops(
    private val records: StartRecords,
    private val memory: ForceStopMemory,
    private val ownProcess: Int,
) {
    /** One process can only have been force-stopped once, before it began. */
    private var isFoundHere = false

    /** True = one that has not been found before. */
    @Synchronized
    fun look(): Boolean {
        val all = records.read()
        val seen = memory.seenStarts
        // The first time ever, older ones say nothing: there was no blocking to stop.
        val fresh = if (seen == null) all.take(1) else all.filter { it.id !in seen }
        // A screen of an earlier process repeats what that process already found (or could not tell any more).
        val isFound = !isFoundHere && fresh.any { it.wasForceStopped && it.process in setOf(null, ownProcess) }
        if (isFound) isFoundHere = true
        EngineLog.write { "ev=start_records all=${all.size} new=${fresh.size} force_stopped=$isFound" }
        // Empty = the system did not answer; what we knew stays.
        val ids = all.mapTo(HashSet()) { it.id }
        if (ids.isNotEmpty() && ids != seen) memory.seenStarts = ids
        return isFound
    }
}

/** Only Android 15+ says so for certain. On older versions the reasons look like many harmless ones: no claim. */
internal class AndroidStartRecords(context: Context) : StartRecords {
    private val activities = context.getSystemService(ActivityManager::class.java)
    private val calls by lazy { Executors.newSingleThreadExecutor() }

    override fun read(): List<StartRecord> {
        if (Build.VERSION.SDK_INT < 35) return emptyList()
        return try {
            activities.getHistoricalProcessStartReasons(MAX).map {
                val began = it.startupTimestamps.values.minOrNull() ?: 0
                val isCold = it.startType == ApplicationStartInfo.START_TYPE_COLD
                StartRecord("${it.pid}-$began", it.wasForceStopped(), process = if (isCold) null else it.pid)
            }
        } catch (e: RuntimeException) {
            EngineLog.write { "ev=start_records_failed kind=${e.kind}" }
            emptyList()
        }
    }

    /** The system calls back once, for the next start of ours whose first frame is drawn: also a warm one. */
    override fun whenOneIsDone(then: () -> Unit) {
        if (Build.VERSION.SDK_INT < 35) return
        try {
            activities.addApplicationStartInfoCompletionListener(
                calls,
                object : Consumer<ApplicationStartInfo> {
                    override fun accept(done: ApplicationStartInfo) {
                        activities.removeApplicationStartInfoCompletionListener(this)
                        then()
                    }
                },
            )
        } catch (e: RuntimeException) {
            EngineLog.write { "ev=start_listener_failed kind=${e.kind}" }
        }
    }

    private companion object {
        const val MAX = 10
    }
}
