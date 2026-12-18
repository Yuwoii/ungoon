package ch.phish.ungoon.features.squad

import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadWeek
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.squad.SquadInvite
import ch.phish.ungoon.data.squad.SquadMemberSummary
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.data.squad.SquadSharing
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.PrePromptTrigger
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.time.Instant
import java.util.UUID
import java.util.WeakHashMap

/**
 * What the squad screens share beyond `Squads` of the app core, which they all reach as different destinations: my
 * sharing switches, the invite made in this process and whom I cheered today (iOS `SquadStore`). In memory only, one
 * per [AppCore]; it never holds a mood, a name or a code longer than the process.
 */
class SquadSession internal constructor(private val core: AppCore) {
    private val sharingFlow = MutableStateFlow<SquadSharing?>(null)

    /** K6 switches; null until read (never a guessed value). */
    val sharing: StateFlow<SquadSharing?> = sharingFlow.asStateFlow()

    /** K3: the code made in this process (the server keeps only its hash, so an older one cannot be shown again). */
    var invite: SquadInvite? = null
        private set

    /** The members when [invite] was made: anyone who joined later may have used it. */
    private var inviteMembers: Set<UUID>? = null
    private var cheered: Pair<LocalDay, Set<UUID>>? = null

    val now: Instant get() = core.device.now()
    private val zone get() = core.device.calendar().zone
    val today: LocalDay get() = SquadWeek.localDay(now, zone)

    /** The phone's own week: the one K4 answers for. */
    val currentWeek: LocalDay get() = SquadWeek.start(now, zone)

    // Membership (K2, P4-Squad, K6)

    /** K2 "Start a squad" (SQ-1); then the one notification question of O7-Squad, when Android would still ask. */
    suspend fun create(): SquadError? = core.squads.create().errorOrNull ?: started()

    /** P4-Squad "Join" (SQ-3). */
    suspend fun join(code: String): SquadError? = core.squads.join(code).errorOrNull ?: started()

    private suspend fun started(): SquadError? {
        forget()
        core.notifications.offerPrePrompt(PrePromptTrigger.SQUAD)
        return null
    }

    /** SQ-10: silent and immediate. */
    suspend fun leave(): SquadError? = core.squads.leave().errorOrNull.also { if (it == null) forget() }

    /** No squad here any more: nothing of the old one stays. */
    fun forget() {
        sharingFlow.value = null
        invite = null
        inviteMembers = null
        cheered = null
    }

    // Invite (K3)

    /** The code of this process while it still works and nobody joined since (codes work once, SQ-2). */
    fun reusableInvite(overview: SquadOverview?): SquadInvite? {
        val made = invite ?: return null
        val known = inviteMembers
        if (overview != null && known != null && !known.containsAll(overview.members.map { it.id })) {
            invite = null
            inviteMembers = null
            return null
        }
        return made.takeIf { it.expiresAt > now }
    }

    suspend fun createInvite(): Outcome<SquadInvite, SquadError> = core.squads.createInvite().also { made ->
        val value = made.valueOrNull ?: return@also
        invite = value
        inviteMembers = core.squads.state.value.overview?.members?.map { it.id }?.toSet()
    }

    // Weekly check-in (K4) and the switches (K6)

    suspend fun loadSharing(): SquadError? = setSharing(null, null)

    /** Null = leave as it is. The core publishes my streak when it is switched back on. */
    suspend fun setSharing(streak: Boolean? = null, answer: Boolean? = null): SquadError? =
        when (val result = core.squads.setSharing(streak, answer)) {
            is Outcome.Success -> null.also { sharingFlow.value = result.value }
            is Outcome.Refused -> result.error
        }

    /**
     * K4 "Save". The switch is read first when unknown: guessing "off" would send no mood and erase one already shared
     * this week. When it cannot be read, nothing is sent.
     */
    suspend fun checkIn(answer: SquadCheckInAnswer): SquadError? {
        if (sharing.value == null) loadSharing()?.let { return it }
        val shares = sharing.value?.shareAnswer ?: return SquadError.Server
        return core.squads.checkIn(answer, shares).errorOrNull
    }

    /** K4-Done "Yes": share from now on, and this week's answer goes once more, now with its mood (SQ-8). */
    suspend fun shareFromNowOn(answer: SquadCheckInAnswer): SquadError? {
        setSharing(answer = true)?.let { return it }
        if (answer.mood == null || answerThisWeek != answer) return null
        return core.squads.checkIn(answer, sharesAnswer = true).errorOrNull
    }

    /** My answer for the current week, if given on this phone. Never read back from the server (D5). */
    val answerThisWeek: SquadCheckInAnswer?
        get() = core.device.snapshot?.squad?.answer?.takeIf { it.week == currentWeek }?.answer

    // Cheers (K5)

    private val cheeredToday: Set<UUID>
        get() = cheered?.takeIf { it.first == today }?.second.orEmpty()

    /** "Cheer" is offered: never to me, once per member per day here (the server also keeps 20 per squad). */
    fun canCheer(member: SquadMemberSummary): Boolean = !member.isMe && member.id !in cheeredToday

    suspend fun cheer(member: SquadMemberSummary): SquadError? {
        if (!canCheer(member)) return SquadError.CheerLimit
        val error = core.squads.cheer(member.id).errorOrNull
        if (error == null) cheered = today to (cheeredToday + member.id)
        return error
    }

    companion object {
        private val sessions = WeakHashMap<AppCore, SquadSession>()

        /** One per app core; screens are separate destinations, so the state cannot live in one of them. */
        fun of(core: AppCore): SquadSession = synchronized(sessions) { sessions.getOrPut(core) { SquadSession(core) } }
    }
}
