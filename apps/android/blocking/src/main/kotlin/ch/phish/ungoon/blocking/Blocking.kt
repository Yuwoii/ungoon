package ch.phish.ungoon.blocking

import android.content.Context
import ch.phish.ungoon.blocking.api.BlockingAdapter
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

/** The way into the real engine. Everything else is in the `api` package. */
object Blocking {
    /**
     * Always the same one. **Ask for it in `Application.onCreate`**: from then on the engine follows our own screens
     * and the permissions.
     */
    fun adapter(context: Context): BlockingAdapter = adapter ?: synchronized(this) {
        adapter ?: AndroidBlockingAdapter(Engine.get(context)).also { adapter = it }
    }

    /**
     * Starts the service again when it should run and does not. For the app's WorkManager jobs (the check-in): they
     * survive "Stop" in the list of active apps and, unlike our alarm, most battery savers. Returns when the try is
     * over; `health` says how it ended.
     */
    suspend fun repair(context: Context) = suspendCancellableCoroutine { waiting ->
        Engine.get(context).ensureRunning("work") { if (waiting.isActive) waiting.resume(Unit) }
    }

    @Volatile
    private var adapter: BlockingAdapter? = null
}
