package ch.phish.ungoon.blocking

import android.app.Application
import android.content.Context
import android.os.Process
import ch.phish.ungoon.blocking.cover.Covers
import ch.phish.ungoon.blocking.phone.AndroidPermissionReader
import ch.phish.ungoon.blocking.phone.AndroidPhone
import ch.phish.ungoon.blocking.phone.AndroidSystemFacts
import ch.phish.ungoon.blocking.phone.AndroidUsageReader
import ch.phish.ungoon.blocking.phone.AppCatalog
import ch.phish.ungoon.blocking.service.ServiceNotice
import ch.phish.ungoon.blocking.service.ServiceStarter
import ch.phish.ungoon.blocking.service.Watchdog
import ch.phish.ungoon.blocking.service.WatchService
import ch.phish.ungoon.core.rules.LocalCalendar
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch
import java.time.ZoneId

/**
 * Puts the parts together, once per process. Whoever comes first makes it: the app, the service, a receiver or the
 * block activity. None of them needs the others, so blocking works before the app has drawn anything.
 */
internal class Engine private constructor(private val app: Application) {
    val context: Context get() = app
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    val phone = AndroidPhone(app)
    val catalog = AppCatalog(app)
    val facts = AndroidSystemFacts(app)
    val plans = PlanStore(PlanFile(app), phone)
    private val permissions = AndroidPermissionReader(app)
    private val usage = AndroidUsageReader(app)
    private val forceStopMemory = StoredForceStop(app)
    private val startRecords = AndroidStartRecords(app)
    private val forceStops = ForceStops(startRecords, forceStopMemory, Process.myPid())
    val health = EngineHealth(phone, permissions, forceStopMemory, scope)
    val notice = ServiceNotice(app)
    val watchdog = Watchdog(app)
    val covers = Covers(app, phone::isPinned, catalog::launchIntent, onOwnScreen = ::ownScreenCame)

    @Volatile
    private var service: WatchService? = null
    private val starter = ServiceStarter(
        context = app,
        isNeeded = ::isNeeded,
        isRunning = { health.facts.value.isServiceRunning },
        isScreenOn = phone::isScreenOn,
        mayUseOverlay = { health.permissions.value.overlay == true },
        notice = notice,
        watchdog = watchdog,
    )

    /** There is something to block. */
    val isNeeded: Boolean get() = plans.current.modules.isNotEmpty()

    init {
        lookForForceStop()
        lookWhenAStartIsDone()
        scope.launch {
            for (pause in recordsComeLate) {
                delay(pause)
                lookForForceStop()
            }
        }
        scope.launch {
            health.permissions.drop(1).collect { now ->
                service?.run {
                    notice.updateRunning(now.isApproved)
                    lookNow()
                }
                ensureRunning("permission")
            }
        }
    }

    fun newWatcher() = Watcher(
        phone = phone,
        permissions = permissions,
        usage = usage,
        facts = facts,
        plans = plans,
        covers = covers,
        health = health,
        calendar = ::calendar,
        installTimes = catalog::installTimes,
    )

    fun calendar() = LocalCalendar(ZoneId.systemDefault())

    /** [done] runs on the main thread when the try is over. */
    fun ensureRunning(from: String, done: () -> Unit = {}) {
        scope.launch(Dispatchers.Main) { starter.ensure(from, done) }
    }

    /** The plan in force changed: the service starts, looks at once, or goes. */
    fun planChanged() {
        scope.launch(Dispatchers.Main) {
            val running = service
            when {
                !isNeeded -> {
                    running?.end()
                    watchdog.cancel()
                    notice.resumed()
                }
                running != null && health.facts.value.isServiceRunning -> running.lookNow()
                else -> starter.ensure("plan")
            }
        }
    }

    fun packagesChanged() = health.refresh()

    fun serviceCreated(service: WatchService) {
        this.service = service
    }

    fun serviceRuns(isRunning: Boolean) {
        health.serviceRuns(isRunning)
        notice.resumed()
    }

    /** The system or we ended it. Not called when the whole process dies; then the watchdog notices. */
    fun serviceGone(service: WatchService) {
        if (this.service === service) this.service = null
        health.serviceRuns(false)
        covers.serviceEnded()
        EngineLog.write { "ev=service_gone needed=$isNeeded" }
        if (!isNeeded) return
        // The watchdog repairs it, and asks the person only if it cannot.
        watchdog.push()
    }

    /** Any screen of ours in front is a moment in which Android lets us start the service. */
    private fun ownScreenCame() {
        scope.launch { health.refresh() }
        ensureRunning("screen")
    }

    private fun lookForForceStop() {
        if (forceStops.look() && isNeeded) health.forceStopFound()
    }

    /**
     * The moment the system has written a start of ours down is the earliest it can tell. If it lost the record of
     * this start (it can, when the launch is reported before the process exists), the next screen of ours that
     * starts carries the force stop too.
     */
    private fun lookWhenAStartIsDone() {
        startRecords.whenOneIsDone {
            lookForForceStop()
            lookWhenAStartIsDone()
        }
    }

    companion object {
        /** The record of our own start may be missing at first ([ForceStops]). */
        private val recordsComeLate = listOf(3_000L, 30_000L)

        @Volatile
        private var instance: Engine? = null

        fun get(context: Context): Engine = instance ?: synchronized(this) {
            instance ?: Engine(context.applicationContext as Application).also { instance = it }
        }
    }
}

/** Two small facts; no reason to put them into the plan. */
private class StoredForceStop(context: Context) : ForceStopMemory {
    private val stored = context.getSharedPreferences("blocking_engine", Context.MODE_PRIVATE)
    override var isUntold: Boolean
        get() = stored.getBoolean(KEY, false)
        set(value) = stored.edit().putBoolean(KEY, value).apply()
    override var seenStarts: Set<String>?
        get() = stored.getStringSet(KEY_SEEN, null)?.toSet()
        set(value) = stored.edit().putStringSet(KEY_SEEN, value).apply()

    private companion object {
        const val KEY = "force_stop_untold"
        const val KEY_SEEN = "seen_starts"
    }
}
