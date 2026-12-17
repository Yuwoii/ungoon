package ch.phish.ungoon.data.net

import java.io.EOFException
import java.io.IOException
import java.io.InterruptedIOException
import java.net.ConnectException
import java.net.NoRouteToHostException
import java.net.PortUnreachableException
import java.net.SocketException
import java.net.UnknownHostException
import javax.net.ssl.SSLException

/** What the server answered, whatever the status. [toString] leaves the body out: it can hold names and tokens. */
class HttpAnswer(val status: Int, val body: String) {
    val isSuccess: Boolean get() = status in 200..299

    override fun toString(): String = "HttpAnswer(status=$status)"
}

/** Why there is no answer to work with. */
enum class TransportError {
    /** No connection, the host cannot be reached, or it took too long. */
    OFFLINE,

    /** Nobody is signed in (any more). */
    NOT_SIGNED_IN,

    /** The stored session cannot be read now (phone not unlocked since it started). Not the same as signed out. */
    SESSION_UNREADABLE,

    /** Anything else, e.g. a certificate problem. Never shown as "you're offline". */
    FAILED,
}

/** Only a missing connection is [TransportError.OFFLINE]. */
internal fun IOException.toTransportError(): TransportError {
    val chain = generateSequence<Throwable>(this) { it.cause }.take(8).toList()
    return when {
        // A TLS failure can wrap a SocketException; it still is no "offline".
        chain.any { it is SSLException } -> TransportError.FAILED
        chain.any { it.isConnectionLoss } -> TransportError.OFFLINE
        else -> TransportError.FAILED
    }
}

private val Throwable.isConnectionLoss: Boolean
    get() = when (this) {
        // InterruptedIOException: every OkHttp timeout (SocketTimeoutException is one).
        is UnknownHostException, is ConnectException, is NoRouteToHostException, is PortUnreachableException,
        is InterruptedIOException, is SocketException, is EOFException,
        -> true
        else -> false
    }
