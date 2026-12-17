package ch.phish.ungoon.data.fake

import ch.phish.ungoon.core.privacy.SquadCheckInPayload
import ch.phish.ungoon.core.privacy.SquadCheerPayload
import ch.phish.ungoon.core.privacy.SquadStatsPayload
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.squads.SquadCheerRecord
import ch.phish.ungoon.core.squads.SquadInviteStatus
import ch.phish.ungoon.core.squads.SquadMember
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRefusal
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.core.squads.SquadRules
import ch.phish.ungoon.core.squads.SquadStreak
import ch.phish.ungoon.core.squads.SquadStreakRules
import ch.phish.ungoon.core.squads.SquadWeek
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.data.OutcomeScope
import ch.phish.ungoon.data.outcome
import ch.phish.ungoon.data.partner.InviteCode
import ch.phish.ungoon.data.squad.InviteLookup
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.squad.SquadInvite
import ch.phish.ungoon.data.squad.SquadMemberSummary
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.data.squad.SquadService
import ch.phish.ungoon.data.squad.SquadSharing
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

/**
 * For previews and tests: one squad in memory under the rules of `:core` (D5 reveal, 8 members, 3 codes, cheer limits,
 * the streak once a week). Not for calls from several threads.
 */
class FakeSquadService(
    private val zone: ZoneId = ZoneId.of("Europe/Zurich"),
    var now: () -> Instant = Instant::now,
) : SquadService {
    data class Person(
        val id: UUID,
        val name: String,
        val role: SquadRole = SquadRole.MEMBER,
        val joinedAt: Instant,
        val sharesStreak: Boolean = true,
        val sharesAnswer: Boolean = false,
        val overallStreak: Int? = null,
    )

    // Script
    var isOffline = false

    /** The next call fails with this, once. */
    var nextError: SquadError? = null
    var myId: UUID? = FakeAccountService.myId
    var myName = "Sam"

    /** Codes of other squads → their members, the inviter first. */
    val squadInvites = mutableMapOf<String, List<Person>>()

    /** Codes that belong to a partner. */
    val partnerInvites = mutableMapOf("K7P2XQ9M" to "Alex")

    /** In the order they joined. */
    var people: List<Person> = emptyList()
    var streak: SquadStreak = SquadStreak.of()
    private val checkIns = mutableMapOf<UUID, Pair<LocalDay, SquadWeekMood?>>()
    private val openCodes = mutableMapOf<String, Instant>()
    val blocked = mutableSetOf<UUID>()

    // What was sent
    val calls = mutableListOf<String>()
    val cheers = mutableListOf<SquadCheerRecord>()
    val stats = mutableListOf<SquadStatsPayload>()

    private val week: LocalDay get() = SquadWeek.start(now(), zone)

    /** Another member answers. */
    fun checkIn(person: UUID, mood: SquadWeekMood?) {
        checkIns[person] = week to mood
        countWeek()
    }

    override suspend fun overview(): Outcome<SquadOverview?, SquadError> = call("overview") { me ->
        val mine = people.firstOrNull { it.id == me } ?: return@call null
        val phase = SquadRules.phase(people.size)
        val isActive = phase == SquadPhase.ACTIVE
        SquadOverview(
            phase = phase,
            myRole = mine.role,
            memberCount = people.size,
            streakWeeks = streak.displayed(week, phase),
            bestStreakWeeks = streak.bestStreakWeeks.takeIf { isActive },
            lastCompleteWeek = streak.lastCompleteWeek?.takeIf { isActive && it >= SquadWeek.previous(week) },
            nextOwnerId = people.firstOrNull { it.id != me }?.id.takeIf { mine.role == SquadRole.OWNER },
            members = people.sortedBy { it.name }.map { it.summary(me, isActive) },
        )
    }

    private fun Person.summary(me: UUID, isActive: Boolean): SquadMemberSummary {
        val answer = checkIns[id]?.takeIf { it.first == week }
        val haveIAnswered = checkIns[me]?.first == week
        val shared = answer?.second.takeIf { sharesAnswer && isActive }
        val visible = SquadRules.visibleMood(shared, isMe = id == me, viewerAnsweredThisWeek = haveIAnswered)
        return SquadMemberSummary(
            id = id,
            displayName = name,
            role = role,
            isMe = id == me,
            checkedIn = if (isActive) answer != null else null,
            mood = visible,
            overallStreak = overallStreak.takeIf { isActive && sharesStreak },
            needsEncouragement = id != me && visible == SquadWeekMood.ROUGH,
        )
    }

    override suspend fun lookUpInvite(code: String): Outcome<InviteLookup, SquadError> = call("lookup") { me ->
        val typed = InviteCode.normalise(code)
        val partner = partnerInvites[typed]
        val inviter = squadInvites[typed]?.firstOrNull()
        when {
            partner != null -> InviteLookup.Partner(partner)
            inviter == null -> refuse(SquadError.InvalidCode)
            isIn(me) -> InviteLookup.SquadWhileInSquad(inviter.name)
            else -> InviteLookup.Squad(inviter.name)
        }
    }

    override suspend fun create(): Outcome<Unit, SquadError> = call("create") { me ->
        if (isIn(me)) refuse(SquadError.AlreadyInSquad)
        start(listOf(Person(me, myName, SquadRole.OWNER, now())))
    }

    override suspend fun createInvite(): Outcome<SquadInvite, SquadError> = call("invite") { me ->
        requireSquad(me)
        val allowed = SquadRules.canCreateInvite(people.size, openCodes.values.map { SquadInviteStatus(it) }, now())
        when (allowed.errorOrNull) {
            null -> Unit
            SquadRefusal.SQUAD_FULL -> refuse(SquadError.SquadFull)
            else -> refuse(SquadError.InviteLimit)
        }
        // Digits 2–4 exist in the alphabet, so the codes differ and are valid.
        val invite = SquadInvite("SQUADTE${2 + openCodes.size}", SquadRules.inviteExpiry(now()))
        openCodes[invite.code] = invite.expiresAt
        invite
    }

    override suspend fun join(code: String): Outcome<Unit, SquadError> = call("join") { me ->
        if (isIn(me)) refuse(SquadError.AlreadyInSquad)
        val others = squadInvites.remove(InviteCode.normalise(code)) ?: refuse(SquadError.InvalidCode)
        start(others + Person(me, myName, joinedAt = now()))
    }

    private fun start(members: List<Person>) {
        people = members
        streak = SquadStreak.of()
        checkIns.clear()
        openCodes.clear()
    }

    override suspend fun leave(): Outcome<Unit, SquadError> = call("leave") { me ->
        requireSquad(me)
        start(emptyList())
    }

    override suspend fun remove(member: UUID): Outcome<Unit, SquadError> = call("remove") { me ->
        requireSquad(me)
        if (SquadRules.canRemove(member, me, people.map { it.asMember() }).errorOrNull != null) {
            refuse(SquadError.NotInSquad)
        }
        people = people.filterNot { it.id == member }
        countWeek()
    }

    override suspend fun checkIn(payload: SquadCheckInPayload): Outcome<Boolean, SquadError> = call("checkin") { me ->
        requireSquad(me)
        if (!SquadWeek.isAcceptedByServer(payload.weekStart, now())) refuse(SquadError.InvalidWeek)
        val mood = payload.mood.takeIf { people.any { it.id == me && it.sharesAnswer } }
        checkIns[me] = payload.weekStart to mood
        countWeek()
        mood != null
    }

    override suspend fun setSharing(
        shareStreak: Boolean?,
        shareAnswer: Boolean?,
    ): Outcome<SquadSharing, SquadError> = call("set_sharing") { me ->
        requireSquad(me)
        people = people.map {
            if (it.id != me) {
                it
            } else {
                it.copy(
                    sharesStreak = shareStreak ?: it.sharesStreak,
                    sharesAnswer = shareAnswer ?: it.sharesAnswer,
                )
            }
        }
        people.first { it.id == me }.let { SquadSharing(it.sharesStreak, it.sharesAnswer) }
    }

    override suspend fun cheer(payload: SquadCheerPayload): Outcome<Unit, SquadError> = call("cheer") { me ->
        requireSquad(me)
        val today = SquadWeek.localDay(now(), zone)
        val sentToday = cheers.filter { it.day == today }
        val members = people.map { it.id }.toSet()
        val refusal = SquadRules.canCheer(me, payload.recipient, members, sentToday, today)
        when (refusal.errorOrNull) {
            null -> cheers += SquadCheerRecord(me, payload.recipient, today)
            SquadRefusal.NOT_A_MEMBER -> refuse(SquadError.NotInSquad)
            SquadRefusal.CHEER_ALREADY_SENT_TODAY, SquadRefusal.SQUAD_CHEER_LIMIT_REACHED ->
                refuse(SquadError.CheerLimit)
            else -> refuse(SquadError.Server)
        }
    }

    override suspend fun block(member: UUID): Outcome<Unit, SquadError> = call("block") { blocked += member }

    override suspend fun unblock(member: UUID): Outcome<Unit, SquadError> = call("unblock") { blocked -= member }

    override suspend fun publishStats(payload: SquadStatsPayload): Outcome<Unit, SquadError> =
        call("publish_squad_stats") { me ->
            stats += payload
            people = people.map { if (it.id == me) it.copy(overallStreak = payload.current) else it }
        }

    private fun countWeek() {
        val answered = checkIns.filterValues { it.first == week }.keys
        SquadStreakRules.evaluate(streak, week, people.map { it.asMember() }, answered)?.let { streak = it }
    }

    private fun Person.asMember() = SquadMember(id, role, joinedAt, SquadWeek.start(joinedAt, zone))

    private fun isIn(me: UUID): Boolean = people.any { it.id == me }

    private fun OutcomeScope<SquadError>.requireSquad(me: UUID) {
        if (!isIn(me)) refuse(SquadError.NotInSquad)
    }

    private inline fun <T> call(name: String, work: OutcomeScope<SquadError>.(UUID) -> T): Outcome<T, SquadError> =
        outcome {
            calls += name
            nextError?.let {
                nextError = null
                refuse(it)
            }
            if (isOffline) refuse(SquadError.Offline)
            work(myId ?: refuse(SquadError.NotSignedIn))
        }
}
