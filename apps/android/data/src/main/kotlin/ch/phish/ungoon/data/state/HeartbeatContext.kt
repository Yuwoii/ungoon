package ch.phish.ungoon.data.state

import ch.phish.ungoon.core.privacy.LevelCounts
import ch.phish.ungoon.core.privacy.WireAuthStatus
import ch.phish.ungoon.core.rules.InstantSerializer
import ch.phish.ungoon.core.rules.SnapshotJson
import ch.phish.ungoon.core.rules.UuidSerializer
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import java.io.IOException
import java.nio.file.Path
import java.time.Instant
import java.util.UUID

/**
 * TA-2: the little a check-in needs, in a file of its own. `:app` can keep it where it is readable before the phone is
 * unlocked for the first time. Nothing private: the random id and counts.
 */
@Serializable
data class HeartbeatContext(
    @Serializable(with = UuidSerializer::class) val deviceId: UUID,
    /** When this was last known. */
    val hasPartner: Boolean,
    val nudgeOn: Int = 0,
    val commitOn: Int = 0,
    val lockdownOn: Int = 0,
    /** Null before the first self-check. */
    val shieldCounts: ShieldCounts? = null,
    /** Trusted time of the last check-in the server took. Everything local counts from it (reminders, next run). */
    @Serializable(with = InstantSerializer::class) val lastAccepted: Instant? = null,
    /** The last clear answer about the permissions, for a check-in while the phone gives none. */
    val lastAuthStatus: WireAuthStatus? = null,
) {
    val enabled: LevelCounts get() = LevelCounts(nudgeOn, commitOn, lockdownOn)
    val hasModuleOn: Boolean get() = nudgeOn + commitOn + lockdownOn > 0

    companion object {
        /** Null while there is no [DeviceSnapshot.deviceId]. */
        fun of(snapshot: DeviceSnapshot, hasPartner: Boolean): HeartbeatContext? {
            val counts = LevelCounts.enabled(snapshot.modules)
            return HeartbeatContext(
                snapshot.deviceId ?: return null, hasPartner, counts.nudge, counts.commit, counts.lockdown,
                snapshot.lastShieldCounts,
            )
        }
    }
}

/** Use one instance per process: it holds the only lock around the file. */
class HeartbeatContextStore(path: Path, private val io: CoroutineDispatcher = Dispatchers.IO) {
    private val file = AtomicFile(path)

    /** Every write goes through the same temporary file. */
    private val turn = Mutex()

    /** Null also when it cannot be read: then no check-in goes out, and the app writes it again at the next start. */
    suspend fun load(): HeartbeatContext? = exclusively(::read)

    suspend fun save(context: HeartbeatContext): Boolean = exclusively { write(context) }

    /** Changes the newest one. False when there is none or it could not be saved. */
    suspend fun update(change: (HeartbeatContext) -> HeartbeatContext): Boolean =
        exclusively { read()?.let { write(change(it)) } == true }

    private fun read(): HeartbeatContext? = try {
        file.read()?.let { SnapshotJson.decodeFromString(HeartbeatContext.serializer(), it.decodeToString()) }
    } catch (_: IOException) {
        null
    } catch (_: IllegalArgumentException) {
        null
    }

    private fun write(context: HeartbeatContext): Boolean = try {
        file.write(SnapshotJson.encodeToString(HeartbeatContext.serializer(), context).toByteArray())
        true
    } catch (_: IOException) {
        false
    }

    private suspend fun <T> exclusively(work: () -> T): T =
        withContext(NonCancellable + io) { turn.withLock { work() } }
}
