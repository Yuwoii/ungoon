package ch.phish.ungoon.state

import ch.phish.ungoon.blocking.api.BlockingAdapter
import ch.phish.ungoon.blocking.api.BlockingPlan
import ch.phish.ungoon.blocking.api.ChangeResult
import ch.phish.ungoon.blocking.api.change
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.DeviceClock
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.TimeReference
import ch.phish.ungoon.data.net.ServerTimeSample
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.data.state.DeviceStateStore
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.data.work.ServerTime
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.time.Instant

/** The moment a change happens, in trusted time (SC-6). */
class Moment(val reading: ClockReading, val now: Instant, val calendar: LocalCalendar)

/** How a change of something that blocks ended. */
enum class EditResult {
    DONE,

    /** The rules say no, or there was nothing to change. */
    REFUSED,

    /** Not saved, so everything is as it was. Show an error with "Try again". */
    NOT_SAVED,

    /** Saved, but the blocking could not be loosened (yet): never say "open". */
    NOT_LIFTED,
}

/**
 * The stored state and the blocking that follows from it. **Everything that touches modules, counts, opens, pending
 * changes or the trusted clock goes through [changeBlocking] or [updateCounts]**: one change at a time, the engine
 * tightened first and loosened last (`BlockingAdapter`). Other fields use [update].
 *
 * No network call may run inside a change: the lock would wait for it.
 */
class DeviceState(
    private val store: DeviceStateStore,
    private val clock: DeviceClock,
    val calendar: () -> LocalCalendar,
    private val blocking: BlockingAdapter,
) {
    private val turn = Mutex()

    /** A day ended in some change and nobody has uploaded the new counts yet. */
    private var isDayClosed = false

    val stored: StateFlow<StoredState> get() = store.state

    /** Null before the first load and while the file cannot be read. */
    val snapshot: DeviceSnapshot? get() = store.snapshot

    /** False: nothing may be saved, and "no module" is not known to be true. */
    val isReadable: Boolean get() = snapshot != null

    suspend fun load(): StoredState = store.load()

    fun now(): Instant = (snapshot?.timeReference ?: TimeReference()).trustedNow(clock.read())

    fun reading(): ClockReading = clock.read()

    /** Anything that has nothing to do with blocking. False = not on the disk (it still counts in memory). */
    suspend fun update(change: (DeviceSnapshot) -> DeviceSnapshot): Boolean = store.update(change)

    /**
     * One change of what is blocked. [change] gets the state already rolled over to today, must be free of side
     * effects (it can run twice), and answers null for "refused".
     *
     * [isOpen]: the change lets the person into an app. Android counts first and opens then, so when the engine does
     * not open, the count is taken back: a failed open costs nothing (as on the iPhone).
     */
    suspend fun changeBlocking(
        isOpen: Boolean = false,
        change: (DeviceSnapshot, Moment) -> DeviceSnapshot?,
    ): EditResult = exclusively {
        val stored = (store.load() as? StoredState.Ready)?.snapshot
        // Until the person knows that the earlier settings are gone, the engine keeps its old plan.
        if (stored == null || stored.lostEarlierState) return@exclusively EditResult.NOT_SAVED
        val moment = moment(stored)
        val before = stored.rolledOver(moment)
        val wanted = change(before, moment) ?: return@exclusively EditResult.REFUSED
        // Fields outside this lock can move until the save, such as a request that is just being withdrawn.
        var isRefused = false
        val result = blocking.change(wanted.plan(moment.now)) {
            val isSaved = store.update { newest ->
                change(newest.rolledOver(moment), moment) ?: newest.also { isRefused = true }
            }
            isSaved && !isRefused
        }
        if (isRefused) return@exclusively EditResult.REFUSED
        if (result == ChangeResult.NOT_SAVED || result == ChangeResult.NOT_LIFTED && isOpen) {
            store.update { it.undone(before, wanted) }
        }
        if (result != ChangeResult.NOT_TIGHTENED) noteDayClose(stored, before)
        when (result) {
            ChangeResult.DONE -> EditResult.DONE
            ChangeResult.NOT_TIGHTENED, ChangeResult.NOT_SAVED -> EditResult.NOT_SAVED
            ChangeResult.NOT_LIFTED -> EditResult.NOT_LIFTED
        }
    }

    /** A change of counters or waits that opens and closes nothing. */
    suspend fun updateCounts(change: (DeviceSnapshot, Moment) -> DeviceSnapshot): Boolean = exclusively {
        val stored = (store.load() as? StoredState.Ready)?.snapshot ?: return@exclusively false
        val moment = moment(stored)
        noteDayClose(stored, stored.rolledOver(moment))
        store.update { change(it.rolledOver(moment), moment) }
    }

    /** At every start and return: anchors the trusted clock and closes the days that ended. */
    suspend fun observeClock() {
        exclusively {
            store.update { it.copy(timeReference = it.timeReference.observe(clock.read())) }
        }
        updateCounts { snapshot, _ -> snapshot }
    }

    /** SC-6: the time of a server answer. The engine gets it too: it blocks without the app. */
    suspend fun adoptServerTime(sample: ServerTimeSample) = exclusively {
        val stored = snapshot ?: return@exclusively
        val better = ServerTime.adopt(stored.timeReference, sample) ?: return@exclusively
        store.update { it.copy(timeReference = better) }
        if (!stored.lostEarlierState) snapshot?.let { blocking.apply(it.plan(now())) }
    }

    /** True once after a day ended. */
    fun takeDayClose(): Boolean = isDayClosed.also { isDayClosed = false }

    /** Work that has to see the engine and the state at rest, such as the self-check. */
    suspend fun <T> exclusively(work: suspend () -> T): T = withContext(NonCancellable) { turn.withLock { work() } }

    suspend fun confirmLossShown(): Boolean = store.confirmLossShown()

    suspend fun eraseJournal(): Boolean = store.eraseJournal()

    private fun moment(snapshot: DeviceSnapshot): Moment {
        val reading = clock.read()
        return Moment(reading, snapshot.timeReference.trustedNow(reading), calendar())
    }

    private fun noteDayClose(before: DeviceSnapshot, after: DeviceSnapshot) {
        if (after.streakDays != before.streakDays) isDayClosed = true
    }
}

/** What the engine has to do for this state. The only way the app makes a plan. */
internal fun DeviceSnapshot.plan(now: Instant): BlockingPlan =
    BlockingPlan.of(modules, runtimes, sessions, timeReference, now)

/**
 * Takes the change from [before] to [wanted] back: everything that decides about blocking, and the notes and requests
 * the change removed. The rest stays, because it may have been written meanwhile. The clock is never turned back.
 */
private fun DeviceSnapshot.undone(before: DeviceSnapshot, wanted: DeviceSnapshot): DeviceSnapshot {
    val deleted = before.modules.map { it.id }.toSet() - wanted.modules.map { it.id }.toSet()
    return copy(
        modules = before.modules,
        runtimes = before.runtimes,
        sessions = before.sessions,
        pending = before.pending,
        streakDays = before.streakDays,
        streakBaselines = before.streakBaselines,
        awaitingAccessSlots = before.awaitingAccessSlots,
        unlockRequests = before.unlockRequests,
        weakeningRequests = before.weakeningRequests.filterKeys { it !in wanted.weakeningRequests } + weakeningRequests,
        journal = if (deleted.isEmpty()) journal else journal.withNotesOf(deleted, before.journal),
    )
}
