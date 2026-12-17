package ch.phish.ungoon.data.net

import ch.phish.ungoon.core.rules.UuidSerializer
import ch.phish.ungoon.data.wire.AnswerJson
import ch.phish.ungoon.data.wire.ServerError
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant
import java.util.UUID

/** The answer of `/auth/v1/token` and `/auth/v1/verify`. */
@Serializable
private class TokenAnswer(
    @SerialName("access_token") val accessToken: String,
    @SerialName("refresh_token") val refreshToken: String,
    @SerialName("expires_in") val expiresIn: Long,
    val user: User,
) {
    @Serializable
    class User(
        @Serializable(with = UuidSerializer::class) val id: UUID,
        val identities: List<Identity>? = null,
        @SerialName("app_metadata") val metadata: Metadata? = null,
    )

    @Serializable
    class Identity(val provider: String? = null)

    @Serializable
    class Metadata(val providers: List<String>? = null)
}

internal fun sessionFrom(answer: HttpAnswer, now: Instant): Session? {
    val token = AnswerJson.decodeOrNull(TokenAnswer.serializer(), answer.body) ?: return null
    if (token.accessToken.isBlank() || token.refreshToken.isBlank() || token.expiresIn <= 0) return null
    val providers = token.user.identities?.mapNotNull { it.provider } ?: token.user.metadata?.providers.orEmpty()
    return Session(token.accessToken, token.refreshToken, token.user.id, now, token.expiresIn, providers.toSet())
}

/** Codes with which Supabase Auth ends a session for good. */
private val endingCodes = setOf(
    "refresh_token_not_found", "refresh_token_already_used", "session_not_found", "session_expired", "user_not_found",
    "user_banned", "invalid_grant",
)

/** Supabase Auth answers an expired access token with 403 `bad_jwt`; tables and functions say 401. */
internal fun HttpAnswer.refusesAccessToken(): Boolean =
    status == 401 || (status == 403 && "bad_jwt" in ServerError.from(body).codes)

/**
 * The user is signed out only when the server names the token as the reason. A wrong key, a rate limit, a proxy page or
 * a server fault must not cost anybody their session.
 */
internal fun HttpAnswer.refusesRefreshToken(): Boolean =
    status in setOf(400, 401, 403, 404) && ServerError.from(body).codes.any { it in endingCodes }
