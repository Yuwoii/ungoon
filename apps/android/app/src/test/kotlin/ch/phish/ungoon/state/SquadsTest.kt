package ch.phish.ungoon.state

import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.data.fake.FakeSquadService.Person
import ch.phish.ungoon.data.squad.SquadError
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration
import java.util.UUID

/** Ports of SquadShareStreakTests and the reminder of SquadReminderPlan (SQ-6, SQ-13, SQ-16). */
class SquadsTest {
    /** Wednesday 16 December 2026; the next Sunday is the 20th. */
    private val sunday = LocalDay(2026, 12, 20)

    private fun AppTest.others(): List<Person> =
        listOf("Kim", "Lou").map { Person(UUID.randomUUID(), it, joinedAt = clock.wall) }

    private fun inSquad(work: suspend AppTest.() -> Unit) = protectedApp(paired = false) {
        app.signIn()
        app.squads.squadInvites["ABCD2345"] = others()
        refresh()
        assertNull(core.squads.join("ABCD2345").errorOrNull)
        work()
    }

    @Test fun joiningUploadsTheStreakAndPlansTheSundays() = inSquad {
        assertEquals(true, core.squads.state.value.isIn)
        assertEquals(1, app.squads.stats.size)
        val plan = app.phone.squadReminders!!
        assertEquals(sunday, plan.days.first())
        assertEquals(18, plan.hour)
        assertEquals("Europe/Zurich", plan.zone)
        assertTrue(plan.isDiscreet)
        assertTrue(plan.clearsShown)
    }

    @Test fun anAnswerTakesThisSundayOffAndAnUnsharedMoodStaysHere() = inSquad {
        assertNull(core.squads.checkIn(SquadCheckInAnswer.ROUGH, sharesAnswer = false).errorOrNull)
        assertEquals(LocalDay(2026, 12, 27), app.phone.squadReminders!!.days.first())
        assertTrue(app.phone.squadReminders!!.clearsShown)
        assertEquals(SquadWeekMood.ROUGH, snapshot.squad?.answer?.answer?.mood)
        assertNull(app.squads.overview().valueOrNull?.me?.mood)
    }

    @Test fun onSundayEveningTheShownReminderStays() = inSquad {
        pass(Duration.ofDays(4) + Duration.ofHours(6)) // Sunday 19:00
        refresh()
        val plan = app.phone.squadReminders!!
        assertEquals(LocalDay(2026, 12, 27), plan.days.first())
        assertFalse(plan.clearsShown)
        pass(Duration.ofHours(8)) // Monday
        refresh()
        assertTrue(app.phone.squadReminders!!.clearsShown)
    }

    @Test fun offNothingIsUploadedOnItIsAtOnce() = inSquad {
        core.squads.setSharing(streak = false)
        pass(Duration.ofHours(24))
        refresh()
        assertEquals(1, app.squads.stats.size)
        core.squads.setSharing(streak = true)
        assertEquals(2, app.squads.stats.size)
    }

    @Test fun afterARestartTheSwitchIsReadFirst() = inSquad {
        core.squads.setSharing(streak = false)
        app.restart()
        pass(Duration.ofHours(24))
        refresh()
        assertEquals(1, app.squads.stats.size)
        assertEquals(false, core.squads.state.value.sharesStreak)
    }

    @Test fun removedFromOutside() = inSquad {
        app.squads.people = app.squads.people.filterNot { it.id == app.squads.myId }
        refresh()
        assertEquals(false, core.squads.state.value.isIn)
        assertTrue(core.squads.state.value.wasRemoved)
        assertTrue(app.phone.squadReminders!!.days.isEmpty())
        core.squads.removalSeen()
        refresh()
        assertFalse(core.squads.state.value.wasRemoved)
    }

    @Test fun leavingIsNotARemoval() = inSquad {
        assertNull(core.squads.leave().errorOrNull)
        assertFalse(core.squads.state.value.wasRemoved)
        assertNull(snapshot.squad)
    }

    @Test fun offlineTheSquadOfLastTimeKeepsItsReminder() = inSquad {
        app.squads.isOffline = true
        app.accounts.isOffline = true
        app.restart()
        refresh()
        assertNull(core.squads.state.value.isIn)
        assertEquals(sunday, app.phone.squadReminders!!.days.first())
        assertFalse(core.squads.state.value.wasRemoved)
    }

    @Test fun aFailedReadKeepsThePicture() = inSquad {
        app.squads.isOffline = true
        refresh()
        assertEquals(SquadError.Offline, core.squads.state.value.error)
        assertEquals(3, core.squads.state.value.overview?.members?.size)
    }
}
