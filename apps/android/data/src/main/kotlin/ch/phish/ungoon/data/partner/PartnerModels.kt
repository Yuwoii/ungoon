package ch.phish.ungoon.data.partner

import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.UnlockCounts
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.WeakeningReason
import java.time.Instant
import java.util.UUID

// What the partner screens show (P1–P9, X5). PRIVACY (brief D7, PA-4): names, modules, levels, states, counts and times
// only. A field that could carry an app, a site, a label or a typed reason is a defect.

/** P3: works once, for 24 h. The code opens a pairing, so [toString] leaves it out. */
data class Invite(val code: String, val link: String, val expiresAt: Instant) {
    val displayCode: String get() = InviteCode.display(code)

    override fun toString(): String = "Invite(expiresAt=$expiresAt)"
}

/** P1 "My partner". */
sealed interface MyPartner {
    data object None : MyPartner
    data class InviteOpen(val invite: Invite) : MyPartner
    data class Paired(val displayName: String, val since: Instant, val isMutual: Boolean) : MyPartner
}

/** P1 "I'm partner for": one friend. */
data class FriendSummary(
    val id: UUID,
    val displayName: String,
    val isMutual: Boolean,
    val modulesOn: Int,
    val openAlerts: Int,
)

/** P5: one module as a partner sees it. */
data class FriendModule(
    val slot: ModuleSlot,
    val isEnabled: Boolean,
    val level: Level,
    val lockedUntil: Instant?,
    val streak: StreakSummary,
)

/** PA-8: my own sharing as the server has it. */
data class PartnerSharing(
    val view: PartnerView,
    /** Kinds in my module states and streaks. */
    val publishedKinds: Set<ModuleKind> = emptySet(),
    /** Kinds in my requests and alerts, also of modules I deleted. */
    val earlierKinds: Set<ModuleKind> = emptySet(),
)

/** P5: what the friend lets me see (PA-8). */
sealed interface FriendSharing {
    data class PerModule(val modules: List<FriendModule>) : FriendSharing

    /** P5-OverallOnly: the server sends no kind at all. */
    data class OverallOnly(val isProtected: Boolean, val modulesOn: Int, val bestStreak: Int) : FriendSharing
}

/** P6: what I am asked. */
sealed interface PartnerRequestDetail {
    data class Unlock(val minutes: Int, val reason: UnlockPresetReason?) : PartnerRequestDetail

    /** LV-11: the kind of change, never what it is about. All null when the friend does not share kinds (PA-8). */
    data class Weakening(val change: WeakeningReason?, val from: Level?, val to: Level?) : PartnerRequestDetail
}

data class PartnerRequest(
    val id: UUID,
    val requesterName: String,
    /** Null = "a module": not shared (PA-8), or not known to this build. */
    val slot: ModuleSlot?,
    val detail: PartnerRequestDetail,
    val sentAt: Instant,
    val expiresAt: Instant,
)

sealed interface RequestAnswer {
    /** Null = as asked. */
    data class Approve(val minutes: Int? = null) : RequestAnswer
    data object Deny : RequestAnswer
}

/** P5. */
data class FriendOverview(
    val friend: FriendSummary,
    val lastCheckIn: Instant?,
    val thresholdHours: Int,
    val sharing: FriendSharing,
    val openRequest: PartnerRequest?,
    val counts30Days: UnlockCounts,
    /** SO-4: "hard moment" messages in 30 days. */
    val hardMoments30Days: Int,
) {
    /** TA-3: the alert about a silent phone exists only while a module is on. */
    val hasModulesOn: Boolean
        get() = when (sharing) {
            is FriendSharing.PerModule -> sharing.modules.any { it.isEnabled }
            is FriendSharing.OverallOnly -> sharing.modulesOn > 0
        }
}

/** P7. */
sealed interface PartnerAlertKind {
    data object Revoked : PartnerAlertKind
    data class Silent(val hours: Int) : PartnerAlertKind
    data object BackOnline : PartnerAlertKind
    data object Restored : PartnerAlertKind

    /** A lower level, with both levels. */
    data class Weakened(val slot: ModuleSlot, val from: Level, val to: Level) : PartnerAlertKind

    /** Any other weakening: its kind alone, null when the server sent none. */
    data class WeakenedChange(val slot: ModuleSlot, val change: WeakeningReason?) : PartnerAlertKind
    data class WeakeningStarted(
        val slot: ModuleSlot,
        val from: Level,
        val to: Level,
        val appliesAt: Instant,
    ) : PartnerAlertKind

    data class WeakeningStartedChange(
        val slot: ModuleSlot,
        val change: WeakeningReason?,
        val appliesAt: Instant,
    ) : PartnerAlertKind

    /** PA-8: by a friend who does not share kinds. */
    data object WeakenedUndisclosed : PartnerAlertKind
    data class WeakeningStartedUndisclosed(val appliesAt: Instant) : PartnerAlertKind
    data object HardMoment : PartnerAlertKind

    /** An iPhone friend switched the Safari list off. */
    data object WebBlockerOff : PartnerAlertKind
}

data class PartnerAlert(val id: UUID, val friendName: String, val kind: PartnerAlertKind, val at: Instant)

/** PA-5, M1-UnpairedCard: the person who did not unpair is told once, with the name and the time. */
data class PartnerNotice(val id: UUID, val counterpartName: String, val occurredAt: Instant) {
    companion object {
        /** One card at a time, the newest first. */
        val newestFirst: Comparator<PartnerNotice> =
            compareByDescending<PartnerNotice> { it.occurredAt }.thenBy { it.id.toString() }
    }
}

/** PA-7: an open "be my partner too". */
data class PartnerBackRequest(
    val id: UUID,
    val direction: Direction,
    /** Incoming: who asked. Outgoing: who was asked. */
    val displayName: String,
    val createdAt: Instant,
    val expiresAt: Instant,
) {
    enum class Direction { INCOMING, OUTGOING }
}

/** My own "Ask partner" for a weakening (LV-11). */
enum class WeakeningRequestStatus { PENDING, APPROVED, DENIED, EXPIRED, WITHDRAWN }
