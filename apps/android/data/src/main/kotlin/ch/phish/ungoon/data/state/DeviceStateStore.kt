package ch.phish.ungoon.data.state

import ch.phish.ungoon.core.rules.SnapshotJson
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.IOException
import java.nio.charset.CharacterCodingException
import java.nio.file.Path

/** What the app knows of its stored state. */
sealed interface StoredState {
    data object NotLoaded : StoredState

    /**
     * There is a file, but it cannot be read now. **Not** a fresh install: nothing is saved over it. Call [load]
     * again later.
     */
    data object Unreadable : StoredState

    data class Ready(
        val snapshot: DeviceSnapshot,
        /** The last change is on the disk. If not, the next one tries again; the app goes on with what it has. */
        val isSaved: Boolean,
    ) : StoredState {
        /**
         * An earlier file could not be decoded and the app started anew. Tell the person: their settings are gone and
         * nothing is blocked. Stays, also over a restart, until [DeviceStateStore.confirmLossShown].
         */
        val lostEarlierState: Boolean get() = snapshot.lostEarlierState
    }
}

/**
 * The stored state: one JSON file, one writer. Every change goes through [update], one after the other, and is on the
 * disk when it returns. Use one instance per process, in a folder that is left out of backups.
 *
 * A file that cannot be decoded is never overwritten: a copy of it is set aside first, and until that copy exists
 * nothing is saved.
 */
class DeviceStateStore internal constructor(
    private val file: AtomicFile,
    private val copies: SetAsideCopies,
    private val io: CoroutineDispatcher,
) {
    constructor(path: Path, io: CoroutineDispatcher = Dispatchers.IO) : this(AtomicFile(path), SetAsideCopies(path), io)

    private val writer = Mutex()

    /** Bytes that could not be decoded and of which there is no copy yet. */
    private var undecodable: ByteArray? = null

    private val mutableState = MutableStateFlow<StoredState>(StoredState.NotLoaded)
    val state: StateFlow<StoredState> = mutableState.asStateFlow()

    /** Null before [load] or while the file cannot be read. */
    val snapshot: DeviceSnapshot? get() = (state.value as? StoredState.Ready)?.snapshot

    /** Reads the file once; again only after [StoredState.Unreadable]. */
    suspend fun load(): StoredState = exclusively { loaded() }

    /**
     * Changes the state. [change] gets the newest snapshot and must be quick and free of side effects. False when the
     * state cannot be read (then [change] did not run) or the change could not be saved (it still counts in memory:
     * an opened app must not be forgotten because the disk is full).
     */
    suspend fun update(change: (DeviceSnapshot) -> DeviceSnapshot): Boolean = exclusively {
        val ready = loaded() as? StoredState.Ready ?: return@exclusively false
        val changed = change(ready.snapshot)
        if (changed == ready.snapshot && ready.isSaved) return@exclusively true
        val isSaved = save(changed)
        mutableState.value = ready.copy(snapshot = changed, isSaved = isSaved)
        isSaved
    }

    /** The person has seen that the earlier state is gone (not before: a background start may find the damage). */
    suspend fun confirmLossShown(): Boolean = update { it.copy(lostEarlierState = false) }

    /** PR-4: the private journal, also in the copies set aside. False = not done; offer to try again. */
    suspend fun eraseJournal(): Boolean {
        val isErased = update { it.withoutJournal() }
        return exclusively { copies.removeAll() } && isErased
    }

    private suspend fun <T> exclusively(work: suspend () -> T): T =
        // Not cancellable: a change is either saved and visible, or not made at all.
        withContext(NonCancellable + io) { writer.withLock { work() } }

    private fun loaded(): StoredState {
        val current = mutableState.value
        if (current is StoredState.Ready) return current
        return read().also { mutableState.value = it }
    }

    private fun read(): StoredState {
        file.removeLeftover()
        val bytes = try {
            file.read()
        } catch (_: IOException) {
            return StoredState.Unreadable
        } ?: return StoredState.Ready(DeviceSnapshot(), isSaved = true)
        decode(bytes)?.let { return StoredState.Ready(it, isSaved = true) }
        undecodable = bytes
        val fresh = DeviceSnapshot(lostEarlierState = true)
        // If this fails, the damaged file is still there and the next start finds it again.
        return StoredState.Ready(fresh, isSaved = save(fresh))
    }

    private fun save(snapshot: DeviceSnapshot): Boolean {
        undecodable?.let { if (copies.add(it)) undecodable = null else return false }
        return try {
            file.write(SnapshotJson.encodeToString(DeviceSnapshot.serializer(), snapshot).toByteArray())
            true
        } catch (_: IOException) {
            false
        }
    }

    private fun decode(bytes: ByteArray): DeviceSnapshot? = try {
        SnapshotJson.decodeFromString(DeviceSnapshot.serializer(), bytes.decodeToString(throwOnInvalidSequence = true))
    } catch (_: RuntimeException) {
        // Whatever a damaged file provokes, it must not stop the app from starting.
        null
    } catch (_: CharacterCodingException) {
        null
    }

    override fun toString(): String = "DeviceStateStore"
}
