package ch.phish.ungoon.state

import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.fake.FakeApp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** Ports of UnpairTests, UnpairLeftoverTests, StreakUploadTests and of the offline rule of CheckInReminderTests. */
class PartnersTest {
    @Test fun offlineIsNotTheSameAsNoPartner() = protectedApp {
        partners.isOffline = true
        app.accounts.isOffline = true
        app.restart()
        refresh()
        assertFalse(core.people.value.isKnown)
        assertNull(core.people.value.isPaired)
        assertNotNull(core.people.value.syncError)
        // Still wanted: there was one the last time.
        assertEquals(true, app.phone.wantsCheckIns)
        assertTrue(app.phone.checkInReminders.isNotEmpty())
    }

    @Test fun offlineLaterKeepsThePictureOfBefore() = protectedApp {
        partners.isOffline = true
        refresh()
        assertEquals("Sam", core.people.value.partnerName)
        assertFalse(core.people.value.isKnown)
        assertEquals(PartnerError.Offline, core.people.value.syncError)
    }

    @Test fun unpairingIsImmediateAndLoosensNothing() = protectedApp {
        val before = snapshot.modules
        assertEquals(listOf(ModuleSlot.PORN), core.partners.lockdownLeftByUnpair)
        assertNull(core.partners.unpair().errorOrNull)
        assertEquals(before, snapshot.modules)
        assertNotNull(blocking.blocking("com.example.browser"))
        assertFalse(core.people.value.hasPartner)
        assertEquals(false, app.phone.wantsCheckIns)
        assertTrue(app.phone.checkInReminders.isEmpty())
    }

    @Test fun aFailedUnpairChangesNothing() = protectedApp {
        val porn = module(ModuleSlot.PORN)
        core.modules.requests.ask(porn, porn.at(Level.COMMIT))
        partners.isOffline = true
        assertEquals(PartnerError.Offline, core.partners.unpair().errorOrNull)
        assertTrue(core.people.value.hasPartner)
        assertEquals(1, snapshot.weakeningRequests.size)
    }

    @Test fun unpairingDropsOnlyTheWaitingChangesThatCouldNeverApply() = protectedApp {
        // Stays at Lockdown without a lock period: impossible alone. Lowering the level is possible alone.
        core.modules.startWaiting(module(ModuleSlot.PORN).copy(targets = FakeApp.targets("com.example.other")))
        assertEquals(listOf(ModuleSlot.PORN), core.partners.waitingCancelledByUnpair)
        core.partners.unpair()
        assertTrue(snapshot.pending.bySlot.isEmpty())
        core.modules.startWaiting(module(ModuleSlot.PORN).at(Level.COMMIT))
        pass(Duration.ofHours(25))
        refresh()
        assertEquals(Level.COMMIT, module(ModuleSlot.PORN).level)
    }

    @Test fun thePartnerLeftMeanwhile() = protectedApp {
        val porn = module(ModuleSlot.PORN)
        core.modules.requests.ask(porn, porn.at(Level.COMMIT))
        partners.partnerLeaves()
        refresh()
        assertTrue(snapshot.weakeningRequests.isEmpty())
        assertFalse(core.people.value.hasPartner)
        assertEquals(false, app.phone.wantsCheckIns)
    }

    @Test fun inviteThenAFriendAccepts() = protectedApp(paired = false) {
        app.signIn()
        refresh()
        assertNull(core.consent.answerBeforePairing(core.consent.deviceKinds).errorOrNull)
        val invite = core.partners.invite().valueOrNull!!
        assertEquals(MyPartner.InviteOpen(invite), core.people.value.partner)
        assertTrue(partners.moduleStates.isEmpty())
        partners.acceptMyInvite("Sam")
        refresh()
        assertEquals("Sam", core.people.value.partnerName)
        assertEquals(1, partners.moduleStates.size)
        assertEquals(1, partners.streakCounts.size)
        assertNotNull(snapshot.deviceId)
        assertTrue(partners.heartbeats.isNotEmpty())
    }

    @Test fun lookingUpACodeGivesTheInviterAndChangesNothing() = protectedApp(paired = false) {
        app.signIn()
        refresh()
        val before = core.people.value
        assertEquals("Alex", core.partners.lookUp("K7P2XQ9M").valueOrNull)
        assertEquals(PartnerError.InvalidCode, core.partners.lookUp("AAAAAAAA").errorOrNull)
        assertEquals(before, core.people.value)
        assertTrue("the code can still be accepted", "K7P2XQ9M" in partners.knownInvites)
    }

    @Test fun withoutAPartnerNothingIsUploaded() = protectedApp(paired = false) {
        val social = module(ModuleSlot.SOCIAL)
        core.modules.save(social.at(Level.COMMIT), social)
        assertTrue(partners.moduleStates.isEmpty() && partners.streakCounts.isEmpty())
    }

    @Test fun aDayThatEndedUploadsTheStreaks() = protectedApp {
        val before = partners.streakCounts.size
        pass(Duration.ofHours(24))
        refresh()
        assertEquals(before + 1, partners.streakCounts.size)
        assertTrue(core.device.snapshot!!.streakDays.isNotEmpty())
    }

    @Test fun pairingAgainUploadsEverythingAgain() = protectedApp {
        val states = partners.moduleStates.size
        core.partners.unpair()
        app.pair("Kim")
        refresh()
        agree()
        assertTrue(partners.moduleStates.size > states)
    }

    @Test fun iStopSupportingAFriend() = protectedApp {
        val friend = app.befriend()
        refresh()
        assertEquals(1, core.people.value.friends.size)
        assertNull(core.partners.stopSupporting(friend.id).errorOrNull)
        assertTrue(core.people.value.friends.isEmpty())
    }
}
