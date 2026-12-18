package ch.phish.ungoon.state

import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.notes.WhyMediaKind
import ch.phish.ungoon.core.notes.WhyMediaRef
import ch.phish.ungoon.core.notes.WhyMediaScope
import ch.phish.ungoon.core.privacy.TamperEventKind
import ch.phish.ungoon.core.rules.ChangeGate
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.state.CommitReason
import ch.phish.ungoon.fake.FakeApp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** Ports of AppModelTests (self-check, 24 h), WeakeningGateRegressionTests, parts of Build8Tests and InFlightStoreTests. */
class ModulesTest {
    @Test fun openingTheAppAppliesAndChecksEveryModule() = protectedApp {
        assertEquals(snapshot.modules.map { it.id }.toSet(), blocking.plan.modules.map { it.slot }.toSet())
        snapshot.modules.forEach { assertEquals(it.id.name, ProtectionStatus.PROTECTED, core.access.protection(it)) }
    }

    @Test fun aBlockThatVanishedIsRepairedAndSaidOnce() = protectedApp {
        blocking.losePlan()
        refresh()
        assertNotNull(snapshot.repairNotice)
        assertEquals(1, core.access.repairsThisMonth())
        assertEquals(4, blocking.plan.modules.size)
        refresh()
        assertEquals(1, core.access.repairsThisMonth())
        core.access.dismissRepairNotice()
        assertNull(snapshot.repairNotice)
    }

    @Test fun strongerAppliesAtOnceAndIsNotReported() = protectedApp {
        val before = module(ModuleSlot.SOCIAL)
        val after = before.at(Level.COMMIT)
        assertEquals(ChangeGate.ApplyNow, core.modules.gate(after))
        assertEquals(EditResult.DONE, core.modules.save(after, before))
        assertEquals(Level.COMMIT, module(ModuleSlot.SOCIAL).level)
        assertTrue(reports.isEmpty())
    }

    @Test fun weakerNeedsItsGateAndIsReported() = protectedApp {
        val before = module(ModuleSlot.GAMING)
        val after = before.at(Level.NUDGE)
        assertTrue(core.modules.gate(after) is ChangeGate.CommitWait)
        assertEquals(EditResult.REFUSED, core.modules.save(after, before))
        assertEquals(EditResult.DONE, core.modules.save(after, before, hasPassedGate = true))
        assertEquals(listOf(TamperEventKind.MODULE_WEAKENED), reports)
        assertEquals(WeakeningReason.LOWER_LEVEL, partners.tamperEvents.last().weakenChange)
    }

    @Test fun lockdownIsNeverLoweredByAPassedGate() = protectedApp {
        val before = module(ModuleSlot.PORN)
        assertTrue(core.modules.gate(before.at(Level.COMMIT)) is ChangeGate.PartnerApprovalOrDelay)
        assertEquals(EditResult.REFUSED, core.modules.save(before.at(Level.COMMIT), before, hasPassedGate = true))
        assertEquals(EditResult.REFUSED, core.modules.delete(ModuleSlot.PORN, hasPassedGate = true))
        // Gambling has a lock period: not even 24 h help.
        val locked = module(ModuleSlot.GAMBLING)
        assertTrue(core.modules.gate(locked.at(Level.NUDGE)) is ChangeGate.Rejected)
    }

    @Test fun anEditOfAnOldScreenIsRefused() = protectedApp {
        val shown = module(ModuleSlot.SOCIAL)
        core.modules.save(shown.at(Level.COMMIT), shown)
        assertEquals(EditResult.REFUSED, core.modules.save(shown.at(Level.LOCKDOWN), shown))
        assertEquals(Level.COMMIT, module(ModuleSlot.SOCIAL).level)
    }

    @Test fun addingAppsIsNoWeakeningRemovingThemIs() = protectedApp {
        val before = module(ModuleSlot.SOCIAL)
        val more = before.copy(targets = FakeApp.targets("com.example.photos", "com.example.chat", "com.example.more"))
        core.modules.save(more, before)
        assertTrue(reports.isEmpty())
        val fewer = more.copy(targets = FakeApp.targets("com.example.photos"))
        assertTrue(core.modules.gate(fewer) is ChangeGate.NudgePause)
        core.modules.save(fewer, more, hasPassedGate = true)
        assertEquals(WeakeningReason.REMOVE_TARGETS, partners.tamperEvents.single().weakenChange)
    }

    @Test fun aWaitingChangeAppliesAfter24Hours() = protectedApp {
        assertNotNull(core.modules.startWaiting(module(ModuleSlot.PORN).at(Level.COMMIT)))
        assertEquals(listOf(TamperEventKind.WEAKENING_STARTED), reports)
        assertEquals(ProtectionStatus.CHANGE_PENDING, core.access.protection(module(ModuleSlot.PORN)))
        pass(Duration.ofHours(23))
        refresh()
        assertEquals(Level.LOCKDOWN, module(ModuleSlot.PORN).level)
        pass(Duration.ofHours(2))
        refresh()
        assertEquals(Level.COMMIT, module(ModuleSlot.PORN).level)
        assertNotNull(core.modules.matured.value.applied[ModuleSlot.PORN])
        assertEquals(TamperEventKind.MODULE_WEAKENED, reports.last())
        core.modules.maturedSeen(ModuleSlot.PORN)
        assertTrue(core.modules.matured.value.applied.isEmpty())
    }

    /** Signing out must not turn a weakening into a silent one: sign out, change Lockdown, 24 h, sign in. */
    @Test fun aChangeMadeWhileSignedOutReachesThePartnerAfterTheNextSignIn() = protectedApp {
        assertTrue(core.accounts.signOut())
        assertNotNull(core.modules.startWaiting(module(ModuleSlot.PORN).at(Level.COMMIT)))
        pass(Duration.ofHours(25))
        refresh()
        assertEquals(Level.COMMIT, module(ModuleSlot.PORN).level)
        assertTrue(reports.isEmpty())
        assertNull(core.accounts.signInWithGoogle("token", "nonce").errorOrNull)
        agree()
        refresh()
        assertEquals(listOf(TamperEventKind.WEAKENING_STARTED, TamperEventKind.MODULE_WEAKENED), reports)
        assertFalse(snapshot.keepsReportsSignedOut)
    }

    @Test fun withoutAPartnerAfterSigningInTheKeptReportsGo() = protectedApp {
        assertTrue(core.accounts.signOut())
        core.modules.startWaiting(module(ModuleSlot.PORN).at(Level.COMMIT))
        assertEquals(1, snapshot.tamperQueue.size)
        partners.partner = MyPartner.None
        assertNull(core.accounts.signInWithGoogle("token", "nonce").errorOrNull)
        refresh()
        assertTrue(snapshot.tamperQueue.isEmpty())
        assertTrue(reports.isEmpty())
        assertFalse(snapshot.keepsReportsSignedOut)
    }

    @Test fun settingThePhoneClockForwardDoesNotShortenTheWait() = protectedApp {
        core.modules.startWaiting(module(ModuleSlot.PORN).at(Level.COMMIT))
        clock.wall += Duration.ofDays(3)
        refresh()
        assertEquals(Level.LOCKDOWN, module(ModuleSlot.PORN).level)
    }

    @Test fun cancellingIsImmediateAndReported() = protectedApp {
        core.modules.startWaiting(module(ModuleSlot.PORN).at(Level.NUDGE))
        assertEquals(EditResult.DONE, core.modules.cancelWaiting(ModuleSlot.PORN))
        assertTrue(snapshot.pending.bySlot.isEmpty())
        assertEquals(TamperEventKind.WEAKENING_CANCELLED, reports.last())
    }

    @Test fun lockdownWithoutAPartnerNeedsALockPeriod() = protectedApp(paired = false) {
        val porn = module(ModuleSlot.PORN)
        assertEquals(
            ChangeGate.Rejected(RuleError.LockdownWithoutPartnerNeedsLockPeriod),
            core.modules.gate(module(ModuleSlot.SOCIAL).at(Level.LOCKDOWN)),
        )
        assertTrue(core.modules.gate(porn.at(Level.COMMIT)) is ChangeGate.DelayOnly)
    }

    @Test fun whileItIsUnknownWhetherThereIsAPartnerAMaturedChangeWaits() = protectedApp {
        // Stays at Lockdown without a lock period: only valid with a partner.
        val porn = module(ModuleSlot.PORN)
        core.modules.startWaiting(porn.copy(targets = FakeApp.targets("com.example.other")))
        partners.isOffline = true
        app.accounts.isOffline = true
        app.restart()
        pass(Duration.ofHours(25))
        refresh()
        assertNotNull(snapshot.pending.bySlot[ModuleSlot.PORN])
        partners.isOffline = false
        refresh()
        assertNull(snapshot.pending.bySlot[ModuleSlot.PORN])
        assertEquals(setOf("com.example.other"), module(ModuleSlot.PORN).targets.packages)
    }

    @Test fun nothingChangesWhenTheEngineCannotSave() = protectedApp {
        val before = module(ModuleSlot.SOCIAL)
        blocking.isDiskFull = true
        assertEquals(EditResult.NOT_SAVED, core.modules.save(before.at(Level.COMMIT), before))
        assertEquals(before, module(ModuleSlot.SOCIAL))
    }

    @Test fun deletingTakesTheNotesOfTheModuleAlong() = protectedApp {
        core.journal.setModuleWhy(ModuleSlot.SOCIAL, "note")
        core.journal.setModuleWhy(ModuleSlot.GAMING, "stays")
        assertEquals(EditResult.REFUSED, core.modules.delete(ModuleSlot.SOCIAL, hasPassedGate = false))
        assertEquals(EditResult.DONE, core.modules.delete(ModuleSlot.SOCIAL, hasPassedGate = true))
        assertNull(snapshot.module(ModuleSlot.SOCIAL))
        assertEquals(setOf(ModuleSlot.GAMING), snapshot.journal.moduleWhy.keys)
        assertEquals(WeakeningReason.DELETE_MODULE, partners.tamperEvents.single().weakenChange)
        assertFalse(blocking.plan.modules.any { it.slot == ModuleSlot.SOCIAL })
    }

    @Test fun aModuleWithoutPermissionsIsKeptOffNotOn() = freshApp(permissions = switchedOff) {
        app.seed { it.copy(onboardingComplete = true) }
        refresh()
        val social = Module(ModuleSlot.SOCIAL, targets = FakeApp.targets("com.example.photos"))
        assertEquals(EditResult.DONE, core.modules.saveAwaitingAccess(social))
        assertFalse(module(ModuleSlot.SOCIAL).isEnabled)
        assertEquals(setOf(ModuleSlot.SOCIAL), snapshot.awaitingAccessSlots)
        blocking.setPermissions(allowed)
        assertTrue(core.access.confirmPermissions())
        val off = module(ModuleSlot.SOCIAL)
        assertEquals(EditResult.DONE, core.modules.save(off.copy(isEnabled = true), off))
        assertEquals(setOf<ModuleSlot>(), snapshot.awaitingAccessSlots)
        assertNotNull(blocking.blocking("com.example.photos"))
    }

    @Test fun theWaitBeforeAWeakeningCountsAsAnOpenAndKeepsNoReason() = protectedApp {
        assertFalse(core.opens.passWeakeningGate(ModuleSlot.GAMING, "I finished my work for today"))
        core.opens.startWait(ModuleSlot.GAMING)
        val run = snapshot.runtimes[ModuleSlot.GAMING]
        core.opens.startWait(ModuleSlot.GAMING)
        assertEquals(run, snapshot.runtimes[ModuleSlot.GAMING])
        pass(Duration.ofMinutes(1))
        assertTrue(core.opens.passWeakeningGate(ModuleSlot.GAMING, "I finished my work for today"))
        assertEquals(1, today(ModuleSlot.GAMING).commitOpens)
        assertTrue(snapshot.journal.commitReasons.isEmpty())
        assertNull(snapshot.runtimes[ModuleSlot.GAMING]?.sessionUntil)
    }

    @Test fun eachStateIsUploadedOnce() = protectedApp {
        assertEquals(1, partners.moduleStates.size)
        refresh()
        assertEquals(1, partners.moduleStates.size)
        partners.isOffline = true
        val social = module(ModuleSlot.SOCIAL)
        core.modules.save(social.at(Level.COMMIT), social)
        partners.isOffline = false
        refresh()
        assertEquals(2, partners.moduleStates.size)
    }

    private suspend fun AppTest.twoMaturedChanges() {
        core.modules.startWaiting(module(ModuleSlot.SOCIAL).copy(isEnabled = false))
        core.modules.startWaiting(module(ModuleSlot.PORN).copy(isEnabled = false))
        pass(Duration.ofHours(25))
    }

    @Test fun aChangeCancelledWhileAnotherIsAppliedIsNotApplied() = protectedApp {
        twoMaturedChanges()
        var cancelled: EditResult? = null
        partners.duringReport = { tap { cancelled = core.modules.cancelWaiting(ModuleSlot.PORN) } }
        refresh()
        assertFalse(module(ModuleSlot.SOCIAL).isEnabled)
        assertEquals(EditResult.DONE, cancelled)
        assertTrue(module(ModuleSlot.PORN).isEnabled)
        assertNull(core.modules.matured.value.applied[ModuleSlot.PORN])
    }

    @Test fun aChangeReplacedWhileAnotherIsAppliedWaitsAnew() = protectedApp {
        twoMaturedChanges()
        partners.duringReport = { tap { core.modules.startWaiting(module(ModuleSlot.PORN).at(Level.COMMIT)) } }
        refresh()
        assertTrue(module(ModuleSlot.PORN).isEnabled)
        assertEquals(Level.LOCKDOWN, module(ModuleSlot.PORN).level)
        assertEquals(Level.COMMIT, snapshot.pending.bySlot[ModuleSlot.PORN]?.proposed?.level)
    }

    @Test fun aDeleteThatIsNotSavedKeepsTheNotes() = protectedApp {
        val slot = ModuleSlot.SOCIAL
        val media = WhyMediaRef(WhyMediaKind.entries.first(), WhyMediaScope(slot), clock.wall)
        app.whyMedia.files += media.id
        core.journal.setModuleWhy(slot, "For my sleep.")
        assertTrue(core.journal.addWhyMedia(media, core.journal.era))
        core.opens.saveReasonDraft(slot, "half a reason")
        core.device.update { it.copy(journal = it.journal.copy(commitReasons = listOf(CommitReason(slot, "why", clock.wall)))) }
        val before = snapshot
        onAFullDisk { assertEquals(EditResult.NOT_SAVED, core.modules.delete(slot, hasPassedGate = true)) }
        assertEquals(before, snapshot)
        core.journal.setWhy("the next save")
        app.restart()
        refresh()
        assertEquals(before.journal.copy(whyNote = "the next save"), snapshot.journal)
        assertEquals(setOf(media.id), app.whyMedia.files)
        assertNotNull(snapshot.module(slot))
    }

    @Test fun aChangeThatIsRefusedAtTheLastMomentOpensNothing() = protectedApp {
        val social = module(ModuleSlot.SOCIAL)
        var looks = 0
        val result = core.device.changeBlocking { state, _ ->
            looks += 1
            if (looks == 1) state.withModule(social.copy(isEnabled = false)) else null
        }
        assertEquals(EditResult.REFUSED, result)
        assertEquals(social, module(ModuleSlot.SOCIAL))
        assertNotNull(blocking.blocking("com.example.photos"))
    }
}
