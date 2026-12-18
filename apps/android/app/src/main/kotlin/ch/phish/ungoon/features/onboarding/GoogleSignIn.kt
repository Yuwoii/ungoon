package ch.phish.ungoon.features.onboarding

import android.content.Context
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64

/** What Google's account sheet answered. The token is a credential: never in a log, a route or saved state. */
sealed interface GoogleAnswer {
    class Token(val idToken: String) : GoogleAnswer {
        override fun toString(): String = "Token"
    }

    data object Cancelled : GoogleAnswer

    data object NoAccount : GoogleAnswer

    /** Google Play services missing or too old. */
    data object Unavailable : GoogleAnswer

    data object Failed : GoogleAnswer
}

/**
 * Google sign-in through Credential Manager (a2-signin-push.md). The real one needs a Google Cloud client ID and the
 * Credential Manager libraries, which do not exist yet (owner question 5 in STATUS). Until then the live build uses
 * [GoogleNotSetUp]: the button is shown disabled with a sentence that says so, never a sign-in that pretends to work.
 */
interface GoogleSignIn {
    /** False: there is no client ID in this build. */
    val isSetUp: Boolean

    /** Shows Google's account sheet. [hashedNonce] goes to Google; the raw nonce stays here for the server. */
    suspend fun idToken(context: Context, hashedNonce: String): GoogleAnswer
}

object GoogleNotSetUp : GoogleSignIn {
    override val isSetUp = false

    override suspend fun idToken(context: Context, hashedNonce: String): GoogleAnswer = GoogleAnswer.Unavailable
}

/** One sign-in attempt: Google gets the SHA-256 of [raw], the server checks the token against [raw]. */
class Nonce private constructor(val raw: String) {
    val hashed: String
        get() = MessageDigest.getInstance("SHA-256").digest(raw.toByteArray()).joinToString("") { "%02x".format(it) }

    override fun toString(): String = "Nonce"

    companion object {
        fun make(): Nonce = Nonce(
            Base64.getUrlEncoder().withoutPadding().encodeToString(ByteArray(32).also(SecureRandom()::nextBytes)),
        )
    }
}
