package ch.phish.ungoon.state

import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.privacy.TamperEventKind
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.fake.FakeApp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** Ports of PartnerConsentTests (PA-8, P10): no kind of module reaches a partner without a stored yes. */
class ConsentTest {
    private val sheet get() = { test: AppTest -> test.core.presenter.state.value.sheet }

    private suspend fun AppTest.add(slot: ModuleSlot) =
        core.modules.save(Module(slot, level = Level.COMMIT, targets = FakeApp.targets("com.example.more")), null)

    @Test fun aPairFromBeforeIsClosedFirstAndAskedOnce() = freshApp {
        app.pair()
        app.accounts.sharing = app.accounts.sharing.copy(view = PartnerView.PER_MODULE)
        app.seedModules()
        refresh()
        // "overall" is stored before anything with a kind is uploaded.
        assertEquals(PartnerView.OVERALL, app.accounts.partnerViews.first())
        assertEquals(AppSheet.ConsentExistingPair, sheet(this))
        core.consent.shown(AppSheet.ConsentExistingPair)
        core.consent.dismiss(AppSheet.ConsentExistingPair)
        refresh()
        assertNull(sheet(this))
        assertFalse(core.consent.showsKinds)
    }

    @Test fun yesIsStoredAndShown() = protectedApp {
        assertTrue(core.consent.showsKinds)
        assertEquals(PartnerView.PER_MODULE, app.accounts.sharing.view)
        assertNull(sheet(this))
        // Not written again at every start: a withdrawal on another phone must stay.
        val written = app.accounts.partnerViews.size
        app.restart()
        refresh()
        assertEquals(written, app.accounts.partnerViews.size)
    }

    @Test fun beforeAnInviteTheAnswerHasToBeStored() = protectedApp(paired = false) {
        app.signIn()
        refresh()
        app.accounts.isOffline = true
        assertEquals(PartnerError.Offline, core.consent.answerBeforePairing(setOf(ModuleKind.SOCIAL)).errorOrNull)
        assertFalse(core.consent.showsKinds)
        app.accounts.isOffline = false
        assertNull(core.consent.answerBeforePairing(core.consent.deviceKinds).errorOrNull)
        core.partners.invite()
        partners.acceptMyInvite("Sam")
        refresh()
        assertTrue(core.consent.showsKinds)
        assertNull(sheet(this))
    }

    @Test fun noBeforeAnInviteIsRespected() = protectedApp(paired = false) {
        app.signIn()
        refresh()
        core.consent.answerBeforePairing(null)
        core.partners.invite()
        partners.acceptMyInvite("Sam")
        refresh()
        assertFalse(core.consent.showsKinds)
        assertEquals(PartnerView.OVERALL, app.accounts.sharing.view)
        assertNull(sheet(this))
        assertEquals(1, partners.moduleStates.size)
    }

    @Test fun aNewKindIsHiddenFirstThenAskedAbout() = freshApp {
        app.pair()
        app.seedModules(app.standardModules().take(2))
        refresh()
        agree()
        add(ModuleSlot.CUSTOM_1)
        time.testScheduler.runCurrent()
        assertEquals(PartnerView.OVERALL, app.accounts.sharing.view)
        refresh()
        assertEquals(AppSheet.ConsentNewKinds(listOf(ModuleKind.CUSTOM)), sheet(this))
        core.consent.showAlso(setOf(ModuleKind.CUSTOM))
        time.testScheduler.runCurrent()
        assertNull(sheet(this))
        assertTrue(core.consent.showsKinds)
        // Another custom module is the same kind.
        add(ModuleSlot.CUSTOM_2)
        refresh()
        assertNull(sheet(this))
    }

    @Test fun aNewKindWhileOfflineBlocksButIsNotUploaded() = freshApp {
        app.pair()
        app.seedModules(app.standardModules().take(2))
        refresh()
        agree()
        val uploads = partners.moduleStates.size
        app.accounts.isOffline = true
        assertEquals(EditResult.DONE, add(ModuleSlot.CUSTOM_1))
        assertNotNull(blocking.blocking("com.example.more"))
        assertEquals(uploads, partners.moduleStates.size)
    }

    @Test fun offWhileOfflineIsTriedAgainByItself() = protectedApp {
        app.accounts.isOffline = true
        core.consent.hide()
        assertFalse(core.consent.showsKinds)
        assertTrue(core.consent.isRefusalUnsaved)
        app.accounts.isOffline = false
        pass(Duration.ofSeconds(3))
        assertFalse(core.consent.isRefusalUnsaved)
        assertEquals(PartnerView.OVERALL, app.accounts.sharing.view)
    }

    @Test fun aWithdrawalSurvivesARestartBeforeItWasStored() = protectedApp {
        app.accounts.isOffline = true
        core.consent.hide()
        app.restart()
        app.accounts.isOffline = false
        refresh()
        assertEquals(PartnerView.OVERALL, app.accounts.sharing.view)
        assertFalse(core.consent.showsKinds)
    }

    @Test fun withdrawnOnMyOtherPhoneCountsHereToo() = protectedApp {
        app.accounts.sharing = app.accounts.sharing.copy(view = PartnerView.OVERALL)
        refresh()
        assertFalse(core.consent.showsKinds)
        assertEquals(PartnerView.OVERALL, app.accounts.sharing.view)
    }

    @Test fun anAlertTheServerCannotHideYetWaits() = protectedApp {
        core.consent.hide()
        app.accounts.isOffline = true
        app.accounts.sharing = app.accounts.sharing.copy(view = PartnerView.PER_MODULE)
        app.restart()
        refresh()
        val social = module(ModuleSlot.GAMING)
        core.modules.save(social.at(Level.NUDGE), social, hasPassedGate = true)
        app.accounts.isOffline = false
        refresh()
        assertEquals(listOf(TamperEventKind.MODULE_WEAKENED), reports)
        assertTrue(snapshot.tamperQueue.isEmpty())
    }

    @Test fun getHelpGoesFirstAndTheQuestionComesBack() = freshApp {
        app.pair()
        app.seedModules()
        refresh()
        core.consent.shown(AppSheet.ConsentExistingPair)
        core.presenter.go(AppRoute.GetHelp(null))
        assertNull(sheet(this))
        core.presenter.routeDone(core.presenter.state.value.route!!)
        core.presenter.coverChanged(isOpen = true, isHelp = true)
        refresh()
        assertNull(sheet(this))
        core.presenter.coverChanged(isOpen = false)
        time.testScheduler.runCurrent()
        assertEquals(AppSheet.ConsentExistingPair, sheet(this))
    }

    @Test fun theQuestionWaitsForAnOpenSheetOfAScreen() = freshApp {
        app.pair()
        app.seedModules()
        core.presenter.hold("sheet")
        refresh()
        assertNull(sheet(this))
        core.presenter.release("sheet")
        time.testScheduler.runCurrent()
        assertEquals(AppSheet.ConsentExistingPair, sheet(this))
    }

    @Test fun anotherPartnerIsAskedAboutAnew() = protectedApp {
        core.partners.unpair()
        assertFalse(core.consent.showsKinds)
        app.pair("Kim")
        partners.partner = ch.phish.ungoon.data.partner.MyPartner.Paired("Kim", clock.wall, isMutual = false)
        refresh()
        assertFalse(core.consent.showsKinds)
        assertEquals(AppSheet.ConsentExistingPair, sheet(this))
    }
}
