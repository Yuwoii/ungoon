package ch.phish.ungoon.data.net

import java.util.UUID

/** Who is signed in. [signInId] changes with every sign-in and stays the same over a refresh. */
data class AuthUser(val userId: UUID, val providers: Set<String>, val signInId: Int)

sealed interface AuthState {
    /** Not read yet, or not readable now. */
    data object Unknown : AuthState

    data class SignedIn(val user: AuthUser) : AuthState

    /** [byServer]: the server ended the session; the user did not sign out. */
    data class SignedOut(val byServer: Boolean) : AuthState
}

/** Why a sign-in did not work. */
enum class SignInError {
    OFFLINE,

    /** Wrong, used or expired email code. */
    CODE_REFUSED,
    TOO_MANY_TRIES,
    FAILED,
}
