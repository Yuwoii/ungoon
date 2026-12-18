package ch.phish.ungoon.state

import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.data.state.FirstRunIntent
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.fake.FakePhone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration
import kotlin.io.path.deleteExisting
import kotlin.io.path.createDirectory
import kotlin.io.path.readText
import kotlin.io.path.writeText

/** Ports of CheckInReminderTests, parts of AppModelTests and LocalStatePersistenceTests; and the order of work. */
class LifecycleTest {
    @Test fun aProcessWithoutTheAppBlocksFromTheStoredStateWithoutTheServer() = protectedApp {
        app.restart()
        blocking.losePlan()
        app.accounts.calls.clear()
        core.lifecycle.prepare()
        assertEquals(4, blocking.plan.modules.size)
        assertTrue(app.accounts.calls.isEmpty())
        // Repaired in silence: nothing was missing while somebody looked.
        assertNull(snapshot.repairNotice)
    }

    @Test fun theBlockingIsCheckedBeforeAnyCallToTheServer() = freshApp {
        app.pair()
        app.seedModules()
        app.accounts.isOffline = true
        partners.isOffline = true
        refresh()
        assertEquals(4, blocking.plan.modules.size)
        assertNotNull(core.access.state.value.lastCheck)
    }

    @Test fun stateThatCannotBeReadChangesNothing() = protectedApp {
        val text = app.stateFile.readText()
        app.restart()
        // A folder in its place: there, but not readable.
        app.stateFile.deleteExisting()
        app.stateFile.createDirectory()
        val plan = blocking.plan
        refresh()
        assertTrue(core.stored.value is StoredState.Unreadable)
        assertEquals(plan, blocking.plan)
        assertEquals(EditResult.NOT_SAVED, core.modules.save(app.standardModules()[0].at(Level.COMMIT), null))
        app.stateFile.deleteExisting()
        app.stateFile.writeText(text)
        refresh()
        assertEquals(4, snapshot.modules.size)
    }

    @Test fun lostSettingsKeepTheOldPlanUntilThePersonKnows() = protectedApp {
        app.restart()
        app.stateFile.writeText("damaged")
        refresh()
        assertTrue(snapshot.lostEarlierState)
        assertTrue(snapshot.modules.isEmpty())
        assertEquals(4, blocking.plan.modules.size)
        assertTrue(core.lifecycle.confirmLossShown())
        assertTrue(blocking.plan.modules.isEmpty())
        assertFalse(snapshot.lostEarlierState)
    }

    @Test fun everythingSurvivesARestart() = protectedApp {
        core.journal.setWhy("For the flat.")
        core.journal.setModuleWhy(ModuleSlot.GAMBLING, "A week of rent.")
        val before = snapshot
        app.restart()
        core.device.load()
        assertEquals(before, snapshot)
    }

    @Test fun finishingTheFirstRunIsStored() = freshApp {
        refresh()
        assertFalse(snapshot.onboardingComplete)
        assertTrue(core.lifecycle.finishOnboarding(FirstRunIntent.entries.first()))
        app.restart()
        core.device.load()
        assertTrue(snapshot.onboardingComplete)
    }

    // Check-ins

    @Test fun anAcceptedCheckInPlansTheNextOneAndTheReminders() = protectedApp {
        assertEquals(true, app.phone.wantsCheckIns)
        assertEquals(listOf(Duration.ofHours(24), Duration.ofHours(30)), app.phone.checkInReminders)
        val sent = partners.heartbeats.size
        pass(Duration.ofHours(9))
        partners.isOffline = true
        refresh()
        assertEquals(sent, partners.heartbeats.size)
        // Still counted from the last one that arrived.
        assertEquals(listOf(Duration.ofHours(15), Duration.ofHours(21)), app.phone.checkInReminders)
        partners.isOffline = false
        refresh()
        assertEquals(sent + 1, partners.heartbeats.size)
        assertEquals(listOf(Duration.ofHours(24), Duration.ofHours(30)), app.phone.checkInReminders)
    }

    @Test fun withoutPermissionThereIsNoReminderButACheckIn() = freshApp(phone = FakePhone(NotificationPermission.DENIED)) {
        app.pair()
        app.seedModules()
        refresh()
        assertTrue(app.phone.checkInReminders.isEmpty())
        assertEquals(1, partners.heartbeats.size)
        assertEquals(true, app.phone.wantsCheckIns)
        app.phone.permission = NotificationPermission.ALLOWED
        core.notifications.permissionMayHaveChanged()
        assertEquals(2, app.phone.checkInReminders.size)
    }

    @Test fun withoutAModuleThereIsNoReminder() = freshApp {
        app.pair()
        app.seedModules(app.standardModules().take(1).map { it.copy(isEnabled = false) })
        refresh()
        assertTrue(app.phone.checkInReminders.isEmpty())
    }

    @Test fun whoOnlySupportsAFriendSendsNoCheckIn() = protectedApp(paired = false) {
        app.befriend()
        refresh()
        assertTrue(partners.heartbeats.isEmpty())
        assertEquals(false, app.phone.wantsCheckIns)
    }

    @Test fun aColdBackgroundRunLoadsThePartnerAndReportsTheStoredCounts() = protectedApp {
        app.restart()
        pass(Duration.ofHours(9))
        val sent = partners.heartbeats.size
        core.lifecycle.checkInFromBackground()
        val last = partners.heartbeats.last()
        assertEquals(sent + 1, partners.heartbeats.size)
        assertEquals(4, last.shieldsExpectedCount)
        assertEquals(4, last.shieldsAppliedCount)
        assertNull(core.presenter.state.value.sheet)
    }

    @Test fun stateThatCannotBeReadStillChecksInFromTheSmallFile() = protectedApp {
        val device = snapshot.deviceId
        app.restart()
        app.stateFile.deleteExisting()
        app.stateFile.createDirectory()
        pass(Duration.ofHours(9))
        core.lifecycle.checkInFromBackground()
        assertEquals(device, partners.heartbeats.last().deviceId)
        assertEquals(2, partners.heartbeats.last().enabledLockdownCount)
    }

    // Notifications, O7

    @Test fun eachReasonIsExplainedOnceAndOnlyWhileAndroidWouldAsk() =
        freshApp(phone = FakePhone(NotificationPermission.NOT_ASKED)) {
            refresh()
            core.notifications.offerPrePrompt(PrePromptTrigger.PAIRING)
            val sheet = AppSheet.PrePrompt(PrePromptTrigger.PAIRING)
            assertEquals(sheet, core.presenter.state.value.sheet)
            core.presenter.close(sheet)
            core.notifications.offerPrePrompt(PrePromptTrigger.PAIRING)
            assertNull(core.presenter.state.value.sheet)
            app.phone.permission = NotificationPermission.DENIED
            core.notifications.permissionMayHaveChanged()
            core.notifications.offerPrePrompt(PrePromptTrigger.SQUAD)
            assertNull(core.presenter.state.value.sheet)
        }

    @Test fun anExplanationWaitsUntilTheSheetHasClosed() =
        freshApp(phone = FakePhone(NotificationPermission.NOT_ASKED)) {
            refresh()
            core.presenter.hold("invite")
            core.notifications.offerPrePrompt(PrePromptTrigger.PAIRING)
            assertNull(core.presenter.state.value.sheet)
            core.presenter.release("invite")
            time.testScheduler.runCurrent()
            assertEquals(AppSheet.PrePrompt(PrePromptTrigger.PAIRING), core.presenter.state.value.sheet)
        }

    @Test fun theDiscreetSwitchReachesTheServerOnceOnline() = protectedApp {
        assertEquals(snapshot.discreetNotifications, app.accounts.discreetNotifications)
        app.accounts.isOffline = true
        core.notifications.setDiscreet(false)
        assertFalse(snapshot.discreetNotifications)
        app.accounts.isOffline = false
        refresh()
        assertEquals(false, app.accounts.discreetNotifications)
    }

    @Test fun signedOutTheDiscreetSwitchStaysHere() = protectedApp(paired = false) {
        core.notifications.setDiscreet(false)
        assertNull(app.accounts.discreetNotifications)
    }

    // Account

    @Test fun signingInLoadsEverythingAndOpensNothingToThePartner() = protectedApp(paired = false) {
        app.pair()
        app.accounts.account = null
        assertNull(core.accounts.signInWithGoogle("token", "nonce").errorOrNull)
        assertEquals("Sam", core.people.value.partnerName)
        assertEquals(PartnerView.OVERALL, app.accounts.sharing.view)
        assertNotNull(app.accounts.discreetNotifications)
    }

    @Test fun signingOutForgetsPeopleAndLoosensNothing() = protectedApp {
        core.unlocks.send(ModuleSlot.PORN, 15, null)
        val modules = snapshot.modules
        assertTrue(core.accounts.signOut())
        assertFalse(core.people.value.isSignedIn)
        assertEquals(modules, snapshot.modules)
        assertNotNull(blocking.blocking("com.example.browser"))
        assertTrue(snapshot.weakeningRequests.isEmpty() && snapshot.tamperQueue.isEmpty())
        assertEquals(false, app.phone.wantsCheckIns)
    }

    @Test fun deletingTheAccountErasesTheNotesToo() = protectedApp {
        core.journal.setWhy("private")
        val media = java.util.UUID.randomUUID()
        app.whyMedia.files += media
        assertNotNull(core.accounts.delete())
        assertTrue(snapshot.journal.whyNote.isEmpty())
        assertTrue(app.whyMedia.files.isEmpty())
        assertEquals(4, snapshot.modules.size)
    }

    @Test fun offlineNothingIsDeleted() = protectedApp {
        core.journal.setWhy("private")
        app.accounts.isOffline = true
        assertNotNull(core.accounts.delete().errorOrNull)
        assertEquals("private", snapshot.journal.whyNote)
        assertTrue(core.people.value.isSignedIn)
    }

    @Test fun thePreviewGraphIsReadyAtOnce() {
        val app = FakeApp.standard()
        assertEquals("Sam", app.core.people.value.partnerName)
        assertEquals(4, (app.core.stored.value as StoredState.Ready).snapshot.modules.size)
    }

    @Test fun unpairingDuringACheckInStaysUnpaired() = protectedApp {
        pass(Duration.ofHours(9))
        partners.duringHeartbeat = { core.partners.unpair() }
        refresh()
        assertFalse(core.people.value.hasPartner)
        assertTrue(app.phone.checkInReminders.isEmpty())
        assertEquals(false, core.services.contexts.load()?.hasPartner)
        assertEquals(false, app.phone.wantsCheckIns)
    }

    @Test fun signingOutDuringARefreshStaysSignedOut() = protectedApp {
        app.accounts.duringCurrentAccount = { core.accounts.signOut() }
        refresh()
        assertFalse(core.people.value.isSignedIn)
        assertTrue(core.people.value.isKnown)
    }

    @Test fun deletingTheAccountDuringARefreshStaysDeleted() = protectedApp {
        app.accounts.duringCurrentAccount = { core.accounts.delete() }
        refresh()
        assertFalse(core.people.value.isSignedIn)
    }

    @Test fun aShownReminderGoesOnlyWhenACheckInArrived() = protectedApp {
        pass(Duration.ofHours(25))
        app.phone.isCheckInReminderShown = true
        partners.isOffline = true
        refresh()
        assertTrue(app.phone.isCheckInReminderShown)
        partners.isOffline = false
        refresh()
        assertFalse(app.phone.isCheckInReminderShown)
        app.phone.isCheckInReminderShown = true
        core.partners.unpair()
        assertFalse(app.phone.isCheckInReminderShown)
    }
}
