package ch.phish.ungoon.state

import ch.phish.ungoon.core.privacy.SquadCheckInPayload
import ch.phish.ungoon.core.privacy.SquadCheerPayload
import ch.phish.ungoon.core.privacy.SquadStatsPayload
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadLimits
import ch.phish.ungoon.core.squads.SquadRules
import ch.phish.ungoon.core.squads.SquadWeek
import ch.phish.ungoon.data.squad.InviteLookup
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.squad.SquadInvite
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.data.squad.SquadSharing
import ch.phish.ungoon.data.state.SquadLocalState
import ch.phish.ungoon.data.work.ChangePublisher
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import java.util.UUID

/** My squad as last read. In memory only. */
data class SquadState(
    /** Null = not known yet. */
    val isIn: Boolean? = null,
    /** K1. Stays when a later read fails ([error]). */
    val overview: SquadOverview? = null,
    val error: SquadError? = null,
    /** K1-Removed, until "Got it". */
    val wasRemoved: Boolean = false,
    /** SQ-13. Null = not read yet. */
    val sharesStreak: Boolean? = null,
) {
    override fun toString(): String = "SquadState(isIn=$isIn, error=$error)"
}

/** K1 … K6 (SQ-1 … SQ-16): membership, the weekly check-in, my shared streak and the Sunday reminder. */
class Squads internal constructor(
    private val services: Services,
    private val device: DeviceState,
    private val people: PeopleState,
) {
    private val mutable = MutableStateFlow(SquadState())
    val state: StateFlow<SquadState> = mutable.asStateFlow()

    /** The address for pushes follows the membership ([Accounts.syncPush]). */
    internal var onMembershipChange: suspend () -> Unit = {}

    private val stats = ChangePublisher<Stats>()

    /** Counts my answers: an overview asked for before one was saved is older than it. */
    private var answers = 0

    /** Null: nothing recent enough to send. */
    private data class Stats(val payload: SquadStatsPayload?)

    // Reading

    /** K1 when it opens, and every refresh. */
    suspend fun refresh() {
        if (!people.now.isSignedIn) {
            membership(false)
            planReminder()
            return
        }
        val seen = answers
        val overview = services.squads.overview().getOrElse { error ->
            mutable.update { it.copy(error = error) }
            if (error == SquadError.NotSignedIn) membership(false)
            // Offline the squad of last time still gets its reminder.
            planReminder()
            return
        }
        // In one before, gone now, and not by leaving here: removed.
        if (state.value.isIn == true && overview == null) mutable.update { it.copy(wasRemoved = true) }
        loaded(overview, isOlderThanAnswer = seen != answers)
    }

    private suspend fun loaded(overview: SquadOverview?, isOlderThanAnswer: Boolean = false) {
        val was = state.value.isIn
        membership(overview != null)
        mutable.update { it.copy(overview = overview, error = null) }
        if (overview != null) {
            val now = device.now()
            device.update { it.copy(squad = it.squad.orNew().updated(overview, now, isOlderThanAnswer)) }
        }
        planReminder()
        if (overview != null && was != true) publishStreak()
        if (was != (overview != null)) onMembershipChange()
    }

    private suspend fun membership(isIn: Boolean) {
        if (!isIn) {
            stats.forget()
            mutable.update { it.copy(sharesStreak = null, overview = null) }
            // My answer and the cards I closed belong to that squad.
            if (device.snapshot?.squad != null) device.update { it.copy(squad = null) }
        }
        mutable.update { it.copy(isIn = isIn) }
    }

    // What the screens do

    /** P4: for any code, a partner's too. */
    suspend fun lookUpInvite(code: String): Outcome<InviteLookup, SquadError> = services.squads.lookUpInvite(code)

    suspend fun create(): Outcome<Unit, SquadError> = services.squads.create().alsoDone { started() }

    suspend fun join(code: String): Outcome<Unit, SquadError> = services.squads.join(code).alsoDone { started() }

    suspend fun createInvite(): Outcome<SquadInvite, SquadError> = services.squads.createInvite()

    suspend fun leave(): Outcome<Unit, SquadError> = services.squads.leave().alsoDone { loaded(null) }

    suspend fun remove(member: UUID): Outcome<Unit, SquadError> = services.squads.remove(member).alsoDone { refresh() }

    suspend fun block(member: UUID): Outcome<Unit, SquadError> = services.squads.block(member).alsoDone { refresh() }

    suspend fun unblock(member: UUID): Outcome<Unit, SquadError> = services.squads.unblock(member)

    suspend fun cheer(member: UUID): Outcome<Unit, SquadError> {
        val me = state.value.overview?.me?.id ?: return Outcome.Refused(SquadError.NotInSquad)
        val payload = SquadCheerPayload.make(member, me).getOrElse { return Outcome.Refused(SquadError.Server) }
        return services.squads.cheer(payload)
    }

    /**
     * K4. The mood leaves the phone only with [sharesAnswer]; otherwise the server hears that I checked in, nothing
     * else. True = the squad sees the mood.
     */
    suspend fun checkIn(answer: SquadCheckInAnswer, sharesAnswer: Boolean): Outcome<Boolean, SquadError> {
        val payload = SquadCheckInPayload.make(answer, sharesAnswer, device.now(), device.calendar().zone)
            .getOrElse { return Outcome.Refused(SquadError.InvalidWeek) }
        return services.squads.checkIn(payload).alsoDone {
            answers += 1
            device.update {
                it.copy(squad = it.squad.orNew().copy(answer = SquadLocalState.WeeklyAnswer(payload.weekStart, answer)))
            }
            refresh()
        }
    }

    /** K6. Null = leave as it is; both null only reads. */
    suspend fun setSharing(streak: Boolean? = null, answer: Boolean? = null): Outcome<SquadSharing, SquadError> =
        services.squads.setSharing(streak, answer).alsoDone { sharing ->
            val was = state.value.sharesStreak
            mutable.update { it.copy(sharesStreak = sharing.shareStreak) }
            if (sharing.shareStreak && was != true) {
                // The server forgot my streak while it was off.
                if (was == false) stats.forget()
                publishStreak()
            }
        }

    /** K1-WeekComplete was closed. */
    suspend fun celebrated(week: LocalDay) {
        device.update { it.copy(squad = it.squad.orNew().copy(celebratedWeek = week)) }
    }

    /** K4-Done: the one offer to share the answer was shown. */
    suspend fun shareOfferShown() {
        device.update { it.copy(squad = it.squad.orNew().copy(shareOfferShown = true)) }
    }

    /** K1-Removed "Got it". */
    fun removalSeen() = mutable.update { it.copy(wasRemoved = false) }

    private suspend fun started() {
        mutable.update { it.copy(sharesStreak = true, wasRemoved = false) }
        refresh()
    }

    internal fun noteRemoved() = mutable.update { it.copy(wasRemoved = true) }

    internal suspend fun signedOut() {
        membership(false)
        mutable.update { SquadState(isIn = false) }
        planReminder()
    }

    // SQ-16: my overall streak

    internal suspend fun publishStreak() {
        if (state.value.isIn != true) return
        if (state.value.sharesStreak == null) {
            val sharing = services.squads.setSharing(null, null).getOrElse { error ->
                if (error == SquadError.NotInSquad) removedMeanwhile()
                return
            }
            mutable.update { it.copy(sharesStreak = sharing.shareStreak) }
        }
        var isGone = false
        stats.publishIfNeeded(
            isAllowed = { state.value.isIn == true && state.value.sharesStreak == true && !isGone },
            current = { Stats(streakToShare()) },
            send = { value ->
                val payload = value.payload ?: return@publishIfNeeded Outcome.ok
                services.squads.publishStats(payload).also { isGone = it.errorOrNull == SquadError.NotInSquad }
            },
        )
        if (isGone) removedMeanwhile()
    }

    private suspend fun removedMeanwhile() {
        if (state.value.isIn != true) return
        mutable.update { it.copy(wasRemoved = true) }
        loaded(null)
    }

    /** Null while the counts are not from about today: the server refuses others. */
    private fun streakToShare(): SquadStatsPayload? {
        val snapshot = device.snapshot ?: return null
        val now = device.now()
        val calendar = device.calendar()
        val today = calendar.day(now)
        val entries = snapshot.streakCounts(now, calendar).entries
        val asOf = entries.maxOfOrNull { it.day } ?: today.previous()
        if (asOf.daysUntil(today) !in -1..2) return null
        return SquadStatsPayload.make(entries.map { it.summary }, asOf).valueOrNull
    }

    // SQ-6: Sundays at 18:00

    /** "Not read yet" must not cancel a reminder, so nothing happens while the state is unreadable. */
    internal suspend fun planReminder() {
        val snapshot = device.snapshot ?: return
        val zone = device.calendar().zone
        val squad = snapshot.squad.orNew()
        val isWanted = squad.isActive &&
            services.phone.notificationPermission() == NotificationPermission.ALLOWED
        val days = if (isWanted) {
            SquadRules.reminderDays(squad.answeredWeeks, device.now(), zone)
        } else {
            emptyList()
        }
        val week = SquadWeek.start(device.now(), zone)
        // On Sunday evening, still unanswered, the one on screen stays.
        val clearsShown = !isWanted || week in squad.answeredWeeks || days.firstOrNull()?.isoWeekStart == week
        services.phone.planSquadReminders(
            SquadReminderPlan(days, SquadLimits.REMINDER_HOUR, snapshot.discreetNotifications, zone.id, clearsShown),
        )
    }
}

private fun SquadLocalState?.orNew() = this ?: SquadLocalState()

internal suspend fun <T, E> Outcome<T, E>.alsoDone(work: suspend (T) -> Unit): Outcome<T, E> {
    if (this is Outcome.Success) work(value)
    return this
}
