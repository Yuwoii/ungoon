package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable

/** One module's counters for one local day (SC-4). Stays on the phone. */
@Serializable
data class DayUsage(
    val day: LocalDay,
    /** ST-2: the strictest level the module held today; it decides how the day is judged. */
    val strictestLevel: Level,
    /** ST-1: the module was on at some point today. */
    val wasEnabled: Boolean,
    /** LV-2, LV-3: "Open anyway" taps. */
    val nudgeOpens: Int = 0,
    /** LV-2: "Close" taps. */
    val nudgeCloses: Int = 0,
    /** LV-3, ST-2: the open cap was reached at some point today. */
    val nudgeCapReached: Boolean = false,
    /** LV-4: finished Commit opens today = index of the next wait. */
    val commitOpens: Int = 0,
    /** SC-3: allowance minutes used today. */
    val allowanceUsedMinutes: Int = 0,
    /** LV-6, ST-2: opens after the allowance was used. */
    val commitExtensions: Int = 0,
    /** ST-2: an app was opened that Lockdown should have blocked, without a partner approval. */
    val lockdownBypasses: Int = 0,
    /** ST-2: partner approvals applied today (clean but assisted). */
    val approvedUnlocks: Int = 0,
    /** ST-5: a permission the blocking needs was taken away today. */
    val authorizationRevoked: Boolean = false,
)
