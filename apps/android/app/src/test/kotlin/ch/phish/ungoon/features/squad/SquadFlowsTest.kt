package ch.phish.ungoon.features.squad

import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.data.fake.FakeSquadService.Person
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.state.AppTest
import ch.phish.ungoon.state.protectedApp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID

/** The squad screens' state machines on the real app core and the fake server (K2 … K6, P4-Squad). */
class SquadFlowsTest {
    private val kim = UUID.randomUUID()
    private val lou = UUID.randomUUID()

    private fun AppTest.others() =
        listOf(Person(kim, "Kim", joinedAt = clock.wall), Person(lou, "Lou", joinedAt = clock.wall))

    private val AppTest.session get() = SquadSession.of(core)

    /** Joined Kim's squad of three: active. */
    private fun inSquad(work: suspend AppTest.() -> Unit) = protectedApp(paired = false) {
        app.signIn()
        app.squads.squadInvites["ABCD2345"] = others()
        refresh()
        assertNull(session.join("ABCD2345"))
        work()
    }

    @Test fun startingMakesAFormingSquadAndClosesTheScreen() = protectedApp(paired = false) {
        app.signIn()
        refresh()
        val flow = StartFlow(session)
        flow.start()
        assertEquals(StartFlow.Phase.Done, flow.phase)
        val phase = homePhase(core.squads.state.value, isLoading = false) as HomePhase.InSquad
        assertFalse(phase.isActive)
        assertEquals(2, phase.overview.membersNeeded)
    }

    @Test fun startingOfflineSaysWhy() = protectedApp(paired = false) {
        app.signIn()
        refresh()
        app.squads.isOffline = true
        val flow = StartFlow(session)
        flow.start()
        assertEquals(StartFlow.Phase.Failed(SquadError.Offline), flow.phase)
    }

    @Test fun joinLooksUpFirstAndKnowsPartnerCodes() = protectedApp(paired = false) {
        app.signIn()
        app.squads.squadInvites["ABCD2345"] = others()
        refresh()
        val partner = JoinFlow(core, session)
        partner.input("Here: K7P2-XQ9M thanks")
        assertEquals("K7P2-XQ9M", partner.code)
        partner.continueTapped()
        assertEquals(JoinFlow.Phase.PartnerCode("Alex"), partner.phase)

        val flow = JoinFlow(core, session)
        flow.input("ZZZZ2222")
        flow.continueTapped()
        assertEquals(JoinFlow.Phase.Failed(SquadError.InvalidCode), flow.phase)

        flow.input("abcd-2345")
        assertTrue(flow.canContinue)
        flow.continueTapped()
        assertEquals(JoinFlow.Phase.Confirm("Kim"), flow.phase)
        flow.join()
        assertEquals(JoinFlow.Phase.Done, flow.phase)
        assertEquals(true, core.squads.state.value.isIn)
    }

    @Test fun inASquadJoinStopsWithoutAsking() = inSquad {
        val calls = app.squads.calls.size
        val flow = JoinFlow(core, session, code = "K7P2-XQ9M")
        flow.continueTapped()
        assertEquals(JoinFlow.Phase.InSquad, flow.phase)
        assertEquals(calls, app.squads.calls.size)
    }

    @Test fun theInviteOfThisProcessIsShownAgainUntilSomeoneJoins() = inSquad {
        val first = InviteFlow(core, session).apply { appear() }.phase as InviteFlow.Phase.Ready
        val again = InviteFlow(core, session).apply { appear() }.phase as InviteFlow.Phase.Ready
        assertEquals(first.invite, again.invite)
        assertEquals(1, app.squads.calls.count { it == "invite" })

        app.squads.people += Person(UUID.randomUUID(), "Noa", joinedAt = clock.wall)
        val after = InviteFlow(core, session).apply { appear() }.phase as InviteFlow.Phase.Ready
        assertTrue(after.invite != first.invite)
    }

    @Test fun theFourthOpenCodeIsRefused() = inSquad {
        val flow = InviteFlow(core, session)
        repeat(3) { flow.create() }
        flow.create()
        assertEquals(InviteFlow.Phase.Limit, flow.phase)
    }

    @Test fun anUnsharedAnswerReadsTheSwitchFirstAndOffersSharingOnce() = inSquad {
        val flow = CheckInFlow(core, session)
        flow.choose(SquadCheckInAnswer.ROUGH)
        flow.save()
        assertEquals(CheckInFlow.Phase.Done(SquadCheckInAnswer.ROUGH, offersShare = true), flow.phase)
        val calls = app.squads.calls
        assertTrue(calls.indexOf("set_sharing") < calls.lastIndexOf("checkin"))
        assertEquals(SquadCheckInAnswer.ROUGH, session.answerThisWeek)
        // Kim does not see a mood that was not shared.
        app.squads.myId = kim
        app.squads.checkIn(kim, null)
        assertNull(app.squads.overview().valueOrNull!!.members.first { it.displayName == "Sam" }.mood)
        app.squads.myId = ch.phish.ungoon.data.fake.FakeAccountService.myId

        // Shown, not yet answered: K4 closed without "Yes" counts as seen.
        flow.offerSeen()
        val second = CheckInFlow(core, session).apply { choose(SquadCheckInAnswer.GOOD) }
        second.save()
        assertEquals(CheckInFlow.Phase.Done(SquadCheckInAnswer.GOOD, offersShare = false), second.phase)
    }

    @Test fun yesSharesThisWeeksAnswerAgainWithItsMood() = inSquad {
        val flow = CheckInFlow(core, session).apply { choose(SquadCheckInAnswer.ROUGH) }
        flow.save()
        flow.acceptShare()
        assertEquals(CheckInFlow.Phase.Finished, flow.phase)
        assertEquals(true, session.sharing.value?.shareAnswer)
        app.squads.myId = kim
        app.squads.checkIn(kim, null)
        val me = app.squads.overview().valueOrNull!!.members.first { it.displayName == "Sam" }
        assertEquals(SquadWeekMood.ROUGH, me.mood)
        assertTrue(me.needsEncouragement)
    }

    @Test fun withoutTheSwitchNothingIsSent() = inSquad {
        app.squads.isOffline = true
        val flow = CheckInFlow(core, session).apply { choose(SquadCheckInAnswer.GOOD) }
        flow.save()
        assertEquals(CheckInFlow.Phase.Failed(SquadCheckInAnswer.GOOD, SquadError.Offline), flow.phase)
        assertFalse("checkin" in app.squads.calls)
    }

    @Test fun oneCheerPerMemberAndDayIsRefusedHereFirst() = inSquad {
        val member = core.squads.state.value.overview!!.members.first { it.id == kim }
        val flow = MemberFlow(core, session, member, core.squads.state.value.overview)
        assertTrue(flow.canCheer)
        flow.cheer()
        assertEquals(MemberFlow.Notice.CheerSent, flow.notice)
        val again = MemberFlow(core, session, member, core.squads.state.value.overview)
        assertEquals(MemberFlow.Notice.CheerLimit, again.notice)
        assertFalse(again.canCheer)
        assertEquals(1, app.squads.calls.count { it == "cheer" })
    }

    @Test fun aMemberCannotRemoveAndABlockOffersLeaving() = inSquad {
        val overview = core.squads.state.value.overview
        val member = overview!!.members.first { it.id == lou }
        val flow = MemberFlow(core, session, member, overview)
        assertFalse(flow.canRemove)
        flow.askBlock()
        flow.confirmBlock()
        assertEquals(MemberFlow.Phase.Blocked, flow.phase)
        assertTrue(lou in app.squads.blocked)
        flow.askLeave()
        assertEquals(MemberFlow.Phase.ConfirmLeave, flow.phase)
        flow.leave()
        assertEquals(MemberFlow.Phase.Closed, flow.phase)
        assertEquals(HomePhase.None, homePhase(core.squads.state.value, isLoading = false))
    }

    @Test fun theOwnerRemovesAndHandsOverWhenLeaving() = protectedApp(paired = false) {
        app.signIn()
        refresh()
        assertNull(session.create())
        app.squads.people += others()
        core.squads.refresh()
        val overview = core.squads.state.value.overview!!
        assertEquals(LeaveOutcome.Handover("Kim"), leaveOutcome(overview))
        val flow = MemberFlow(core, session, overview.members.first { it.id == lou }, overview)
        assertTrue(flow.canRemove)
        flow.askRemove()
        flow.confirmRemove()
        assertEquals(MemberFlow.Phase.Closed, flow.phase)
        assertEquals(2, core.squads.state.value.overview!!.memberCount)

        val settings = SettingsFlow(session)
        settings.askLeave()
        settings.leave()
        assertEquals(SettingsFlow.Phase.Left, settings.phase)
        assertEquals(false, core.squads.state.value.isIn)
        assertNull(session.sharing.value)
    }

    @Test fun settingsReadTheSwitchesAndSayWhenOffline() = inSquad {
        val flow = SettingsFlow(session)
        flow.appear()
        assertEquals(true, session.sharing.value?.shareStreak)
        assertEquals(false, session.sharing.value?.shareAnswer)
        app.squads.isOffline = true
        flow.setAnswer(true)
        assertEquals(SquadError.Offline, flow.error)
        assertEquals(false, session.sharing.value?.shareAnswer)
    }

    @Test fun theShareOfferIsMarkedOnlyWhenAnsweredOrClosed() = inSquad {
        val flow = CheckInFlow(core, session).apply { choose(SquadCheckInAnswer.MIXED) }
        flow.save()
        assertEquals(CheckInFlow.Phase.Done(SquadCheckInAnswer.MIXED, offersShare = true), flow.phase)
        // A screen re-created by the system before an answer still has its offer.
        assertTrue(core.device.snapshot?.squad?.shareOfferShown != true)
        assertTrue(flow.isOfferPending)
        flow.offerSeen()
        assertEquals(true, core.device.snapshot?.squad?.shareOfferShown)
        assertFalse(flow.isOfferPending)
    }

    @Test fun yesMarksTheOfferAsShown() = inSquad {
        val flow = CheckInFlow(core, session).apply { choose(SquadCheckInAnswer.GOOD) }
        flow.save()
        flow.acceptShare()
        assertEquals(true, core.device.snapshot?.squad?.shareOfferShown)
    }

    @Test fun aSecondAppearOfTheSameInviteFlowMakesNoSecondCode() = inSquad {
        val flow = InviteFlow(core, session)
        flow.appear()
        flow.create()
        val made = app.squads.calls.count { it == "invite" }
        // Rotation re-runs the screen's appear on the retained flow.
        flow.appear()
        assertEquals(made, app.squads.calls.count { it == "invite" })
    }
}
