package ch.phish.ungoon.data.account

import ch.phish.ungoon.data.net.AuthUser
import java.util.UUID

enum class SignInMethod { GOOGLE, APPLE, EMAIL }

internal val AuthUser.method: SignInMethod
    get() = when {
        "google" in providers -> SignInMethod.GOOGLE
        "apple" in providers -> SignInMethod.APPLE
        else -> SignInMethod.EMAIL
    }

/** T2, P2. An account exists only once somebody wants a partner or a squad (ON-5). */
data class Account(
    /** Null: not chosen yet, or not known ([needsName] says which). */
    val displayName: String?,
    val method: SignInMethod,
    /** P2-DisplayName: the server has no profile yet. False when it could not be asked. */
    val needsName: Boolean,
)

/** P2: what may be sent as a display name, in the server's way of counting. */
fun isDisplayName(name: String): Boolean =
    name.codePointCount(0, name.length) in displayNameLength && name.isNotBlank() && name.none { it in LINE_BREAKS }

private val displayNameLength = 1..30
private const val LINE_BREAKS = "\n\r\u000B\u000C\u0085  "

/** What happened to the Apple sign-in when the account was deleted (T2-Deleted). */
enum class AppleSignIn {
    /** Not an Apple account. */
    NOT_USED,

    /**
     * This account also signs in with Apple. Only an iPhone can end that, so T2-Deleted says how to do it by hand.
     */
    REMOVE_BY_HAND,
}

/** Where pushes for this installation go. Not an app identity; still never shown or logged. */
data class PushAddress(val value: String, val kind: Kind) {
    enum class Kind(internal val code: String) {
        /** Firebase installation id. */
        INSTALLATION_ID("fid"),

        /** The older registration token, where the new id cannot be had. */
        TOKEN("fcm_token"),
    }

    /** The server takes nothing else. */
    val isValid: Boolean get() = shape.matches(value)

    override fun toString(): String = "PushAddress($kind)"

    private companion object {
        val shape = Regex("[A-Za-z0-9_:-]{16,512}")
    }
}

/** [deviceId]: the random id of this installation, the same as in the heartbeat. */
data class PushRegistration(val deviceId: UUID, val address: PushAddress)
