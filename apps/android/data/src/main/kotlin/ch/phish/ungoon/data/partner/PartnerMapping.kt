package ch.phish.ungoon.data.partner

import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.core.rules.withCode
import ch.phish.ungoon.data.wire.ModuleRow
import ch.phish.ungoon.data.wire.OverviewRow
import ch.phish.ungoon.data.wire.RequestRow
import ch.phish.ungoon.data.wire.TamperRow
import ch.phish.ungoon.data.wire.slotFromWire
import java.time.Instant
import java.util.UUID

private fun levelFromWire(code: String?): Level? = code?.let { Level.entries.withCode(it) }

private fun changeFromWire(code: String?): WeakeningReason? = code?.let { WeakeningReason.entries.withCode(it) }

/** An alert stays open until its episode ends. */
private val episodeKinds = setOf("auth_revoked", "heartbeat_missing", "web_blocker_off")

internal fun OverviewRow.toSummary(modules: List<ModuleRow>, events: List<TamperRow>) = FriendSummary(
    id = userId,
    displayName = displayName,
    isMutual = mutual,
    modulesOn = modules.sumOf { it.modulesOn },
    openAlerts = events.count { it.kind in episodeKinds && it.resolvedAt == null },
)

internal fun OverviewRow.toSharing(modules: List<ModuleRow>): FriendSharing {
    if (!sharesKinds) {
        val total = modules.firstOrNull()
        return FriendSharing.OverallOnly(
            isProtected = total?.enabled ?: false,
            modulesOn = total?.modulesOn ?: 0,
            bestStreak = total?.bestStreak ?: 0,
        )
    }
    return FriendSharing.PerModule(modules.mapNotNull { it.toFriendModule() })
}

/** Null for a module that only has a streak left (deleted), or that this build does not know. */
private fun ModuleRow.toFriendModule(): FriendModule? {
    val slot = slotFromWire(moduleKind, moduleSlot) ?: return null
    val level = levelFromWire(level) ?: return null
    return FriendModule(slot, enabled ?: false, level, lockUntil, StreakSummary(currentStreak ?: 0, bestStreak ?: 0))
}

/** PA-8: a request without a module is shown as "a module", never left out. */
internal fun RequestRow.toPartnerRequest(friend: OverviewRow): PartnerRequest {
    val slot = if (friend.sharesKinds) slotFromWire(moduleKind, moduleSlot) else null
    val detail = when {
        requestKind != "weakening" -> PartnerRequestDetail.Unlock(
            requestedMinutes ?: DEFAULT_MINUTES, reasonFromWire(),
        )
        slot == null -> PartnerRequestDetail.Weakening(null, null, null)
        else -> PartnerRequestDetail.Weakening(
            changeFromWire(weakenChange), levelFromWire(level), levelFromWire(levelTo),
        )
    }
    return PartnerRequest(id, friend.displayName, slot, detail, createdAt, expiresAt)
}

private fun RequestRow.reasonFromWire(): UnlockPresetReason? =
    reasonCode?.let { UnlockPresetReason.entries.withCode(it) }

/** My own row for S9; null for a weakening, an unknown module or an unknown status. */
internal fun RequestRow.toOutgoing(): OutgoingUnlockRequest? {
    if (requestKind != "unlock") return null
    return OutgoingUnlockRequest(
        id = id,
        slot = slotFromWire(moduleKind, moduleSlot) ?: return null,
        requestedMinutes = requestedMinutes ?: return null,
        reason = reasonFromWire(),
        sentAt = createdAt,
        expiresAt = expiresAt,
        status = UnlockRequestStatus.entries.withCode(status) ?: return null,
        grantedMinutes = grantedMinutes,
        respondedAt = respondedAt,
    )
}

/** P7: newest first. */
internal fun alertsOf(friend: OverviewRow, events: List<TamperRow>): List<PartnerAlert> {
    val hardMoment = friend.lastSosAt?.let {
        PartnerAlert(
            derivedId(friend.partnershipId, HARD_MOMENT_SALT), friend.displayName, PartnerAlertKind.HardMoment, it,
        )
    }
    return (events.flatMap { it.toAlerts(friend) } + listOfNotNull(hardMoment))
        .sortedWith(compareByDescending<PartnerAlert> { it.at }.thenBy { it.id.toString() })
}

/** The event and, for an episode, its end. */
private fun TamperRow.toAlerts(friend: OverviewRow): List<PartnerAlert> {
    fun happened(kind: PartnerAlertKind) = listOf(PartnerAlert(id, friend.displayName, kind, detectedAt))
    fun ended(kind: PartnerAlertKind) = listOfNotNull(
        resolvedAt?.let { PartnerAlert(derivedId(id, END_SALT), friend.displayName, kind, it) },
    )
    return when (kind) {
        "auth_revoked" -> happened(PartnerAlertKind.Revoked) + ended(PartnerAlertKind.Restored)
        "heartbeat_missing" ->
            happened(PartnerAlertKind.Silent(friend.thresholdHours)) + ended(PartnerAlertKind.BackOnline)
        // PA-8: the Safari list hints at the kind of module.
        "web_blocker_off" ->
            if (friend.sharesKinds) {
                happened(PartnerAlertKind.WebBlockerOff) + ended(PartnerAlertKind.Restored)
            } else {
                happened(PartnerAlertKind.WeakenedUndisclosed)
            }
        "module_weakened" -> happened(weakened(friend))
        "weakening_started" ->
            happened(weakeningStarted(friend, effectiveAt ?: (detectedAt + RuleConstants.lockdownWeakeningDelay)))
        // Cancelled, retired or meant for nobody: no alert.
        else -> emptyList()
    }
}

private fun TamperRow.weakened(friend: OverviewRow): PartnerAlertKind {
    val slot = sharedSlot(friend) ?: return PartnerAlertKind.WeakenedUndisclosed
    val from = levelFromWire(levelFrom)
    val to = levelFromWire(levelTo)
    return if (from != null && to != null) {
        PartnerAlertKind.Weakened(slot, from, to)
    } else {
        PartnerAlertKind.WeakenedChange(slot, changeFromWire(weakenChange))
    }
}

private fun TamperRow.weakeningStarted(friend: OverviewRow, appliesAt: Instant): PartnerAlertKind {
    val slot = sharedSlot(friend) ?: return PartnerAlertKind.WeakeningStartedUndisclosed(appliesAt)
    val from = levelFromWire(levelFrom)
    val to = levelFromWire(levelTo)
    return if (from != null && to != null) {
        PartnerAlertKind.WeakeningStarted(slot, from, to, appliesAt)
    } else {
        PartnerAlertKind.WeakeningStartedChange(slot, changeFromWire(weakenChange), appliesAt)
    }
}

private fun TamperRow.sharedSlot(friend: OverviewRow) =
    if (friend.sharesKinds) slotFromWire(moduleKind, moduleSlot) else null

private const val DEFAULT_MINUTES = 15
private const val END_SALT = 0x01
private const val HARD_MOMENT_SALT = 0x50

/** The same id every time for a row made from another one, as on the iPhone (first and last byte changed). */
internal fun derivedId(id: UUID, salt: Int): UUID =
    UUID(id.mostSignificantBits xor (salt.toLong() shl 56), id.leastSignificantBits xor salt.toLong())
