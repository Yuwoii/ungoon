package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable
import java.time.Duration
import java.time.Instant

/**
 * One look at the phone's clocks, all taken at the same moment.
 *
 * On Android: [wall] = `System.currentTimeMillis()`, [uptime] = `SystemClock.elapsedRealtime()` (counts in deep sleep;
 * `uptimeMillis()` does not and would be wrong), [bootId] = `Settings.Global.BOOT_COUNT` as text.
 */
data class ClockReading(val wall: Instant, val uptime: Duration? = null, val bootId: String? = null)

/** Where rules' time comes from. Injected: `:core` never reads a clock itself. */
fun interface DeviceClock {
    fun read(): ClockReading
}

/**
 * Trusted clock against clock tampering (SC-6, LV-8, architecture §5.4).
 *
 * - The reference keeps one [anchor]: a trusted time paired with the monotonic clock and the boot id at that moment.
 * - **Same boot:** trusted time = anchor time + monotonic time since. The wall clock is ignored, so moving it changes
 *   nothing, and trusted time never freezes.
 * - **After a reboot:** how long the phone was off is unknown, so trusted time is anchor time + time since boot. A
 *   forward jump of the wall clock is not believed until [recordServerTime] confirms it. Until then locks last longer
 *   and days close later, which is the safe direction. [needsTimeConfirmation] says when to fetch a server time.
 * - **No anchor yet** (first launch): the wall clock is used and becomes the first anchor on [observe].
 * - **No monotonic reading** (previews and tests only): the wall clock is used as it is.
 * - Server time wins in both directions.
 */
@Serializable
data class TimeReference(val anchor: Anchor? = null) {
    @Serializable
    data class Anchor(
        /** Trusted time at the moment of [uptime]. */
        @Serializable(with = InstantSerializer::class) val time: Instant,
        /** Monotonic time since boot, sleep included, at that moment. */
        @Serializable(with = DurationSerializer::class) val uptime: Duration,
        val bootId: String? = null,
        /** The anchor came from a trusted server, not from the phone's clock. */
        val isServerTime: Boolean = false,
    ) {
        internal fun isSameBoot(uptime: Duration, bootId: String?): Boolean {
            if (this.bootId != null && bootId != null && this.bootId != bootId) return false
            return uptime >= this.uptime
        }
    }

    /** The time the rules should use. */
    fun trustedNow(reading: ClockReading): Instant {
        val uptime = reading.uptime ?: return reading.wall
        val anchor = anchor ?: return reading.wall
        return if (anchor.isSameBoot(uptime, reading.bootId)) {
            anchor.time + (uptime - anchor.uptime)
        } else {
            // Rebooted: only the time since boot is known for sure.
            anchor.time + maxOf(Duration.ZERO, uptime)
        }
    }

    /** Wall clock minus trusted time (positive = the wall clock is ahead). */
    fun deviceClockOffset(reading: ClockReading): Duration = Duration.between(trustedNow(reading), reading.wall)

    /** The wall clock is more than 2 min ahead of trusted time: fetch a server time and call [recordServerTime]. */
    fun needsTimeConfirmation(reading: ClockReading): Boolean = deviceClockOffset(reading) > confirmationTolerance

    /**
     * Call on every start, return to the front and service tick. Creates the first anchor, or a new one after a reboot
     * (keeping the safe trusted time). Within one boot it changes nothing.
     */
    fun observe(reading: ClockReading): TimeReference {
        val uptime = reading.uptime ?: return this
        if (anchor != null && anchor.isSameBoot(uptime, reading.bootId)) return this
        return TimeReference(Anchor(trustedNow(reading), uptime, reading.bootId, isServerTime = false))
    }

    /** Takes a trusted server time, read at the same moment as [uptime]. Replaces the anchor in either direction. */
    fun recordServerTime(serverTime: Instant, uptime: Duration, bootId: String? = null): TimeReference =
        TimeReference(Anchor(serverTime, uptime, bootId, isServerTime = true))

    companion object {
        /** A wall clock this far ahead of trusted time asks for confirmation (architecture §5.4). */
        val confirmationTolerance: Duration = Duration.ofMinutes(2)
    }
}
