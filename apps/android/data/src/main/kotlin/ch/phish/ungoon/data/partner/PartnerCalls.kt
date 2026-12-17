package ch.phish.ungoon.data.partner

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.net.AuthUser
import ch.phish.ungoon.data.net.HttpAnswer
import ch.phish.ungoon.data.net.QueryParam
import ch.phish.ungoon.data.net.SupabaseClient
import ch.phish.ungoon.data.net.TransportError
import ch.phish.ungoon.data.wire.AnswerJson
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import java.time.Instant

/** The client's answers as [PartnerError]s: shared by the partner and the account service. */
internal class PartnerCalls(private val client: SupabaseClient, private val now: () -> Instant) {
    suspend fun user(): Outcome<AuthUser, PartnerError> =
        Outcome.Success(client.currentUser().getOrElse { return Outcome.Refused(it.toPartnerError()) })

    suspend fun function(
        name: String,
        body: String,
        context: CallContext = CallContext.GENERAL,
        personName: String = "",
    ): Outcome<String, PartnerError> = checked(client.function(name, body), context, personName)

    suspend fun rpc(name: String, body: String): Outcome<String, PartnerError> = checked(client.rpc(name, body))

    suspend fun read(table: String, vararg query: Pair<String, String>): Outcome<String, PartnerError> =
        checked(client.table("GET", table, query.map { QueryParam(it.first, it.second) }))

    /** Hands back a 409 as `false`: "this row exists already". */
    suspend fun insert(table: String, body: String): Outcome<Boolean, PartnerError> {
        val answer = client.table("POST", table, body = body)
        if (answer.valueOrNull?.status == 409) return Outcome.Success(false)
        checked(answer).getOrElse { return Outcome.Refused(it) }
        return Outcome.Success(true)
    }

    suspend fun patch(table: String, filter: Pair<String, String>, body: String): Outcome<String, PartnerError> =
        checked(client.table("PATCH", table, listOf(QueryParam(filter.first, filter.second)), body))

    fun <T> decode(serializer: KSerializer<T>, body: String): Outcome<T, PartnerError> =
        AnswerJson.decodeOrNull(serializer, body)?.let { Outcome.Success(it) }
            ?: Outcome.Refused(PartnerError.Server)

    fun <T> decodeList(serializer: KSerializer<T>, body: String): Outcome<List<T>, PartnerError> =
        decode(ListSerializer(serializer), body)

    private fun checked(
        answer: Outcome<HttpAnswer, TransportError>,
        context: CallContext = CallContext.GENERAL,
        personName: String = "",
    ): Outcome<String, PartnerError> {
        val http = answer.getOrElse { return Outcome.Refused(it.toPartnerError()) }
        return if (http.isSuccess) {
            Outcome.Success(http.body)
        } else {
            Outcome.Refused(http.toPartnerError(now(), context, personName))
        }
    }
}

/** What a service remembers about one sign-in. It starts empty when somebody else, or nobody, is signed in. */
internal class PerSignIn<T>(private val create: () -> T) {
    private var signInId: Int? = null
    private var value = create()

    @Synchronized
    fun of(user: AuthUser): T {
        if (signInId != user.signInId) {
            signInId = user.signInId
            value = create()
        }
        return value
    }
}
