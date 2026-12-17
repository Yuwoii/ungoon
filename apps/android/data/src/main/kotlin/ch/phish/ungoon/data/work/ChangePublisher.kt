package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.rules.Outcome

/**
 * Uploads "my whole set" (module states, streak counts, squad streak), and only when it differs from what the server
 * last accepted. One upload at a time; a change during one makes it run once more. A failure keeps the last accepted
 * value, so the next occasion tries again.
 */
class ChangePublisher<T : Any> {
    private val lock = Any()
    private var accepted: T? = null
    private var isSending = false
    private var isAskedAgain = false

    /** Counts [forget] calls: an answer from before must not count as accepted afterwards. */
    private var era = 0

    /** What the server last accepted; null = nothing since the app started or [forget]. */
    val published: T? get() = synchronized(lock) { accepted }

    /** Unpaired or signed out: the next partner needs everything. */
    fun forget() = synchronized(lock) {
        accepted = null
        era += 1
    }

    /**
     * [isAllowed] gets the very value that goes out next and may take its time. PA-8: let it clear the kinds in that
     * value, not those the phone has now; a module added meanwhile is in the next value, which is asked about again.
     */
    suspend fun publishIfNeeded(
        isAllowed: suspend (T) -> Boolean,
        current: () -> T,
        send: suspend (T) -> Outcome<Unit, *>,
    ) {
        synchronized(lock) {
            isAskedAgain = true
            if (isSending) return
            isSending = true
        }
        var isFinished = false
        try {
            while (!isFinished) {
                synchronized(lock) { isAskedAgain = false }
                val hasFailed = !sendOnce(current(), isAllowed, send)
                // In one step with the check, so that no call can slip in between.
                isFinished = synchronized(lock) {
                    val stops = hasFailed || !isAskedAgain
                    if (stops) isSending = false
                    stops
                }
            }
        } finally {
            if (!isFinished) synchronized(lock) { isSending = false }
        }
    }

    /** False = the upload failed. */
    private suspend fun sendOnce(
        value: T,
        isAllowed: suspend (T) -> Boolean,
        send: suspend (T) -> Outcome<Unit, *>,
    ): Boolean {
        val before = synchronized(lock) { if (value == accepted) return true else era }
        if (!isAllowed(value)) return true
        val isOutdated = synchronized(lock) { (era != before).also { if (it) isAskedAgain = true } }
        // Unpaired or signed out while it was asked: begin again.
        if (isOutdated) return true
        if (send(value) is Outcome.Refused) return false
        synchronized(lock) { if (era == before) accepted = value else isAskedAgain = true }
        return true
    }
}
