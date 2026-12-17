package ch.phish.ungoon.data.net

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.getOrElse
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.time.Instant

/** The session as one call uses it. */
internal class Ticket(val session: Session, val signInId: Int) {
    val user: AuthUser get() = AuthUser(session.userId, session.providers, signInId)
}

/** [session]: the one that ended, to tell the server. [isErased]: nothing of it is left in the store. */
internal class SignOutEnd(val session: Session?, val isErased: Boolean)

internal sealed interface RefreshAnswer {
    class Renewed(val session: Session) : RefreshAnswer

    /** The server will never take this refresh token again. */
    data object TokenRefused : RefreshAnswer

    class NoAnswer(val error: TransportError) : RefreshAnswer
}

/**
 * Owns the session. A refresh token works once, so there is **one refresh at a time**, and the new pair is on disk
 * before anybody uses it: if the app dies in between, the server still takes the parent of an unused token.
 *
 * Two locks: [refreshing] is held during the network call, [guard] only to read or change the session. So signing out
 * never waits for a slow refresh; the refresh then finds another sign-in id and throws its result away.
 *
 * Use one instance per process.
 */
internal class SessionKeeper(
    private val store: SessionStore,
    private val now: () -> Instant,
    private val refreshCall: suspend (Session) -> RefreshAnswer,
) {
    private val refreshing = Mutex()
    private val guard = Mutex()
    private var known: Ticket? = null
    private var isLoaded = false
    private var signInId = 0

    /** A session that ended is still in the store, because it could not be deleted. Tried again at every chance. */
    private var isClearDue = false

    private val mutableState = MutableStateFlow<AuthState>(AuthState.Unknown)
    val state: StateFlow<AuthState> = mutableState.asStateFlow()

    /** The session as stored, fresh or not. */
    suspend fun ticket(): Outcome<Ticket, TransportError> = guard.withLock { read() }

    /** A session good for a request. [rejected]: the access token the server has just answered with 401. */
    suspend fun freshTicket(rejected: String? = null): Outcome<Ticket, TransportError> {
        val seen = ticket().getOrElse { return Outcome.Refused(it) }
        if (seen.isUsable(rejected)) return Outcome.Success(seen)
        return refreshing.withLock {
            // Somebody else may have done it while this call waited.
            val current = ticket().getOrElse { return Outcome.Refused(it) }
            if (current.isUsable(rejected)) {
                Outcome.Success(current)
            } else {
                // Not cancellable: leaving here between the answer and the disk would lose the new token.
                withContext(NonCancellable) { refresh(current) }
            }
        }
    }

    /** False when it could not be stored; then nothing changed. */
    suspend fun signIn(session: Session): AuthUser? = withContext(NonCancellable) {
        guard.withLock {
            if (!store.save(session)) return@withLock null
            signInId += 1
            isLoaded = true
            isClearDue = false
            keep(session).user
        }
    }

    /** Signed out on this phone at once. */
    suspend fun signOut(): SignOutEnd = withContext(NonCancellable) {
        guard.withLock {
            val ended = read().valueOrNull?.session
            drop(byServer = false)
            SignOutEnd(ended, isErased = !isClearDue)
        }
    }

    private fun Ticket.isUsable(rejected: String?): Boolean =
        if (rejected == null) session.isFresh(now()) else session.accessToken != rejected

    private suspend fun refresh(old: Ticket): Outcome<Ticket, TransportError> {
        val answer = refreshCall(old.session)
        return guard.withLock {
            when {
                answer is RefreshAnswer.NoAnswer -> Outcome.Refused(answer.error)
                // Signed out, or somebody else signed in meanwhile.
                signInId != old.signInId -> Outcome.Refused(TransportError.NOT_SIGNED_IN)
                answer is RefreshAnswer.Renewed && answer.session.userId == old.session.userId ->
                    if (store.save(answer.session)) {
                        Outcome.Success(keep(answer.session))
                    } else {
                        Outcome.Refused(TransportError.FAILED)
                    }
                answer is RefreshAnswer.TokenRefused -> {
                    drop(byServer = true)
                    Outcome.Refused(TransportError.NOT_SIGNED_IN)
                }
                else -> Outcome.Refused(TransportError.FAILED)
            }
        }
    }

    private suspend fun read(): Outcome<Ticket, TransportError> {
        if (isClearDue) isClearDue = !store.clear()
        if (!isLoaded) {
            when (val load = store.load()) {
                SessionLoad.Unreadable -> return Outcome.Refused(TransportError.SESSION_UNREADABLE)
                SessionLoad.Missing -> mutableState.value = AuthState.SignedOut(byServer = false)
                is SessionLoad.Loaded -> keep(load.session)
            }
            isLoaded = true
        }
        return known?.let { Outcome.Success(it) } ?: Outcome.Refused(TransportError.NOT_SIGNED_IN)
    }

    private fun keep(session: Session): Ticket {
        val ticket = Ticket(session, signInId)
        known = ticket
        mutableState.value = AuthState.SignedIn(ticket.user)
        return ticket
    }

    private suspend fun drop(byServer: Boolean) {
        signInId += 1
        known = null
        isLoaded = true
        isClearDue = !store.clear()
        mutableState.value = AuthState.SignedOut(byServer)
    }

    override fun toString(): String = "SessionKeeper(isSignedIn=${known != null})"
}
