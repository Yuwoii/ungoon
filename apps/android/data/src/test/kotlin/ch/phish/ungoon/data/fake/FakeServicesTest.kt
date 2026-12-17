package ch.phish.ungoon.data.fake

import ch.phish.ungoon.core.privacy.SquadCheckInPayload
import ch.phish.ungoon.core.privacy.SquadCheerPayload
import ch.phish.ungoon.core.privacy.UnlockRequestPayload
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.core.squads.SquadWeek
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.data.Fixture
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.squad.InviteLookup
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.success
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration
import java.time.ZoneId
import java.util.UUID

class FakeServicesTest {
    private var now = Fixture.now
    private val zone = ZoneId.of("Europe/Zurich")
    private val partner = FakePartnerService { now }
    private val squad = FakeSquadService(zone) { now }
    private val jo = FakeSquadService.Person(UUID.randomUUID(), "Jo", SquadRole.OWNER, now - Duration.ofDays(60))
    private val robin = FakeSquadService.Person(
        Fixture.friend, "Robin", joinedAt = now - Duration.ofDays(50), sharesAnswer = true,
    )

    @Test
    fun `pairing from the invite to the end`() = runBlocking {
        val invite = partner.createInvite().success()
        assertEquals(Outcome.Refused(PartnerError.OwnInvite), partner.lookUpInvite(invite.displayCode))
        partner.acceptMyInvite("Alex")
        val request = partner.createUnlockRequest(
            UnlockRequestPayload
                .make(ModuleSlot.SOCIAL, Level.LOCKDOWN, 15, UnlockPresetReason.TALKING_TO_SOMEONE).success(),
        ).success()
        partner.partnerLeaves()
        assertEquals(MyPartner.None, partner.myPartner().success())
        assertEquals("Alex", partner.notices().success().single().counterpartName)
        assertEquals(UnlockRequestStatus.CANCELLED, partner.unlockRequest(request.id).success().status)
    }

    @Test
    fun `somebody supports five friends at most`() = runBlocking {
        repeat(6) { partner.knownInvites["K7P2XQ9${"ABCDEF"[it]}"] = "Friend $it" }
        repeat(5) { partner.acceptInvite("K7P2XQ9${"ABCDEF"[it]}").success() }
        assertEquals(Outcome.Refused(PartnerError.PartnerCap), partner.acceptInvite("K7P2XQ9F"))
        assertEquals(Outcome.Refused(PartnerError.InvalidCode), partner.acceptInvite("K7P2XQ9A"))
    }

    @Test
    fun `a scripted error comes once`() = runBlocking {
        partner.nextError = PartnerError.Server
        assertEquals(Outcome.Refused(PartnerError.Server), partner.sendHardMoment())
        partner.sendHardMoment().success()
        assertEquals(
            Outcome.Refused(PartnerError.RateLimited(now + Duration.ofMinutes(10))), partner.sendHardMoment(),
        )
    }

    private suspend fun answer(mood: SquadWeekMood?) =
        squad.checkIn(SquadCheckInPayload.make(SquadWeek.start(now, zone), mood, now).success()).success()

    @Test
    fun `a squad shows others' answers only after mine`() = runBlocking {
        squad.squadInvites["SQUADABC"] = listOf(jo, robin)
        assertEquals(InviteLookup.Squad("Jo"), squad.lookUpInvite("squad-abc").success())
        squad.join("SQUADABC").success()
        squad.checkIn(Fixture.friend, SquadWeekMood.ROUGH)
        val before = squad.overview().success()!!
        assertEquals(SquadPhase.ACTIVE, before.phase)
        assertNull(before.members.first { it.displayName == "Robin" }.mood)
        assertEquals(false, answer(SquadWeekMood.GOOD))
        val after = squad.overview().success()!!.members.first { it.displayName == "Robin" }
        assertEquals(SquadWeekMood.ROUGH, after.mood)
        assertTrue(after.needsEncouragement)
        squad.setSharing(shareStreak = null, shareAnswer = true).success()
        assertEquals(true, answer(SquadWeekMood.GOOD))
        squad.leave().success()
        assertNull(squad.overview().success())
    }

    @Test
    fun `one cheer per day and person`() = runBlocking {
        squad.squadInvites["SQUADABC"] = listOf(jo, robin)
        squad.join("SQUADABC").success()
        val cheer = SquadCheerPayload.make(Fixture.friend, Fixture.me).success()
        squad.cheer(cheer).success()
        assertEquals(Outcome.Refused(SquadError.CheerLimit), squad.cheer(cheer))
        now += Duration.ofDays(1)
        squad.cheer(cheer).success()
        assertEquals(Outcome.Refused(SquadError.NotInSquad), squad.remove(Fixture.friend))
    }

    @Test
    fun `three open codes at most`() = runBlocking {
        squad.create().success()
        val codes = List(3) { squad.createInvite().success().code }
        assertEquals(3, codes.toSet().size)
        assertEquals(Outcome.Refused(SquadError.InviteLimit), squad.createInvite())
        assertEquals(Outcome.Refused(SquadError.AlreadyInSquad), squad.create())
    }
}
