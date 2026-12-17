package ch.phish.ungoon.data.net

import java.time.Duration
import java.time.Instant

/** The server's `Date`, with this phone's monotonic clock at the moment the answer arrived (SC-6). */
data class ServerTimeSample(
    val time: Instant,
    val uptime: Duration,
    val bootId: String?,
    /** From sending to the answer: [time] is at most this old. */
    val roundTrip: Duration,
)
