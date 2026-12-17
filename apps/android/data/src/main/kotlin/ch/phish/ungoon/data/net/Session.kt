package ch.phish.ungoon.data.net

import ch.phish.ungoon.core.rules.InstantSerializer
import ch.phish.ungoon.core.rules.UuidSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.Duration
import java.time.Instant
import java.util.UUID

/**
 * A signed-in session. [toString] shows no token.
 *
 * Its age is counted from when this phone got it, with the server's `expires_in`: the phone's clock may be wrong, but
 * it is the same clock at both moments. If it was moved in between, the server's 401 still leads to a refresh.
 */
@Serializable
class Session(
    internal val accessToken: String,
    internal val refreshToken: String,
    @Serializable(with = UuidSerializer::class) val userId: UUID,
    @Serializable(with = InstantSerializer::class) internal val obtainedAt: Instant,
    internal val lifetimeSeconds: Long,
    /** `apple`, `google`, `email`: the sign-ins linked to this account. */
    val providers: Set<String> = emptySet(),
) {
    /** Good for a request now. A short while before the end it no longer is, so a request does not arrive too late. */
    internal fun isFresh(now: Instant): Boolean {
        val margin = minOf(REFRESH_MARGIN_SECONDS, lifetimeSeconds / 2)
        val age = Duration.between(obtainedAt, now).seconds
        // Younger than new: the clock was moved back, so the age says nothing.
        return age >= -REFRESH_MARGIN_SECONDS && age < lifetimeSeconds - margin
    }

    /** For a [SessionStore] only: holds both tokens, so encrypt it. */
    fun toStoredText(): String = json.encodeToString(serializer(), this)

    override fun toString(): String = "Session(redacted)"

    companion object {
        private const val REFRESH_MARGIN_SECONDS = 60L
        private val json = Json { ignoreUnknownKeys = true }

        /** Null for anything that is not a stored session. */
        fun fromStoredText(text: String): Session? = try {
            json.decodeFromString(serializer(), text)
        } catch (_: IllegalArgumentException) {
            // Dropped on purpose: the message would repeat the text.
            null
        }
    }
}

sealed interface SessionLoad {
    data object Missing : SessionLoad

    class Loaded(val session: Session) : SessionLoad

    /** There may be one, but it cannot be read now. Asked again at the next call; never taken as signed out. */
    data object Unreadable : SessionLoad
}

/**
 * Keeps the session on the phone, encrypted with a Keystore key and left out of backups (`:app` does both). Must not
 * throw.
 */
interface SessionStore {
    suspend fun load(): SessionLoad

    /** True only once the session is safely on disk: the old refresh token is used up by then. */
    suspend fun save(session: Session): Boolean

    /** True only once no session is left on disk. */
    suspend fun clear(): Boolean
}

/** For tests and previews. */
class InMemorySessionStore(session: Session? = null) : SessionStore {
    @Volatile
    var session: Session? = session
        private set

    override suspend fun load(): SessionLoad = session?.let { SessionLoad.Loaded(it) } ?: SessionLoad.Missing

    override suspend fun save(session: Session): Boolean {
        this.session = session
        return true
    }

    override suspend fun clear(): Boolean {
        session = null
        return true
    }

    override fun toString(): String = "InMemorySessionStore(isEmpty=${session == null})"
}
