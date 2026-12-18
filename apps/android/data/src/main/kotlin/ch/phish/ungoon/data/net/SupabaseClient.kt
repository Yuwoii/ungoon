package ch.phish.ungoon.data.net

import ch.phish.ungoon.core.rules.DeviceClock
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.core.rules.map
import ch.phish.ungoon.data.wire.ControlBodies
import ch.phish.ungoon.data.wire.ServerError
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.OkHttpClient
import java.time.Instant

/**
 * The small part of Supabase this app uses: sign-in, tables, RPCs and functions. No mapping and no logging; a 401 is
 * the only answer it acts on (one refresh, one more try).
 *
 * One instance per process: it holds the only lock around the refresh token.
 */
class SupabaseClient internal constructor(
    private val config: BackendConfig,
    sessions: SessionStore,
    private val clock: DeviceClock,
    onServerTime: (ServerTimeSample) -> Unit,
    /** Called on an IO thread at the first request: making a client sets up TLS, too slow for the start of the app. */
    http: () -> OkHttpClient,
) {
    constructor(
        config: BackendConfig,
        sessions: SessionStore,
        clock: DeviceClock,
        onServerTime: (ServerTimeSample) -> Unit = {},
        timeouts: Timeouts = Timeouts(),
    ) : this(config, sessions, clock, onServerTime, { HttpExchange.defaultHttpClient(timeouts) })

    private val exchange = HttpExchange(config, http, clock, onServerTime)
    private val keeper = SessionKeeper(sessions, ::wallNow, ::refresh)

    /** [AuthState.Unknown] until the first [currentUser]. */
    val authState: StateFlow<AuthState> = keeper.state

    /** Sign-in by email code exists only on the local test stack. */
    val supportsEmailCode: Boolean get() = config.isLocalStack

    /** From the phone alone, without the network. Offline with an old session still counts as signed in. */
    suspend fun currentUser(): Outcome<AuthUser, TransportError> = keeper.ticket().map { it.user }

    // Sign-in and sign-out

    /** [rawNonce]: the value whose SHA-256 Google has put into the token. */
    suspend fun signInWithGoogle(idToken: String, rawNonce: String): Outcome<AuthUser, SignInError> =
        signIn("auth/v1/token", listOf(QueryParam("grant_type", "id_token")), ControlBodies.idToken(idToken, rawNonce))

    suspend fun sendEmailCode(email: String): Outcome<Unit, SignInError> {
        if (!supportsEmailCode) return Outcome.Refused(SignInError.FAILED)
        val answer = exchange.send("POST", "auth/v1/otp", body = ControlBodies.emailCode(email))
            .getOrElse { return Outcome.Refused(it.toSignInError()) }
        return if (answer.isSuccess) Outcome.ok else Outcome.Refused(answer.toSignInError())
    }

    suspend fun signInWithEmailCode(email: String, code: String): Outcome<AuthUser, SignInError> {
        if (!supportsEmailCode) return Outcome.Refused(SignInError.FAILED)
        return signIn("auth/v1/verify", emptyList(), ControlBodies.verifyEmailCode(email, code))
    }

    /**
     * Signed out here at once, also offline. Telling the server comes after that and may fail: the session then ends
     * there by itself. Remove this phone's push address before.
     *
     * False: the stored session could not be deleted, so the next start of the app would find it again. Call it once
     * more then.
     */
    suspend fun signOut(): Boolean {
        val end = keeper.signOut()
        end.session?.let { endOnServer(it) }
        return end.isErased
    }

    private suspend fun endOnServer(session: Session) = withTimeoutOrNull(SIGN_OUT_LIMIT_MILLIS) {
        if (logout(session)?.refusesAccessToken() != true) return@withTimeoutOrNull
        // The access token was too old to sign out with. The renewed one is used for this only, so never stored.
        (refresh(session) as? RefreshAnswer.Renewed)?.let { logout(it.session) }
    }

    // Calls as the signed-in user

    internal suspend fun function(name: String, body: String): Outcome<HttpAnswer, TransportError> =
        call("POST", "functions/v1/$name", body = body)

    internal suspend fun rpc(name: String, body: String): Outcome<HttpAnswer, TransportError> =
        call("POST", "rest/v1/rpc/$name", body = body)

    internal suspend fun table(
        method: String,
        table: String,
        query: List<QueryParam> = emptyList(),
        body: String? = null,
    ): Outcome<HttpAnswer, TransportError> = call(method, "rest/v1/$table", query, body)

    private suspend fun call(
        method: String,
        path: String,
        query: List<QueryParam> = emptyList(),
        body: String? = null,
    ): Outcome<HttpAnswer, TransportError> {
        val first = keeper.freshTicket().getOrElse { return Outcome.Refused(it) }
        var answer = exchange.send(method, path, query, body, first.session.accessToken)
        if (answer.valueOrNull?.status == 401) {
            val second = keeper.freshTicket(rejected = first.session.accessToken)
                .getOrElse { return Outcome.Refused(it) }
            // Never repeat one person's request with another person's session.
            if (second.signInId != first.signInId) return Outcome.Refused(TransportError.NOT_SIGNED_IN)
            answer = exchange.send(method, path, query, body, second.session.accessToken)
        }
        // Signed out meanwhile: the answer belongs to nobody on this phone.
        val isStillSignedIn = keeper.ticket().valueOrNull?.signInId == first.signInId
        return if (isStillSignedIn) answer else Outcome.Refused(TransportError.NOT_SIGNED_IN)
    }

    private suspend fun signIn(
        path: String,
        query: List<QueryParam>,
        body: String,
    ): Outcome<AuthUser, SignInError> {
        val answer = exchange.send("POST", path, query, body)
            .getOrElse { return Outcome.Refused(it.toSignInError()) }
        if (!answer.isSuccess) return Outcome.Refused(answer.toSignInError())
        val user = sessionFrom(answer, wallNow())?.let { keeper.signIn(it) }
        return user?.let { Outcome.Success(it) } ?: Outcome.Refused(SignInError.FAILED)
    }

    private suspend fun refresh(session: Session): RefreshAnswer {
        val answer = exchange.send(
            "POST", "auth/v1/token", listOf(QueryParam("grant_type", "refresh_token")),
            ControlBodies.refresh(session.refreshToken),
        ).getOrElse { return RefreshAnswer.NoAnswer(it) }
        val renewed = if (answer.isSuccess) sessionFrom(answer, wallNow()) else null
        return when {
            renewed != null -> RefreshAnswer.Renewed(renewed)
            answer.refusesRefreshToken() -> RefreshAnswer.TokenRefused
            else -> RefreshAnswer.NoAnswer(TransportError.FAILED)
        }
    }

    private suspend fun logout(session: Session): HttpAnswer? = exchange.send(
        "POST", "auth/v1/logout", listOf(QueryParam("scope", "local")), body = "{}", bearer = session.accessToken,
    ).valueOrNull

    private fun wallNow(): Instant = clock.read().wall

    private fun TransportError.toSignInError(): SignInError =
        if (this == TransportError.OFFLINE) SignInError.OFFLINE else SignInError.FAILED

    private fun HttpAnswer.toSignInError(): SignInError = when {
        status == 429 -> SignInError.TOO_MANY_TRIES
        ServerError.from(body).codes.contains("otp_expired") -> SignInError.CODE_REFUSED
        else -> SignInError.FAILED
    }

    override fun toString(): String = "SupabaseClient($config)"

    private companion object {
        const val SIGN_OUT_LIMIT_MILLIS = 10_000L
    }
}
