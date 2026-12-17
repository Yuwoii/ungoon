package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable
import java.time.Duration
import java.time.Instant

/**
 * LV-4: the length of the Commit wait: `min(base × 2ⁿ, cap)` seconds, `n` = index of the open within the local day.
 * By default 30 s, 1, 2, 4, 8, 15, 15 … min. `n` goes back to 0 with the next local day, never earlier (SC-4, SC-6).
 */
object CommitCooldown {
    fun cooldown(
        openIndex: Int,
        base: Int = RuleConstants.COMMIT_COOLDOWN_BASE_SECONDS,
        cap: Int = RuleConstants.COMMIT_COOLDOWN_CAP_SECONDS,
    ): Int {
        var value = maxOf(0, base).toLong()
        // 40 doublings pass any cap; more would only risk an overflow.
        repeat(openIndex.coerceIn(0, 40)) {
            value *= RuleConstants.COMMIT_COOLDOWN_GROWTH
            if (value >= cap) return cap
        }
        return minOf(value, cap.toLong()).toInt()
    }

    fun cooldown(openIndex: Int, settings: CommitSettings): Int =
        cooldown(openIndex, settings.cooldownBaseSeconds, settings.cooldownCapSeconds)
}

/**
 * LV-4: one running wait, with the leave-and-return rule (S6-Cooling).
 *
 * - Time counts only while the wait screen is in front and has focus. The app calls [leave] when it loses the front and
 *   [resume] when it has it again, so leaving is never a shortcut.
 * - Back within 10 min, inclusive → the rest of the wait continues. Later → the same step starts again from zero.
 */
@Serializable
data class CooldownRun(
    /** Index of the open this wait is for (LV-4 `n`). */
    val step: Int,
    /** Full length in seconds. */
    val duration: Int,
    /** Time already waited before the current running stretch. */
    @Serializable(with = DurationSerializer::class) val elapsedBeforeSegment: Duration = Duration.ZERO,
    /** Start of the running stretch; null while the user is away. */
    @Serializable(with = InstantSerializer::class) val runningSince: Instant? = null,
    /** When the user left; null while running. */
    @Serializable(with = InstantSerializer::class) val leftAt: Instant? = null,
) {
    constructor(step: Int, duration: Int, startedAt: Instant) : this(step, duration, runningSince = startedAt)

    val isRunning: Boolean get() = runningSince != null

    fun elapsed(now: Instant): Duration {
        val since = runningSince ?: return elapsedBeforeSegment
        return elapsedBeforeSegment + maxOf(Duration.ZERO, Duration.between(since, now))
    }

    /** Whole seconds left, rounded up, never negative. */
    fun remainingSeconds(now: Instant): Int {
        val left = Duration.ofSeconds(duration.toLong()) - elapsed(now)
        if (left <= Duration.ZERO) return 0
        return (left.seconds + if (left.nano > 0) 1 else 0).toInt()
    }

    fun isFinished(now: Instant): Boolean = remainingSeconds(now) == 0

    /** Whether coming back at [now] would start the wait again (away for more than 10 min). False while running. */
    fun restartsOnReturn(now: Instant): Boolean =
        !isRunning && leftAt != null &&
            Duration.between(leftAt, now) > RuleConstants.commitCooldownResumeWindow

    /** S6-Cooling "Ready at 14:03": when the wait ends if the app stays in front from [now] on. */
    fun readyAt(now: Instant): Instant = now.plusSeconds(resume(now).remainingSeconds(now).toLong())

    /** The wait screen left the front. */
    fun leave(now: Instant): CooldownRun =
        if (isRunning) copy(elapsedBeforeSegment = elapsed(now), runningSince = null, leftAt = now) else this

    /** The wait screen is in front again. */
    fun resume(now: Instant): CooldownRun {
        if (isRunning) return this
        return copy(
            elapsedBeforeSegment = if (restartsOnReturn(now)) Duration.ZERO else elapsedBeforeSegment,
            runningSince = now,
            leftAt = null,
        )
    }
}
