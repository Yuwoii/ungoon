package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.privacy.HeartbeatPayload
import ch.phish.ungoon.core.privacy.WireAuthStatus
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.RuleOutcome
import ch.phish.ungoon.data.state.HeartbeatContext
import java.time.Duration
import java.time.Instant

/** TA-2, TA-3: when this phone checks in, and with what. All times are trusted time. */
object HeartbeatRules {
    private val inFrontEvery: Duration = Duration.ofMinutes(15)
    private val inBackgroundEvery: Duration =
        Duration.ofHours(RuleConstants.BACKGROUND_HEARTBEAT_EARLIEST_HOURS.toLong())
    private val reminderAfter: Duration = Duration.ofHours(RuleConstants.CHECK_IN_REMINDER_OFFSET_HOURS.toLong())

    /**
     * Only people with a partner of their own check in. [lastAccepted] = the last one the server took; a failed one
     * does not count. [isStart]: the app has just started, so it checks in whatever the time. [isStatusNews]: what it
     * would say about the permissions is not what the server was told last.
     */
    fun isDue(
        hasPartner: Boolean,
        lastAccepted: Instant?,
        now: Instant,
        isInFront: Boolean,
        isStart: Boolean = false,
        isStatusNews: Boolean = false,
    ): Boolean {
        if (!hasPartner) return false
        if (lastAccepted == null || isStart || isStatusNews) return true
        val since = Duration.between(lastAccepted, now)
        // Negative: trusted time was corrected backwards.
        return since.isNegative || since >= if (isInFront) inFrontEvery else inBackgroundEvery
    }

    /** TA-3a: "open the app" comes 30 h after the last accepted check-in. Null = cancel the reminder. */
    fun reminderAt(lastAccepted: Instant?, context: HeartbeatContext): Instant? =
        lastAccepted?.takeIf { context.hasPartner && context.hasModuleOn }?.plus(reminderAfter)

    /** [authStatus]: null = not clear right now; then [lastAuthStatus] is told, never a guess of "denied". */
    fun payload(
        context: HeartbeatContext,
        authStatus: WireAuthStatus?,
        lastAuthStatus: WireAuthStatus?,
        now: Instant,
        appVersion: String,
    ): RuleOutcome<HeartbeatPayload> = HeartbeatPayload.make(
        deviceId = context.deviceId,
        sentAt = now,
        authStatus = authStatus ?: lastAuthStatus ?: WireAuthStatus.NOT_DETERMINED,
        shieldsExpected = context.shieldCounts?.expected ?: 0,
        shieldsApplied = context.shieldCounts?.applied ?: 0,
        enabled = context.enabled,
        appVersion = appVersion,
    )
}
