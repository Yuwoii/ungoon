package ch.phish.ungoon.data.net

import ch.phish.ungoon.core.rules.DeviceClock
import ch.phish.ungoon.core.rules.Outcome
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import okhttp3.Call
import okhttp3.Callback
import okhttp3.MediaType
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody
import okhttp3.Response
import okio.BufferedSink
import java.io.IOException
import java.time.Duration
import kotlin.coroutines.resume

/** One query parameter of a table call, e.g. `id` / `eq.<uuid>`. */
internal data class QueryParam(val name: String, val value: String)

/**
 * Sends one request and hands back status and body unchanged. It adds no field, logs nothing, keeps no cookies and no
 * cache, follows no redirect (the bearer token would go along) and never repeats a request that was already on its way:
 * an unlock request or a "hard moment" must not arrive twice.
 */
internal class HttpExchange(
    private val config: BackendConfig,
    http: () -> OkHttpClient,
    private val clock: DeviceClock,
    private val onServerTime: (ServerTimeSample) -> Unit,
) {
    private val http by lazy(http)

    suspend fun send(
        method: String,
        path: String,
        query: List<QueryParam> = emptyList(),
        body: String? = null,
        bearer: String? = null,
    ): Outcome<HttpAnswer, TransportError> {
        val address = config.base.newBuilder().addPathSegments(path)
            .apply { query.forEach { addQueryParameter(it.name, it.value) } }
            .build()
        val request = Request.Builder()
            .url(address)
            .header("apikey", config.publishableKey)
            .header("Accept", "application/json")
            .apply { if (bearer != null) header("Authorization", "Bearer $bearer") }
            .method(method, body?.let(::OnceBody))
            .build()
        return withContext(Dispatchers.IO) { http }.newCall(request).await()
    }

    private suspend fun Call.await(): Outcome<HttpAnswer, TransportError> = suspendCancellableCoroutine { waiting ->
        val sentAt = clock.read()
        waiting.invokeOnCancellation { cancel() }
        enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) =
                waiting.resume(Outcome.Refused(e.toTransportError()))

            override fun onResponse(call: Call, response: Response) {
                val outcome = try {
                    response.use {
                        noteServerTime(it, sentAt.uptime)
                        Outcome.Success(HttpAnswer(it.code, it.body.string()))
                    }
                } catch (e: IOException) {
                    Outcome.Refused(e.toTransportError())
                }
                waiting.resume(outcome)
            }
        })
    }

    private fun noteServerTime(response: Response, sentAt: Duration?) {
        // With an Age the answer, and so its Date, comes from a cache.
        val date = response.headers.getDate("Date")?.takeIf { response.header("Age") == null } ?: return
        val arrived = clock.read()
        val uptime = arrived.uptime ?: return
        val roundTrip = uptime - (sentAt ?: return)
        if (!roundTrip.isNegative) onServerTime(ServerTimeSample(date.toInstant(), uptime, arrived.bootId, roundTrip))
    }

    /** "One shot" keeps OkHttp from sending it again by itself once the first byte is out. */
    private class OnceBody(text: String) : RequestBody() {
        private val bytes = text.toByteArray()

        override fun contentType(): MediaType = json

        override fun contentLength(): Long = bytes.size.toLong()

        override fun isOneShot(): Boolean = true

        override fun writeTo(sink: BufferedSink) {
            sink.write(bytes)
        }
    }

    companion object {
        private val json = "application/json".toMediaType()

        fun defaultHttpClient(timeouts: Timeouts): OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(timeouts.connect)
            .readTimeout(timeouts.read)
            .writeTimeout(timeouts.read)
            .callTimeout(timeouts.call)
            .followRedirects(false)
            .followSslRedirects(false)
            .build()
    }
}

/** How long a request may take. */
data class Timeouts(
    val connect: Duration = Duration.ofSeconds(10),
    val read: Duration = Duration.ofSeconds(20),
    val call: Duration = Duration.ofSeconds(30),
)
