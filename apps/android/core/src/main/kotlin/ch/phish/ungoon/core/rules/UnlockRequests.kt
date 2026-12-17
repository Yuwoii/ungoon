package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable
import java.time.Duration
import java.time.Instant

/** UR-1: the only reasons a request can carry (no free text, PR-2). */
enum class UnlockPresetReason(override val code: String) : Coded {
    WORK("work"),
    TALKING_TO_SOMEONE("talking"),
    OTHER("other"),
}

/** A reason this build does not know reads as "none given". */
object UnlockPresetReasonSerializer :
    OptionalCodedSerializer<UnlockPresetReason>("UnlockPresetReason", UnlockPresetReason.entries)

/** UR-2, UR-4. */
@Serializable(with = UnlockRequestStatusSerializer::class)
enum class UnlockRequestStatus(override val code: String) : Coded {
    PENDING("pending"),
    APPROVED("approved"),
    DENIED("denied"),
    EXPIRED("expired"),
    CANCELLED("cancelled"),
}

/** A status this build does not know opens nothing and waits for nothing. */
object UnlockRequestStatusSerializer : CodedSerializer<UnlockRequestStatus>(
    "UnlockRequestStatus",
    UnlockRequestStatus.entries,
    fallback = UnlockRequestStatus.EXPIRED,
)

/** What the partner is asked for: an unlock (UR-1) or a weakening at Lockdown (LV-11). */
@Serializable(with = PartnerRequestKindSerializer::class)
enum class PartnerRequestKind(override val code: String) : Coded {
    UNLOCK("unlock"),
    WEAKENING("weakening"),
}

object PartnerRequestKindSerializer : CodedSerializer<PartnerRequestKind>(
    "PartnerRequestKind",
    PartnerRequestKind.entries,
    fallback = PartnerRequestKind.UNLOCK,
)

/** One request as this phone remembers it, for the limits and the counts (UR-4, UR-6). */
@Serializable
data class UnlockRequestRecord(
    val slot: ModuleSlot,
    /** 5, 15, 30 or 60; means nothing for a weakening. */
    val requestedMinutes: Int,
    @Serializable(with = InstantSerializer::class) val sentAt: Instant,
    val status: UnlockRequestStatus = UnlockRequestStatus.PENDING,
    val kind: PartnerRequestKind = PartnerRequestKind.UNLOCK,
) {
    /** UR-4: a request without an answer expires 30 min after it was sent. */
    fun effectiveStatus(now: Instant): UnlockRequestStatus {
        val isOld = Duration.between(sentAt, now) >= RuleConstants.unlockRequestExpiry
        return if (status == UnlockRequestStatus.PENDING && isOld) UnlockRequestStatus.EXPIRED else status
    }
}

/** UR-6: counts only. */
@Serializable
data class UnlockCounts(val requests: Int = 0, val approvals: Int = 0, val denials: Int = 0)

/** S8-LimitReached (UR-4): why no request can be sent now, and when the next one can. */
sealed interface UnlockRequestLimit {
    val retryAt: Instant

    /** Unlock requests only: less than 10 min since the one before. */
    data class TooSoon(override val retryAt: Instant) : UnlockRequestLimit

    /** 6 requests within 24 h; [retryAt] = when the oldest of them no longer counts. */
    data class DailyLimit(override val retryAt: Instant) : UnlockRequestLimit
}

/**
 * UR-1, UR-4: the request limits as the phone can check them. The server decides.
 *
 * - Needs a partner, and 5, 15, 30 or 60 min.
 * - At most 6 requests of both kinds in any 24 h, across all modules.
 * - At least 10 min between two **unlock** requests of any module. A weakening request neither waits for that gap nor
 *   starts it (owner decision 2026-12-12).
 * - One open request per module and kind: a new one cancels the older one ([replacing]).
 */
object UnlockRequestPolicy {
    fun validate(
        minutes: Int,
        hasPartner: Boolean,
        history: List<UnlockRequestRecord>,
        now: Instant,
        kind: PartnerRequestKind = PartnerRequestKind.UNLOCK,
    ): RuleOutcome<Unit> {
        val gapEnd = gapRetryAt(history, now, kind)
        return when {
            !hasPartner -> refuse(RuleError.NoPartner)
            minutes !in RuleConstants.unlockDurationsMinutes -> refuse(RuleError.InvalidUnlockDuration)
            sentInWindow(history, now).size >= RuleConstants.UNLOCK_REQUESTS_PER_DAY ->
                refuse(RuleError.UnlockRequestDailyLimitReached)
            gapEnd != null && now < gapEnd -> refuse(RuleError.UnlockRequestTooSoon(gapEnd))
            else -> Outcome.ok
        }
    }

    /**
     * UR-4: the limit that stops a request now, or null when one may be sent. Same rules as [validate]. When both
     * limits apply the later time wins (the daily limit on a tie): only then is the next request really possible.
     */
    fun limit(
        history: List<UnlockRequestRecord>,
        now: Instant,
        kind: PartnerRequestKind = PartnerRequestKind.UNLOCK,
    ): UnlockRequestLimit? {
        val sent = sentInWindow(history, now)
        // Once this entry no longer counts, one fewer than the cap is left.
        val daily = sent.getOrNull(sent.size - RuleConstants.UNLOCK_REQUESTS_PER_DAY)
            ?.let { UnlockRequestLimit.DailyLimit(it + RuleConstants.unlockRequestWindow) }
        val gap = gapRetryAt(history, now, kind)?.takeIf { now < it }?.let { UnlockRequestLimit.TooSoon(it) }
        return if (daily != null && (gap == null || gap.retryAt <= daily.retryAt)) daily else gap
    }

    /**
     * UR-4: the server said `rate_limited` and [serverRetryAt], but not which limit. It is the daily one when this
     * phone's history says so, when the wait is longer than the 10 min gap could cause, or for a weakening.
     */
    fun limit(
        history: List<UnlockRequestRecord>,
        now: Instant,
        serverRetryAt: Instant,
        kind: PartnerRequestKind = PartnerRequestKind.UNLOCK,
    ): UnlockRequestLimit {
        val local = limit(history, now, kind)
        val isLongerThanGap = Duration.between(now, serverRetryAt) > RuleConstants.unlockRequestMinimumGap
        return when {
            local is UnlockRequestLimit.DailyLimit ->
                UnlockRequestLimit.DailyLimit(maxOf(local.retryAt, serverRetryAt))
            kind == PartnerRequestKind.WEAKENING || isLongerThanGap -> UnlockRequestLimit.DailyLimit(serverRetryAt)
            else -> UnlockRequestLimit.TooSoon(serverRetryAt)
        }
    }

    /** UR-4: the history after sending [new]: an open request for the same module and kind is cancelled. */
    fun replacing(
        history: List<UnlockRequestRecord>,
        new: UnlockRequestRecord,
        now: Instant,
    ): List<UnlockRequestRecord> = history.map { record ->
        val isReplaced = record.slot == new.slot && record.kind == new.kind &&
            record.effectiveStatus(now) == UnlockRequestStatus.PENDING
        if (isReplaced) record.copy(status = UnlockRequestStatus.CANCELLED) else record
    } + new

    /** UR-6: unlock requests, approvals and denials per module in the last [lastDays] × 24 h, without weakenings. */
    fun counts(history: List<UnlockRequestRecord>, lastDays: Int, now: Instant): Map<ModuleSlot, UnlockCounts> {
        val since = now - Duration.ofDays(lastDays.toLong())
        return history
            .filter { it.kind == PartnerRequestKind.UNLOCK && it.sentAt > since && it.sentAt <= now }
            .groupBy { it.slot }
            .mapValues { (_, records) ->
                val statuses = records.map { it.effectiveStatus(now) }
                UnlockCounts(
                    requests = records.size,
                    approvals = statuses.count { it == UnlockRequestStatus.APPROVED },
                    denials = statuses.count { it == UnlockRequestStatus.DENIED },
                )
            }
    }

    private fun sentInWindow(history: List<UnlockRequestRecord>, now: Instant): List<Instant> =
        history.map { it.sentAt }.filter { it > now - RuleConstants.unlockRequestWindow && it <= now }.sorted()

    private fun gapRetryAt(history: List<UnlockRequestRecord>, now: Instant, kind: PartnerRequestKind): Instant? {
        if (kind != PartnerRequestKind.UNLOCK) return null
        return history.filter { it.kind == PartnerRequestKind.UNLOCK && it.sentAt <= now }
            .maxOfOrNull { it.sentAt }
            ?.plus(RuleConstants.unlockRequestMinimumGap)
    }
}
