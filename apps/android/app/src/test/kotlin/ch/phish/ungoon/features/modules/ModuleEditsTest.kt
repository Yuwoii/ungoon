package ch.phish.ungoon.features.modules

import ch.phish.ungoon.blocking.api.AppGroup
import ch.phish.ungoon.blocking.api.InstalledApp
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.state.module
import ch.phish.ungoon.state.protectedApp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** The gate path of the module screens (M2, M3, M4, M6, M7, M8) on the fake app. */
class ModuleEditsTest {
    @Test fun stricterIsSavedAtOnce() = protectedApp {
        val social = module(ModuleSlot.SOCIAL)
        assertEquals(EditStep.Saved, core.propose(social, social.copy(level = Level.COMMIT)))
        assertEquals(Level.COMMIT, module(ModuleSlot.SOCIAL).level)
    }

    @Test fun turningOffANudgeModuleWaitsForThePause() = protectedApp {
        val social = module(ModuleSlot.SOCIAL)
        val step = core.propose(social, social.copy(isEnabled = false)) as EditStep.Gate
        val gate = GateModel(core, step.request)
        assertTrue(gate.phase is GatePhase.Nudge)
        assertFalse(gate.canConfirm(core.device.now()))
        pass(Duration.ofSeconds(RuleConstants.NUDGE_PAUSE_DEFAULT_SECONDS.toLong()))
        assertTrue(gate.canConfirm(core.device.now()))
        gate.confirm()
        assertEquals(GatePhase.Done, gate.phase)
        assertFalse(module(ModuleSlot.SOCIAL).isEnabled)
    }

    @Test fun lowerFromCommitNeedsTheWaitAndAReason() = protectedApp {
        val gaming = module(ModuleSlot.GAMING)
        val step = core.propose(gaming, gaming.copy(level = Level.NUDGE)) as EditStep.Gate
        val gate = GateModel(core, step.request)
        assertTrue(gate.phase is GatePhase.Commit)
        gate.resumed()
        val ready = (gate.phase as GatePhase.Commit).readyAt
        assertNotNull(ready)
        gate.reason = "too short"
        pass(Duration.between(core.device.now(), ready).plusSeconds(1))
        assertFalse(gate.canConfirm(core.device.now()))
        gate.reason = "I need it for a school project"
        assertTrue(gate.canConfirm(core.device.now()))
        gate.confirm()
        assertEquals(GatePhase.Done, gate.phase)
        assertEquals(Level.NUDGE, module(ModuleSlot.GAMING).level)
    }

    @Test fun lockdownWithAPartnerOffersAskingOrTheWait() = protectedApp {
        val porn = module(ModuleSlot.PORN)
        val step = core.propose(porn, porn.copy(level = Level.COMMIT)) as EditStep.Gate
        val gate = GateModel(core, step.request)
        assertEquals(true, (gate.phase as GatePhase.LockdownChoice).canAsk)
        gate.waitInstead()
        assertEquals(GatePhase.Scheduled(replaced = false), gate.phase)
        assertNotNull(snapshot.pending.bySlot[ModuleSlot.PORN])
        // Nothing changed yet: the module stays at Lockdown until the 24 h are over.
        assertEquals(Level.LOCKDOWN, module(ModuleSlot.PORN).level)
        core.modules.cancelWaiting(ModuleSlot.PORN)
        assertNull(snapshot.pending.bySlot[ModuleSlot.PORN])
    }

    @Test fun withoutAPartnerOnlyTheWaitIsOffered() = protectedApp(paired = false) {
        val porn = module(ModuleSlot.PORN)
        val step = core.propose(porn, porn.copy(level = Level.COMMIT)) as EditStep.Gate
        assertEquals(false, (GateModel(core, step.request).phase as GatePhase.LockdownChoice).canAsk)
    }

    @Test fun aRunningLockPeriodShowsWhyAndChangesNothing() = protectedApp {
        val gambling = module(ModuleSlot.GAMBLING)
        val step = core.propose(gambling, gambling.copy(level = Level.NUDGE)) as EditStep.Gate
        val phase = GateModel(core, step.request).phase as GatePhase.LockActive
        assertEquals(gambling.lockPeriod!!.end, phase.until)
        assertEquals(Level.LOCKDOWN, module(ModuleSlot.GAMBLING).level)
    }

    @Test fun deletingCostsWhatTurningOffCosts() = protectedApp {
        val social = module(ModuleSlot.SOCIAL)
        val request = core.deleteRequest(social)!!
        assertTrue(request.isDelete)
        val gate = GateModel(core, request)
        pass(Duration.ofSeconds(RuleConstants.NUDGE_PAUSE_DEFAULT_SECONDS.toLong()))
        gate.confirm()
        assertEquals(GatePhase.Done, gate.phase)
        assertNull(snapshot.module(ModuleSlot.SOCIAL))
    }

    @Test fun anOldScreenDoesNotDelete() = protectedApp {
        val shown = module(ModuleSlot.SOCIAL)
        core.propose(shown, shown.copy(level = Level.COMMIT))
        assertEquals(EditStep.Moved, core.deleteNow(shown))
        assertNotNull(snapshot.module(ModuleSlot.SOCIAL))
    }

    @Test fun aLockPeriodStartsWhenItIsSaved() = protectedApp(paired = false) {
        val calendar = core.device.calendar()
        val period = LockLength.Days(30).periodFrom(core.device.now(), calendar)!!
        assertEquals(core.device.now(), period.start)
        assertNull(LockLength.Days(400).periodFrom(core.device.now(), calendar))
        val social = module(ModuleSlot.SOCIAL)
        assertEquals(EditStep.Saved, core.propose(social, social.copy(level = Level.LOCKDOWN, lockPeriod = period)))
        assertTrue(module(ModuleSlot.SOCIAL).hasActiveLockPeriod(core.device.now()))
    }

    @Test fun theLevelButtonFollowsTheRules() {
        val nudge = ch.phish.ungoon.core.rules.Module(ModuleSlot.SOCIAL, level = Level.NUDGE)
        assertEquals(LevelChoice.KEEP, levelChoice(nudge, Level.NUDGE, hasPartner = true, hasActiveLock = false))
        assertEquals(LevelChoice.STRICTER_NOW, levelChoice(nudge, Level.LOCKDOWN, hasPartner = true, hasActiveLock = false))
        assertEquals(LevelChoice.NEEDS_LOCK_PERIOD, levelChoice(nudge, Level.LOCKDOWN, hasPartner = false, hasActiveLock = false))
        val commit = nudge.copy(level = Level.COMMIT)
        assertEquals(LevelChoice.WEAKER, levelChoice(commit, Level.NUDGE, hasPartner = false, hasActiveLock = false))
    }

    @Test fun onlyWhatIsLeftCanBeAdded() = protectedApp {
        assertEquals(listOf(ModuleSlot.CUSTOM_1), addable(snapshot))
        assertTrue(isValidLabel(" Shopping "))
        assertFalse(isValidLabel("   "))
        assertFalse(isValidLabel("x".repeat(25)))
        assertTrue(isValidLabel("🛒".repeat(24)))
    }

    @Test fun anAddedModuleNeedsAnInstalledApp() {
        val apps = listOf(
            InstalledApp("a.chat", "Chat", AppGroup.SOCIAL, isDefaultSms = true),
            InstalledApp("a.web", "Web", isBrowser = true),
            InstalledApp("a.game", "Ölspiel", AppGroup.GAME),
        )
        val none = PickerChoice(apps, setOf("gone.app"))
        assertFalse(none.canSave)
        assertEquals(setOf("gone.app"), none.gone)
        val picked = none.toggle("a.web")
        assertTrue(picked.canSave)
        assertTrue(picked.picksAllBrowsers)
        assertFalse(picked.picksMessagesApp)
        assertTrue(picked.selectAll(PickerGroup.SOCIAL).picksMessagesApp)
        val games = picked.groups(groupOrder(ModuleKind.GAMING), "olsp")
        assertEquals(listOf(PickerGroup.GAMES), games.map { it.first })
        assertEquals(PickerGroup.BROWSERS, picked.groups(groupOrder(ModuleKind.PORN), "").first().first)
    }
}
