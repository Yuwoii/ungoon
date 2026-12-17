package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.TimeReference
import ch.phish.ungoon.data.net.ServerTimeSample
import java.time.Duration

/** SC-6: the `Date` of any answer keeps trusted time right. */
object ServerTime {
    /** A slower answer says too little about "now". */
    private val longestRoundTrip: Duration = Duration.ofSeconds(10)

    /** `Date` has whole seconds and was written up to one round trip ago; less than this is no news. */
    private val noise: Duration = Duration.ofSeconds(15)

    /** The new reference, or null when [reference] is good already (so nothing has to be saved). */
    fun adopt(reference: TimeReference, sample: ServerTimeSample): TimeReference? {
        if (sample.roundTrip > longestRoundTrip) return null
        val known = reference.trustedNow(ClockReading(sample.time, sample.uptime, sample.bootId))
        val isConfirmed = reference.anchor?.let {
            it.isServerTime && it.bootId == sample.bootId && it.uptime <= sample.uptime
        } ?: false
        if (isConfirmed && Duration.between(known, sample.time).abs() <= noise) return null
        return reference.recordServerTime(sample.time, sample.uptime, sample.bootId)
    }
}
