package ch.phish.ungoon.features.modules

import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.blocking.BlockingNotice
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.core.rules.ModuleSlot
import org.junit.Assert.assertEquals
import org.junit.Test

class HomeRulesTest {
    private val fine = HomeFacts(
        authorization = BlockingAuthorization.APPROVED,
        overlayOff = false,
        notice = BlockingNotice.NONE,
        notCovered = emptySet(),
        batteryRestricted = false,
        statuses = mapOf(ModuleSlot.SOCIAL to ProtectionStatus.PROTECTED),
        awaitingAccess = emptySet(),
        repaired = null,
    )

    @Test fun theLayoutFollowsModulesThenSupporting() {
        assertEquals(HomeLayout.START, HomeRules.layout(hasModules = false, supportsSomeone = false))
        assertEquals(HomeLayout.SUPPORTER, HomeRules.layout(hasModules = false, supportsSomeone = true))
        assertEquals(HomeLayout.MODULES, HomeRules.layout(hasModules = true, supportsSomeone = true))
    }

    @Test fun allWellShowsNothing() = assertEquals(emptyList<HomeNotice>(), HomeRules.notices(fine))

    @Test fun accessOffComesFirstAndHidesTheEngineNotices() {
        val facts = fine.copy(
            authorization = BlockingAuthorization.DENIED,
            overlayOff = true,
            notice = BlockingNotice.PAUSED,
        )
        assertEquals(listOf(HomeNotice.AccessOff(overlay = true)), HomeRules.notices(facts))
    }

    @Test fun neverApprovedWithModulesAsksForAccessForTheWaitingModule() {
        val facts = fine.copy(
            authorization = BlockingAuthorization.NOT_DETERMINED,
            awaitingAccess = setOf(ModuleSlot.GAMING),
        )
        assertEquals(listOf(HomeNotice.NeedsAccess(ModuleSlot.GAMING)), HomeRules.notices(facts))
    }

    /** M1-NoAccess wins whether or not modules exist (HomeStore.variant): approved once, now off. */
    @Test fun accessOffAfterApprovalShowsEvenWithoutModules() {
        val facts = fine.copy(authorization = BlockingAuthorization.DENIED, statuses = emptyMap())
        assertEquals(listOf(HomeNotice.AccessOff(overlay = false)), HomeRules.notices(facts))
    }

    @Test fun accessOffWithoutModulesShowsNoStartCards() {
        assertEquals(HomeLayout.NONE, HomeRules.layout(hasModules = false, supportsSomeone = false, accessOff = true))
        assertEquals(HomeLayout.NONE, HomeRules.layout(hasModules = false, supportsSomeone = true, accessOff = true))
        assertEquals(HomeLayout.MODULES, HomeRules.layout(hasModules = true, supportsSomeone = false, accessOff = true))
    }

    @Test fun neverApprovedWithoutModulesStaysCalm() {
        val facts = fine.copy(authorization = BlockingAuthorization.NOT_DETERMINED, statuses = emptyMap())
        assertEquals(emptyList<HomeNotice>(), HomeRules.notices(facts))
    }

    @Test fun pausedSaysWhetherTheBatteryRestrictsIt() {
        val facts = fine.copy(notice = BlockingNotice.PAUSED, batteryRestricted = true)
        assertEquals(listOf(HomeNotice.Paused(batteryRestricted = true)), HomeRules.notices(facts))
    }

    @Test fun theNewEngineReasonsAreShown() {
        val facts = fine.copy(
            notice = BlockingNotice.CANNOT_SEE_APPS,
            notCovered = setOf(NotCoveredReason.BLOCK_SCREEN_REFUSED, NotCoveredReason.NOT_WATCHING),
        )
        assertEquals(
            listOf(HomeNotice.NotCovered(listOf(NotCoveredReason.NOT_WATCHING, NotCoveredReason.BLOCK_SCREEN_REFUSED))),
            HomeRules.notices(facts),
        )
    }

    @Test fun cannotSeeAppsWithoutAReasonStillWarns() {
        val facts = fine.copy(notice = BlockingNotice.CANNOT_SEE_APPS)
        assertEquals(listOf(HomeNotice.NotCovered(emptyList())), HomeRules.notices(facts))
    }

    @Test fun aModuleThatFailedItsCheckIsReported() {
        val facts = fine.copy(statuses = mapOf(ModuleSlot.PORN to ProtectionStatus.NOT_PROTECTED))
        assertEquals(listOf(HomeNotice.NotProtected(ModuleSlot.PORN)), HomeRules.notices(facts))
    }

    @Test fun resumeRepickAndRepairsAddUp() {
        val facts = fine.copy(
            statuses = mapOf(ModuleSlot.GAMING to ProtectionStatus.NEEDS_REPICK),
            awaitingAccess = setOf(ModuleSlot.CUSTOM_1),
            notice = BlockingNotice.REPAIRED_AFTER_FORCE_STOP,
            repaired = ModuleSlot.SOCIAL,
        )
        assertEquals(
            listOf(
                HomeNotice.Resume(ModuleSlot.CUSTOM_1),
                HomeNotice.Repick(ModuleSlot.GAMING),
                HomeNotice.RestartedAfterStop,
                HomeNotice.Repaired(ModuleSlot.SOCIAL),
            ),
            HomeRules.notices(facts),
        )
    }

    @Test fun aRowNeverSaysProtectedWhileSomethingIsNotCovered() {
        val notCovered = setOf(NotCoveredReason.SMALL_WINDOW)
        assertEquals(ProtectionStatus.NOT_PROTECTED, HomeRules.rowStatus(ProtectionStatus.PROTECTED, notCovered))
        assertEquals(ProtectionStatus.NOT_PROTECTED, HomeRules.rowStatus(ProtectionStatus.CHANGE_PENDING, notCovered))
        assertEquals(ProtectionStatus.OFF, HomeRules.rowStatus(ProtectionStatus.OFF, notCovered))
        assertEquals(null, HomeRules.rowStatus(null, notCovered))
        assertEquals(ProtectionStatus.PROTECTED, HomeRules.rowStatus(ProtectionStatus.PROTECTED, emptySet()))
    }
}
