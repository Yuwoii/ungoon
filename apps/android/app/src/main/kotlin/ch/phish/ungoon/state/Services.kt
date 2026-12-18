package ch.phish.ungoon.state

import ch.phish.ungoon.blocking.api.BlockingAdapter
import ch.phish.ungoon.core.rules.DeviceClock
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.data.account.AccountService
import ch.phish.ungoon.data.account.PushAddress
import ch.phish.ungoon.data.partner.PartnerService
import ch.phish.ungoon.data.squad.SquadService
import ch.phish.ungoon.data.state.DeviceStateStore
import ch.phish.ungoon.data.state.HeartbeatContextStore
import kotlinx.coroutines.CoroutineScope
import java.time.Duration
import java.util.UUID

enum class NotificationPermission {
    /** Android would still show its question. */
    NOT_ASKED,
    ALLOWED,
    DENIED,
}

/** What the state layer needs of the phone besides blocking. Nothing here gets a module, an app or a site. */
interface Phone {
    suspend fun notificationPermission(): NotificationPermission

    /** Runs `backgroundCheckIn` in about 8 h, 14 h at the latest, again and again. False = no more. */
    fun planCheckIns(isWanted: Boolean)

    /** TA-1: runs `checkInFromBackground` once after about [after], also when this process has ended by then. */
    fun planSecondLook(after: Duration)

    /**
     * TA-3a: "open the app" to the person themselves, after each of these delays. Replaces the last plan; one that is
     * already shown stays until [clearCheckInReminder].
     */
    fun planCheckInReminders(after: List<Duration>)

    /** A check-in arrived, or there is nobody to check in for. */
    fun clearCheckInReminder()

    /** SQ-6. Replaces the last plan; the days are wall-clock days. */
    fun planSquadReminders(plan: SquadReminderPlan)

    /** Null = no push on this phone or in this build. */
    suspend fun pushAddress(): PushAddress?
}

/** SQ-6: the Sundays the "Weekly check-in" is still open. [isDiscreet]: the text then names no squad (PR-5). */
data class SquadReminderPlan(
    val days: List<LocalDay>,
    val hour: Int,
    val isDiscreet: Boolean,
    val zone: String,
    /** A reminder already shown goes too: answered, or it was not about this week. */
    val clearsShown: Boolean,
)

/** Photos and videos of "My why" (SO-3). They never leave the phone. */
interface WhyMediaFiles {
    suspend fun ids(): Set<UUID>
    suspend fun delete(ids: Set<UUID>)
}

/** Everything the state layer talks to. One set per process; tests and previews hand in fakes. */
class Services(
    val store: DeviceStateStore,
    val contexts: HeartbeatContextStore,
    val clock: DeviceClock,
    val calendar: () -> LocalCalendar,
    val blocking: BlockingAdapter,
    val partners: PartnerService,
    val accounts: AccountService,
    val squads: SquadService,
    val phone: Phone,
    val whyMedia: WhyMediaFiles,
    /** For the heartbeat: "0.1". */
    val appVersion: String,
    /**
     * Lives as long as the process and runs on **one** thread (the main thread in the app). The state layer counts on
     * that: between two suspension points nothing else changes.
     */
    val scope: CoroutineScope,
)
