package ch.phish.ungoon.data.wire

import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.privacy.WireModule
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.withCode
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// The rows of `api/openapi.yaml` as the partner screens need them. Words with a fixed set of values stay text here: the
// mapping decides what an unknown one means, so a newer server cannot make a whole list unreadable.

@Serializable
internal class IdRow(val id: ServerId)

@Serializable
internal class StatusRow(val id: ServerId, val status: String)

@Serializable
internal class ProfileRow(val id: ServerId, @SerialName("display_name") val displayName: String)

@Serializable
internal class PartnershipRow(
    val id: ServerId,
    @SerialName("partner_id") val partnerId: ServerId? = null,
    val status: String,
    val mutual: Boolean,
    @SerialName("created_at") val createdAt: ServerTime,
    @SerialName("accepted_at") val acceptedAt: ServerTime? = null,
)

@Serializable
internal class InviteRow(
    @SerialName("invite_code") val code: String,
    @SerialName("expires_at") val expiresAt: ServerTime,
)

/** `kind` came with squads; without it the code is a partner code. */
@Serializable
internal class LookupRow(
    val kind: String? = null,
    val status: String,
    @SerialName("display_name") val displayName: String,
)

@Serializable
internal class AcceptedRow(@SerialName("partnership_id") val partnershipId: ServerId, val mutual: Boolean)

@Serializable
internal class OverviewRow(
    @SerialName("partnership_id") val partnershipId: ServerId,
    @SerialName("user_id") val userId: ServerId,
    @SerialName("display_name") val displayName: String,
    val mutual: Boolean,
    @SerialName("last_check_in_at") val lastCheckInAt: ServerTime? = null,
    @SerialName("heartbeat_threshold_hours") val thresholdHours: Int,
    @SerialName("partner_view") val partnerView: String? = null,
    @SerialName("last_sos_at") val lastSosAt: ServerTime? = null,
    @SerialName("sos_count_30d") val sosCount: Int? = null,
) {
    /** PA-8: kinds only on an explicit `per_module`; missing or unknown means the overall state. */
    val sharesKinds: Boolean get() = partnerView == PartnerView.PER_MODULE.code
}

@Serializable
internal class ModuleRow(
    @SerialName("module_kind") val moduleKind: String? = null,
    @SerialName("module_slot") val moduleSlot: Int? = null,
    val enabled: Boolean? = null,
    val level: String? = null,
    @SerialName("lock_until") val lockUntil: ServerTime? = null,
    @SerialName("current_streak") val currentStreak: Int? = null,
    @SerialName("best_streak") val bestStreak: Int? = null,
    @SerialName("modules_on") val modulesOn: Int,
)

@Serializable
internal class TamperRow(
    val id: ServerId,
    val kind: String,
    @SerialName("module_kind") val moduleKind: String? = null,
    @SerialName("module_slot") val moduleSlot: Int? = null,
    @SerialName("weaken_change") val weakenChange: String? = null,
    @SerialName("level_from") val levelFrom: String? = null,
    @SerialName("level_to") val levelTo: String? = null,
    @SerialName("effective_at") val effectiveAt: ServerTime? = null,
    @SerialName("detected_at") val detectedAt: ServerTime,
    @SerialName("resolved_at") val resolvedAt: ServerTime? = null,
)

@Serializable
internal class CountRow(
    @SerialName("window_days") val windowDays: Int,
    val requested: Int,
    val approved: Int,
    val denied: Int,
)

/** Strict on purpose: a kind that cannot be read here must not be taken for "not shared". */
@Serializable
internal class SharingRow(
    @SerialName("partner_view") val view: PartnerView,
    @SerialName("published_kinds") val publishedKinds: Set<ModuleKind>,
    @SerialName("earlier_kinds") val earlierKinds: Set<ModuleKind>,
)

@Serializable
internal class RequestRow(
    val id: ServerId,
    @SerialName("requester_id") val requesterId: ServerId? = null,
    @SerialName("request_kind") val requestKind: String,
    @SerialName("module_kind") val moduleKind: String? = null,
    @SerialName("module_slot") val moduleSlot: Int? = null,
    val level: String? = null,
    @SerialName("requested_minutes") val requestedMinutes: Int? = null,
    @SerialName("weaken_change") val weakenChange: String? = null,
    @SerialName("level_to") val levelTo: String? = null,
    @SerialName("reason_code") val reasonCode: String? = null,
    val status: String,
    @SerialName("granted_minutes") val grantedMinutes: Int? = null,
    @SerialName("created_at") val createdAt: ServerTime,
    @SerialName("expires_at") val expiresAt: ServerTime,
    @SerialName("responded_at") val respondedAt: ServerTime? = null,
)

@Serializable
internal class RequestCreatedRow(val request: RequestRow)

@Serializable
internal class WithdrawnRow(val ok: Boolean, val id: ServerId, val status: String)

@Serializable
internal class PartnerBackRow(
    @SerialName("request_id") val requestId: ServerId,
    val direction: String,
    @SerialName("display_name") val displayName: String,
    @SerialName("created_at") val createdAt: ServerTime,
    @SerialName("expires_at") val expiresAt: ServerTime,
)

@Serializable
internal class PartnerBackCreatedRow(
    @SerialName("request_id") val requestId: ServerId,
    @SerialName("expires_at") val expiresAt: ServerTime,
)

@Serializable
internal class NoticeRow(
    val id: ServerId,
    val kind: String,
    @SerialName("counterpart_name") val counterpartName: String,
    @SerialName("occurred_at") val occurredAt: ServerTime,
)

/** Null for a module this build does not have. */
internal fun slotFromWire(kind: String?, number: Int?): ModuleSlot? =
    kind?.let { ModuleKind.entries.withCode(it) }?.let { WireModule(it, number ?: 0).slot }
