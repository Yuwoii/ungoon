package ch.phish.ungoon.state

import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.data.partner.WeakeningRequestStatus
import ch.phish.ungoon.core.rules.Level
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID

/** Ports of PushRoutingTests and of the push tests in Build8Tests. */
class PushesTest {
    private val AppTest.route get() = core.presenter.state.value.route?.route

    @Test fun onlyAWordAndAnIdAreRead() {
        val id = UUID.randomUUID()
        assertEquals(PushMessage("sos", id), PushMessage.of("sos", "$id"))
        assertEquals(PushMessage("sos", null), PushMessage.of("sos", "not an id"))
        assertNull(PushMessage.of(null, "$id"))
        assertNull(PushMessage.of("x".repeat(65), null))
        assertEquals(PushDestination.HOME, PushMessage("from_a_newer_server").destination)
        assertEquals(PushDestination.SQUAD, PushMessage("squad_anything").destination)
    }

    @Test fun beforeTheFirstRunIsFinishedATapOpensNothing() = freshApp {
        app.pair()
        core.pushes.open(PushMessage("partner_paired"))
        assertNull(route)
    }

    @Test fun oneFriendGoesToTheirAlertsSeveralToTheTab() = protectedApp {
        val friend = app.befriend()
        app.restart()
        core.pushes.open(PushMessage("heartbeat_missing", UUID.randomUUID()))
        assertEquals(AppRoute.FriendAlerts(friend.id), route)
        app.befriend("Kim")
        refresh()
        core.pushes.open(PushMessage("sos"))
        assertEquals(AppRoute.PartnerTab, route)
    }

    @Test fun aRequestThatIsClosedMeanwhileLeadsHome() = protectedApp {
        app.befriend()
        core.pushes.open(PushMessage("unlock_requested", UUID.randomUUID()))
        assertEquals(AppRoute.Home, route)
    }

    @Test fun anAnsweredWeakeningLeadsToItsModule() = protectedApp {
        val porn = module(ModuleSlot.PORN)
        val open = core.modules.requests.ask(porn, porn.at(Level.COMMIT)).valueOrNull!!
        core.pushes.open(PushMessage("weakening_denied", open.id))
        assertEquals(AppRoute.ModulePage(ModuleSlot.PORN), route)
        partners.answerWeakening(open.id, WeakeningRequestStatus.APPROVED)
        core.pushes.arrived(PushMessage("weakening_approved", open.id))
        assertEquals(Level.COMMIT, module(ModuleSlot.PORN).level)
    }

    @Test fun aForgedPushOpensNothing() = protectedApp {
        val request = core.unlocks.send(ModuleSlot.PORN, 15, null).valueOrNull!!
        core.pushes.arrived(PushMessage("unlock_approved", request.id))
        core.pushes.open(PushMessage("unlock_approved", request.id))
        assertEquals("com.example.browser", blocking.blocking("com.example.browser")?.pkg)
    }

    @Test fun theSquadReminderOpensTheCheckIn() = protectedApp {
        core.pushes.open(PushMessage(PushMessage.SQUAD_REMINDER))
        assertEquals(AppRoute.Squad(opensCheckIn = true), route)
        core.pushes.open(PushMessage("squad_removed"))
        assertEquals(AppRoute.Squad(), route)
        assertTrue(core.squads.state.value.wasRemoved)
    }

    @Test fun aForgedRemovalDoesNotSayIAmOut() = protectedApp {
        core.squads.create()
        core.pushes.open(PushMessage("squad_removed"))
        assertFalse(core.squads.state.value.wasRemoved)
    }
}
