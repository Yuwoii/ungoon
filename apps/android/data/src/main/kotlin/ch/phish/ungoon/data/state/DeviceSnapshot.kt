package ch.phish.ungoon.data.state

import ch.phish.ungoon.core.blocking.AppSessions
import ch.phish.ungoon.core.blocking.RevocationWatch
import ch.phish.ungoon.core.privacy.PartnerKindConsent
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.CodedSerializer
import ch.phish.ungoon.core.rules.InstantSerializer
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.PendingChanges
import ch.phish.ungoon.core.rules.StreakDay
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.TimeReference
import ch.phish.ungoon.core.rules.UnlockRequestRecord
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.core.rules.UuidSerializer
import kotlinx.serialization.Serializable
import java.time.Instant
import java.util.UUID

/** FL-01: how the first run ended. */
@Serializable(with = FirstRunIntentSerializer::class)
enum class FirstRunIntent(override val code: String) : Coded {
    CUT_BACK("cutBack"),
    SUPPORT("support"),
    SKIPPED("skipped"),
    UNKNOWN("unknown"),
}

/** TA-5: how many blocks the last self-check expected and found. Two numbers, never which. */
@Serializable
data class ShieldCounts(val expected: Int, val applied: Int)

/** M1-Repaired. */
@Serializable
data class RepairNotice(
    @Serializable(with = SlotSetSerializer::class) val slots: Set<ModuleSlot>,
    @Serializable(with = InstantSerializer::class) val at: Instant,
)

/** A site the person added, in the order they did (WB-4). Never leaves the phone (D7). */
@Serializable
data class OwnSite(val domain: String, val slot: ModuleSlot) {
    override fun toString(): String = "OwnSite(redacted)"
}

/**
 * LV-11 "Ask partner": sent and not answered, or the answer not seen yet. [base] and [proposed] stay on the phone. A
 * later edit of the module closes the request, so an approval is never applied over newer settings.
 */
@Serializable
data class OpenWeakeningRequest(
    @Serializable(with = UuidSerializer::class) val id: UUID,
    val base: Module,
    val proposed: Module,
    /** MO-5: the approval deletes the module. */
    val isDelete: Boolean = false,
    @Serializable(with = InstantSerializer::class) val sentAt: Instant,
    val state: State = State.PENDING,
) {
    val slot: ModuleSlot get() = base.id

    @Serializable(with = OpenWeakeningStateSerializer::class)
    enum class State(override val code: String) : Coded {
        PENDING("pending"),
        DENIED("denied"),
        EXPIRED("expired"),
    }
}

/** An unknown state waits for nothing and applies nothing. */
internal object OpenWeakeningStateSerializer : CodedSerializer<OpenWeakeningRequest.State>(
    "OpenWeakeningState", OpenWeakeningRequest.State.entries, fallback = OpenWeakeningRequest.State.EXPIRED,
)

/**
 * Everything the app keeps on this phone. Nothing here is sent as it is; what is sent is built by the payloads of
 * `:core`. [toString] shows counts only.
 */
@Serializable
data class DeviceSnapshot(
    @Serializable(with = ModuleListSerializer::class) val modules: List<Module> = emptyList(),
    @Serializable(with = RuntimeMapSerializer::class) val runtimes: Map<ModuleSlot, ModuleRuntime> = emptyMap(),
    /**
     * Which apps the running Nudge and Commit opens lifted. The truth about opens, together with [runtimes]: write
     * both in the same update. The blocking engine only keeps a copy (`BlockingAdapter`).
     */
    val sessions: AppSessions = AppSessions(),
    /** LV-11: changes waiting 24 h. */
    val pending: PendingChanges = PendingChanges(),
    @Serializable(with = StreakDayMapSerializer::class)
    val streakDays: Map<ModuleSlot, List<StreakDay>> = emptyMap(),
    /** What the days older than the 90-day history added up to. */
    @Serializable(with = StreakSummaryMapSerializer::class)
    val streakBaselines: Map<ModuleSlot, StreakSummary> = emptyMap(),
    val timeReference: TimeReference = TimeReference(),

    val onboardingComplete: Boolean = false,
    val firstRunIntent: FirstRunIntent = FirstRunIntent.UNKNOWN,
    /** ON-3: the permissions the blocking needs were given at least once. */
    val everApproved: Boolean = false,
    /** FL-01b: saved but off, because the permissions were refused. */
    @Serializable(with = SlotSetSerializer::class) val awaitingAccessSlots: Set<ModuleSlot> = emptySet(),
    /** TA-1: a revocation handled at this time, so it is reported once. */
    @Serializable(with = InstantSerializer::class) val revokedAt: Instant? = null,
    /** T6 for [revokedAt] was not dismissed yet: it comes at the next start while access is still off. */
    val isTakeoverOwed: Boolean = false,
    /** TA-1: a switched-off permission waiting for the second look (`BlockingHealth`). */
    val revocationWatch: RevocationWatch = RevocationWatch(),
    val lastShieldCounts: ShieldCounts? = null,
    val repairNotice: RepairNotice? = null,
    val repairsThisMonth: List<@Serializable(with = InstantSerializer::class) Instant> = emptyList(),
    /** PR-5. */
    val discreetNotifications: Boolean = true,
    /** ON-7: questions already shown. Words, so that a retired one does no harm. */
    val shownPrePrompts: Set<String> = emptySet(),
    @Serializable(with = OwnSiteListSerializer::class) val ownSites: List<OwnSite> = emptyList(),

    /** TA-2: a random id of this installation, not of the phone or the person. It survives signing out. */
    @Serializable(with = UuidSerializer::class) val deviceId: UUID? = null,
    /** A digest of the push address the server has; the address itself is never kept. */
    val pushMarker: String? = null,
    /** UR-6. */
    @Serializable(with = UnlockHistorySerializer::class)
    val unlockHistory: List<UnlockRequestRecord> = emptyList(),
    /** S9: the latest one per module. */
    @Serializable(with = UnlockRequestMapSerializer::class)
    val unlockRequests: Map<ModuleSlot, OutgoingUnlockRequest> = emptyMap(),
    @Serializable(with = WeakeningMapSerializer::class)
    val weakeningRequests: Map<ModuleSlot, OpenWeakeningRequest> = emptyMap(),
    /** PA-8. */
    val partnerConsent: PartnerKindConsent = PartnerKindConsent(),
    /** TA-1: reports that could not be sent yet, oldest first (see `TamperQueue`). */
    @Serializable(with = TamperListSerializer::class)
    val tamperQueue: List<TamperEventPayload> = emptyList(),
    /** Those of [tamperQueue] that were sent at least once: the server may have them although no answer came. */
    @Serializable(with = TamperListSerializer::class)
    val tamperTried: List<TamperEventPayload> = emptyList(),
    /**
     * Signed out while paired: reports are still kept (not sent), and go out after the next sign-in if there is a
     * partner then. Otherwise signing out would make every weakening a silent one.
     */
    val keepsReportsSignedOut: Boolean = false,
    val squad: SquadLocalState? = null,

    val journal: PrivateJournal = PrivateJournal(),

    /** See [StoredState.Ready.lostEarlierState]. Kept until the person was told, also over a restart. */
    val lostEarlierState: Boolean = false,
) {
    /** PR-4: the private part alone. Modules, streaks and the account stay. */
    fun withoutJournal(): DeviceSnapshot = copy(journal = PrivateJournal(), squad = squad?.withoutAnswer())

    /** Signed out: everything that belonged to the account or a partner. The modules keep blocking. */
    fun withoutAccount(): DeviceSnapshot {
        val pending = UnlockRequestStatus.PENDING
        val cancelled = UnlockRequestStatus.CANCELLED
        return copy(
            pushMarker = null,
            unlockRequests = unlockRequests.mapValues { (_, request) ->
                if (request.status == pending) request.closed(cancelled) else request
            },
            unlockHistory = unlockHistory.map { if (it.status == pending) it.copy(status = cancelled) else it },
            weakeningRequests = emptyMap(),
            partnerConsent = PartnerKindConsent(),
            tamperQueue = emptyList(),
            tamperTried = emptyList(),
            squad = null,
        )
    }

    override fun toString(): String = "DeviceSnapshot(modules=${modules.size})"
}

/** The same request, ended on this phone. */
internal fun OutgoingUnlockRequest.closed(status: UnlockRequestStatus): OutgoingUnlockRequest = updated(
    OutgoingUnlockRequest(id, slot, requestedMinutes, reason, sentAt, expiresAt, status, grantedMinutes, respondedAt),
)
