package ch.phish.ungoon.core.blocking.visibility

/** The usage events the tracker needs, in our own words (`UsageEvents.Event` types in brackets). */
enum class SignalType {
    /** ACTIVITY_RESUMED (1). */
    RESUMED,

    /** ACTIVITY_PAUSED (2). */
    PAUSED,

    /** ACTIVITY_STOPPED (23). */
    STOPPED,

    /** SCREEN_INTERACTIVE (15). */
    SCREEN_ON,

    /** SCREEN_NON_INTERACTIVE (16). */
    SCREEN_OFF,

    /** DEVICE_SHUTDOWN (26). */
    SHUTDOWN,

    /** DEVICE_STARTUP (27). */
    STARTUP,

    /** From our own broadcast receiver; there is no usage event for it. */
    USER_UNLOCKED,
}

/**
 * One usage event. [at] is wall-clock milliseconds, as the system reports it. [instance] tells two windows of one
 * activity apart; normal apps cannot read it, so it is usually null and the tracker works without it.
 */
data class UsageSignal(
    val type: SignalType,
    val at: Long,
    val pkg: String = "",
    val activity: String = "",
    val instance: Int? = null,
) {
    /** App names never reach a log. */
    override fun toString(): String = "UsageSignal($type at $at)"
}

/** Both clocks, read at the same moment: `currentTimeMillis()` and `elapsedRealtime()`. */
data class LoopClock(val wallMs: Long, val elapsedMs: Long)

/** The numbers of the engine, from the spike's measurements (a1-spike.md). */
object VisibilityTimes {
    /** An app that is paused this long without a stop is still on screen: picture-in-picture, split screen, bubble. */
    const val LINGER_MS = 2_500L

    /**
     * The same while our block screen is in front. Stops were recorded up to 2.7 s after our first frame, and their
     * event comes late on top. Waiting costs nothing: the app is covered.
     */
    const val COVERED_LINGER_MS = 4_000L

    /** Events arrive up to about 0.7 s late; wait this long before a missing one means something. */
    const val GRACE_MS = 2_500L

    /** Paused under something that is not the home screen. A bit longer than the latest stop on record (2.7 s). */
    const val GLASS_MS = 3_000L

    /** How late the stop of an earlier window may come, after its activity is back in front. */
    const val STOP_DUE_MS = 10_000L

    /** Between leaving the home screen and the next app's event. */
    const val HOME_LEFT_MS = 1_500L

    /** A display that was off this long has stopped every activity. A quick flick may not have. */
    const val LONG_SLEEP_MS = 10_000L

    /** Nothing at all in front for this long: some app is out of our sight. */
    const val FRONT_UNKNOWN_MS = 5_000L

    /** No entry lives longer without a new event, except the one that came to the front last. */
    const val MAX_AGE_MS = 12 * 3_600_000L
    const val MAX_PAUSED_AGE_MS = 6 * 3_600_000L

    /** A press on "Close" explains what happens next only for a while. */
    const val CLOSE_VALID_MS = 10_000L
}
