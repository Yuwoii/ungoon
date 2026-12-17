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
 */
@Serializable
data class RevocationWatch(
    @Serializable(with = DurationSerializer::class) val since: Duration? = null,
    val isReported: Boolean = false,
    val bootId: String? = null,
) {
    internal fun isFromAnotherBoot(uptime: Duration, bootId: String?): Boolean =
        since == null || uptime < since || this.bootId != null && bootId != null && this.bootId != bootId
}

data class BlockingStatus(
    val notice: BlockingNotice,
    /** T4 / P1 warning, next to [notice]. Blocking still works. */
    val warnNotifications: Boolean,
    /** Send `auth_revoked` now. True exactly once per switch-off, and only after the second check. */
    val tellPartner: Boolean,
    /** Look again at the latest after this time. */
    val checkAgainIn: Duration?,
    /** Store this. */
    val watch: RevocationWatch,
)

/** The states an iPhone does not have (map-ios 7.5). Only a switched-off permission ever reaches the partner. */
object BlockingHealth {
    /** A "no" must still be one this much later before the partner hears of it. */
    val secondCheckAfter: Duration = Duration.ofSeconds(60)

    fun evaluate(facts: BlockingFacts, watch: RevocationWatch, uptime: Duration, bootId: String?): BlockingStatus {
        val notice = notice(facts)
        val next = when {
            // Unclear neither confirms nor clears a suspicion.
            notice == BlockingNotice.KEEP_LAST -> watch
            !isRevoked(notice) || !facts.wasEverApproved -> RevocationWatch()
            watch.isFromAnotherBoot(uptime, bootId) -> watch.copy(since = uptime, bootId = bootId)
            else -> watch
        }
        val waited = next.since?.let(uptime::minus)
        val isPending = waited != null && isRevoked(notice) && !next.isReported
        val tell = isPending && waited >= secondCheckAfter
        return BlockingStatus(
            notice = notice,
            warnNotifications = facts.isUnlockedSinceBoot && !facts.areNotificationsOn,
            tellPartner = tell,
            checkAgainIn = if (isPending && !tell) secondCheckAfter - waited else null,
            watch = if (tell) next.copy(isReported = true) else next,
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
