package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.state.DeviceStateStore
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.time.Duration
import java.time.Instant

/**
 * TA-1, TA-6: reports for my partner. Each one is on the disk before it is sent and keeps the time it happened, so
 * being offline, or the app being stopped, does not hide it. It holds the payload the server gets and nothing more.
 *
 * The server pushes a weakening to my partner each time it gets it. So a report that was sent once and is still here
 * (the answer was lost, the server failed after storing it, or the app died) goes out again only after [hasReport] said
 * that the server does not have it.
 */
class TamperQueue(
    private val store: DeviceStateStore,
    private val mayName: suspend (Set<ModuleKind>) -> Boolean,
    private val send: suspend (TamperEventPayload) -> Outcome<Unit, PartnerError>,
    private val hasReport: suspend (TamperEventPayload) -> Outcome<Boolean, PartnerError>,
) {
    private val sending = Mutex()

    /** Nothing is reported, or kept, without a partner. [canSend] false (signed out): only kept, for later. */
    suspend fun report(event: TamperEventPayload, hasPartner: Boolean, now: Instant, canSend: Boolean = true) {
        if (!hasPartner) return
        store.update { it.copy(tamperQueue = (it.tamperQueue + event).takeLast(LIMIT)) }
        if (canSend) flush(hasPartner, now)
    }

    /** At every start, return to the front, regained connection and check-in. */
    suspend fun flush(hasPartner: Boolean, now: Instant) {
        if (!hasPartner) return
        sending.withLock {
            store.update { snapshot ->
                // The server refuses older ones for good.
                val queue = snapshot.tamperQueue.filter { it.detectedAt > now - oldest }
                snapshot.copy(tamperQueue = queue, tamperTried = snapshot.tamperTried.filter { it in queue })
            }
            var refusals = 0
            for (event in store.snapshot?.tamperQueue.orEmpty()) {
                val kind = event.moduleKind
                // PA-8: one that names a module waits; "protection off" names none and always goes.
                if (kind != null && !mayName(setOf(kind))) continue
                when (deliver(event)) {
                    null -> remove(event)
                    PartnerError.Server -> {
                        // Perhaps a fault of the server, perhaps of this one report: let the others pass.
                        moveToEnd(event)
                        refusals += 1
                        if (refusals >= REFUSALS_PER_RUN) return
                    }
                    PartnerError.Offline, PartnerError.NotSignedIn, is PartnerError.RateLimited -> return
                    else -> remove(event)
                }
            }
        }
    }

    /** The pairing they were for is over. */
    suspend fun clear() {
        store.update { it.copy(tamperQueue = emptyList(), tamperTried = emptyList()) }
    }

    /** Null = nothing left to send of this one. */
    private suspend fun deliver(event: TamperEventPayload): PartnerError? {
        if (store.snapshot?.tamperTried?.contains(event) == true) {
            val isThere = hasReport(event).getOrElse { return it }
            if (isThere) return null
        }
        // Unpaired or signed out while this was under way.
        if (store.snapshot?.tamperQueue?.contains(event) != true) return null
        // Noted before it goes out, so that it also counts when the app dies now.
        store.update { if (event in it.tamperTried) it else it.copy(tamperTried = it.tamperTried + event) }
        return send(event).errorOrNull
    }

    private suspend fun remove(event: TamperEventPayload) {
        store.update { it.copy(tamperQueue = it.tamperQueue - event, tamperTried = it.tamperTried - event) }
    }

    private suspend fun moveToEnd(event: TamperEventPayload) {
        store.update { if (event in it.tamperQueue) it.copy(tamperQueue = it.tamperQueue - event + event) else it }
    }

    companion object {
        /** The newest are kept. */
        const val LIMIT = 50
        private const val REFUSALS_PER_RUN = 3
        private val oldest: Duration = Duration.ofDays(30)
    }
}
