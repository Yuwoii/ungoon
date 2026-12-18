package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.rules.DurationSerializer
import kotlinx.serialization.Serializable
import java.time.Duration

/** One look at everything the blocking needs. Null = the system gave no clear answer. */
data class BlockingFacts(
    /** The phone was unlocked since it started; before that the readings mean nothing. */
    val isUnlockedSinceBoot: Boolean,
    val usageAccess: Boolean?,
    val overlay: Boolean?,
    val isServiceRunning: Boolean,
    val isBatteryRestricted: Boolean = false,
    /** Null on phones without such a switch. */
    val isAutostartOff: Boolean? = null,
    val wasForceStopped: Boolean = false,
    val areNotificationsOn: Boolean = true,
    /** The `visibility` package reports that it cannot see some app. */
    val cannotSeeApps: Boolean = false,
    /** Blocking was set up once on this phone; without it a missing permission is no revocation. */
    val wasEverApproved: Boolean = true,
)

/** What the user sees, worst first. */
enum class BlockingNotice {
    /** No clear reading: keep showing the last state. */
    KEEP_LAST,

    /** T6. */
    USAGE_ACCESS_OFF,

    /** T6 with its own text. */
    OVERLAY_OFF,

    /** Amber "Blocking is paused" with a fix button. */
    PAUSED,

    /** Amber: some app is out of sight (clock set back, work profile), so "protected" would be a lie. */
    CANNOT_SEE_APPS,

    /** Repaired after a force stop: tell the user once. */
    REPAIRED_AFTER_FORCE_STOP,
    NONE,
}

/**
 * Remembers a switched-off permission until the second check. Persist it. Times are `elapsedRealtime`, so moving the
 * clock cannot hurry a report; after a reboot the wait starts again. A reboot shows in [bootId] (`BOOT_COUNT` as text,
 * as in `ClockReading`) or, where that is unknown, in an uptime lower than [since].
 *
 * Switch-offs that end before their second check add up in [shortOffs], so "off for 55 s, on for a moment, off again"
 * cannot be repeated for ever without the partner hearing of it. They are forgotten after a day without one
 * ([BlockingHealth.forgetShortOffsAfter], counted while the phone runs; a reboot keeps them).
 */
@Serializable
data class RevocationWatch(
    @Serializable(with = DurationSerializer::class) val since: Duration? = null,
    val isReported: Boolean = false,
    val bootId: String? = null,
    @Serializable(with = DurationSerializer::class) val shortOffs: Duration = Duration.ZERO,
    /** Uptime when the last short switch-off ended, and its boot. */
    @Serializable(with = DurationSerializer::class) val lastBack: Duration? = null,
    val lastBackBootId: String? = null,
) {
    internal fun isFromAnotherBoot(uptime: Duration, bootId: String?): Boolean =
        since == null || uptime < since || this.bootId != null && bootId != null && this.bootId != bootId

    internal fun forgettingOld(uptime: Duration, bootId: String?): RevocationWatch {
        val back = lastBack ?: return this
        val isThisBoot = uptime >= back && (lastBackBootId == null || bootId == null || lastBackBootId == bootId)
        val isOld = since == null && isThisBoot && uptime - back >= BlockingHealth.forgetShortOffsAfter
        return if (isOld) copy(shortOffs = Duration.ZERO, lastBack = null, lastBackBootId = null) else this
    }

    /** The permission is on again. A reported switch-off starts everything afresh. */
    internal fun ended(uptime: Duration, bootId: String?): RevocationWatch {
        if (since == null) return this
        if (isReported) return RevocationWatch()
        // Across a reboot the time it was off is not known: only what is known counts.
        val off = if (isFromAnotherBoot(uptime, bootId)) Duration.ZERO else uptime - since
        return RevocationWatch(shortOffs = shortOffs + off, lastBack = uptime, lastBackBootId = bootId)
    }
}

data class BlockingStatus(
    val notice: BlockingNotice,
    /** T4 / P1 warning, next to [notice]. Blocking still works. */
    val warnNotifications: Boolean,
    /**
     * Send `auth_revoked` now. True exactly once per switch-off, and only after the second check, or once short
     * switch-offs add up to [BlockingHealth.secondCheckAfter] (then possibly as the last one ends).
     */
    val tellPartner: Boolean,
    /** Look again at the latest after this time. */
    val checkAgainIn: Duration?,
    /** Store this. */
    val watch: RevocationWatch,
)

/**
 * The states an iPhone does not have (map-ios 7.5). Only a switched-off permission ever reaches the partner: one that
 * lasts a minute, or short ones that add up to a minute.
 */
object BlockingHealth {
    /** A "no" must still be one this much later before the partner hears of it; short ones add up to this. */
    val secondCheckAfter: Duration = Duration.ofSeconds(60)

    /** Short switch-offs older than this (with none since) no longer count. */
    val forgetShortOffsAfter: Duration = Duration.ofHours(24)

    fun evaluate(facts: BlockingFacts, watch: RevocationWatch, uptime: Duration, bootId: String?): BlockingStatus {
        val notice = notice(facts)
        val isRevoked = isRevoked(notice)
        val current = watch.forgettingOld(uptime, bootId)
        val next = when {
            // Unclear neither confirms nor clears a suspicion.
            notice == BlockingNotice.KEEP_LAST -> watch
            !facts.wasEverApproved -> RevocationWatch()
            !isRevoked -> current.ended(uptime, bootId)
            current.isFromAnotherBoot(uptime, bootId) -> current.copy(since = uptime, bootId = bootId)
            else -> current
        }
        val waited = next.since?.let(uptime::minus)
        val isPending = waited != null && isRevoked && !next.isReported
        val offInAll = next.shortOffs + (waited ?: Duration.ZERO)
        // A short one that just ended and brought the sum to a minute: told now, as it ends.
        val isEndedOverLimit = !isRevoked && notice != BlockingNotice.KEEP_LAST && watch.since != null &&
            next.since == null && next.shortOffs >= secondCheckAfter
        val tell = isPending && offInAll >= secondCheckAfter || isEndedOverLimit
        return BlockingStatus(
            notice = notice,
            warnNotifications = facts.isUnlockedSinceBoot && !facts.areNotificationsOn,
            tellPartner = tell,
            checkAgainIn = if (isPending && !tell) secondCheckAfter - offInAll else null,
            watch = when {
                isEndedOverLimit -> RevocationWatch()
                tell -> next.copy(isReported = true)
                else -> next
            },
        )
    }

    private fun notice(facts: BlockingFacts): BlockingNotice = when {
        !facts.isUnlockedSinceBoot -> BlockingNotice.KEEP_LAST
        facts.usageAccess == false -> BlockingNotice.USAGE_ACCESS_OFF
        facts.overlay == false -> BlockingNotice.OVERLAY_OFF
        facts.usageAccess == null || facts.overlay == null -> BlockingNotice.KEEP_LAST
        !facts.isServiceRunning || facts.isBatteryRestricted || facts.isAutostartOff == true -> BlockingNotice.PAUSED
        facts.cannotSeeApps -> BlockingNotice.CANNOT_SEE_APPS
        facts.wasForceStopped -> BlockingNotice.REPAIRED_AFTER_FORCE_STOP
        else -> BlockingNotice.NONE
    }

    private fun isRevoked(notice: BlockingNotice) =
        notice == BlockingNotice.USAGE_ACCESS_OFF || notice == BlockingNotice.OVERLAY_OFF
}
