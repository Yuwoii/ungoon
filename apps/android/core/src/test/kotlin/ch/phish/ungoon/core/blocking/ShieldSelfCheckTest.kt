package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.done
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.ShieldTargetSet
import ch.phish.ungoon.core.rules.UnlockGrant
import ch.phish.ungoon.core.rules.WebFilterSetting
import ch.phish.ungoon.core.rules.Weekday
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

/**
 * Twin of the self-check part of Swift's `SelfCheckAndAdapterTests` and of `ProtectionResolverTests`, with what is
 * different on Android (map-ios 7.2, conflict 13).
 */
class ShieldSelfCheckTest {
    private val social = TS.module(ModuleSlot.SOCIAL, targets = ShieldTargetSet(setOf("a", "b", "c")))
    private val gambling = TS.module(
        ModuleSlot.GAMBLING,
        lock = TS.lock(days = 7),
        targets = ShieldTargetSet(setOf("d", "e")),
    )
    private val modules = listOf(social, gambling)
    private val installed = setOf("a", "b", "c", "d", "e", "f")

    private fun expected(
        modules: List<Module> = this.modules,
        runtimes: Map<ModuleSlot, ModuleRuntime> = emptyMap(),
        installed: Set<String> = this.installed,
        now: Instant = TS.now,
    ) = ShieldSelfCheck.expectedShields(modules, runtimes, installed, now, TS.cal)

    private fun held(expected: Map<ModuleSlot, ExpectedShield>) = expected.mapValues { it.value.apps }

    private fun check(
        expected: Map<ModuleSlot, ExpectedShield>,
        applied: Map<ModuleSlot, Set<String>> = held(expected),
        authorization: BlockingAuthorization = BlockingAuthorization.APPROVED,
    ) = ShieldSelfCheck.check(expected, applied, authorization)

    private fun status(
        module: Module,
        report: SelfCheckReport? = null,
        pending: Boolean = false,
        installed: Set<String> = this.installed,
        authorization: BlockingAuthorization = BlockingAuthorization.APPROVED,
    ) = ProtectionResolver.status(module, authorization, report, pending, installed)

    @Test
    fun healthyWhenEverythingMatches() {
        assertEquals(SelfCheckReport(emptyList(), 2, 2), check(expected()))
        assertTrue(check(expected()).isHealthy)
    }

    @Test
    fun findsMissingUnexpectedAndDifferentOnes() {
        val expected = expected()
        val report = check(expected, mapOf(ModuleSlot.GAMBLING to setOf("d"), ModuleSlot.PORN to setOf("x")))
        assertEquals(
            listOf(
                ShieldDiscrepancy.Missing(ModuleSlot.SOCIAL),
                ShieldDiscrepancy.TargetMismatch(ModuleSlot.GAMBLING, expected = 2, applied = 1),
                ShieldDiscrepancy.Unexpected(ModuleSlot.PORN),
            ),
            report.discrepancies,
        )
        assertEquals(2 to 0, report.expectedShieldCount to report.appliedShieldCount)
        assertEquals(
            listOf(
                ShieldRepair.Apply(expected.getValue(ModuleSlot.SOCIAL)),
                ShieldRepair.Apply(expected.getValue(ModuleSlot.GAMBLING)),
                ShieldRepair.Clear(ModuleSlot.PORN),
            ),
            ShieldSelfCheck.repairs(report, expected),
        )
        // A leftover that is cleared is not announced as a repair.
        val result = SelfCheckResult(TS.now, report, check(expected))
        assertEquals(listOf(ModuleSlot.SOCIAL, ModuleSlot.GAMBLING), result.repairedSlots)
    }

    @Test
    fun withoutPermissionNothingIsRepaired() {
        val expected = expected()
        val report = check(expected, emptyMap(), BlockingAuthorization.DENIED)
        assertEquals(
            ShieldDiscrepancy.AuthorizationNotApproved(BlockingAuthorization.DENIED),
            report.discrepancies.first(),
        )
        assertTrue(ShieldSelfCheck.repairs(report, expected).isEmpty())
    }

    /** Conflict 13: on iPhone this module would count as protected by its web filter alone. */
    @Test
    fun webFilterAloneNeverProtects() {
        val porn = Module(ModuleSlot.PORN, webFilter = WebFilterSetting(adultFilter = true))
        val expected = expected(listOf(porn))
        val report = check(expected)
        assertEquals(listOf(ShieldDiscrepancy.NoInstalledApps(ModuleSlot.PORN)), report.discrepancies)
        assertEquals(1 to 0, report.expectedShieldCount to report.appliedShieldCount)
        assertFalse(report.needsRepair)
        assertEquals(ProtectionStatus.NO_TARGETS, status(porn, report))
        assertFalse(Module(ModuleSlot.PORN).webFilter.isActive || Module(ModuleSlot.GAMBLING).webFilter.isActive)
    }

    @Test
    fun onlyInstalledAppsCount() {
        val some = expected(installed = setOf("a", "d", "e"))
        assertEquals(setOf("a"), some.getValue(ModuleSlot.SOCIAL).apps)
        assertEquals(2, check(some).appliedShieldCount)
        assertEquals(ProtectionStatus.PROTECTED, status(social, check(some), installed = setOf("a", "d", "e")))

        val none = expected(installed = setOf("d", "e"))
        assertEquals(listOf(ShieldDiscrepancy.NoInstalledApps(ModuleSlot.SOCIAL)), check(none).discrepancies)
        assertEquals(1, check(none).appliedShieldCount)
        assertEquals(ProtectionStatus.NEEDS_REPICK, status(social, check(none), installed = setOf("d", "e")))
    }

    @Test
    fun exemptionsAndSchedules() {
        val porn = TS.module(ModuleSlot.PORN, lock = TS.lock(days = 7), targets = ShieldTargetSet(setOf("f")))
        val grant = UnlockGrant.make(ModuleSlot.PORN, TS.now, 15).value
        val lifted = TS.runtime(porn).receiveGrant(grant, porn).value.applyGrant(porn, TS.now).value
        val night = TS.module(
            ModuleSlot.GAMING,
            schedule = TS.window(Weekday.everyDay, 22 * 60, 6 * 60),
            targets = ShieldTargetSet(setOf("f")),
        )
        val off = TS.module(ModuleSlot.CUSTOM_1).copy(isEnabled = false)
        // An open lifts one app; the engine keeps holding the module (different from iPhone).
        val opened = TS.runtime(social).recordNudgeOpen(social, TS.now).done
        val runtimes = mapOf(ModuleSlot.PORN to lifted, ModuleSlot.SOCIAL to opened)
        val all = listOf(social, porn, night, off)
        assertEquals(setOf(ModuleSlot.SOCIAL), expected(all, runtimes).keys)
        assertEquals(
            setOf(ModuleSlot.SOCIAL, ModuleSlot.PORN, ModuleSlot.GAMING),
            expected(all, runtimes, now = TS.date(2026, 12, 3, 23)).keys,
        )
        // Still held while the partner's approval lifts it: neither missing nor left over.
        val slots = ShieldSelfCheck.liftedSlots(runtimes, TS.now)
        assertEquals(setOf(ModuleSlot.PORN), slots)
        val held = mapOf(ModuleSlot.SOCIAL to setOf("a", "b", "c"), ModuleSlot.PORN to setOf("f"))
        val report =
            ShieldSelfCheck.check(expected(all, runtimes), held, BlockingAuthorization.APPROVED, lifted = slots)
        assertTrue(report.isHealthy)
    }

    @Test
    fun oneDotPerModule() {
        assertEquals(
            ProtectionStatus.NEEDS_ACCESS,
            status(social, authorization = BlockingAuthorization.DENIED),
        )
        assertEquals(ProtectionStatus.NO_TARGETS, status(Module(ModuleSlot.GAMING)))
        assertEquals(ProtectionStatus.OFF, status(social.copy(isEnabled = false)))
        assertEquals(ProtectionStatus.CHANGE_PENDING, status(social, pending = true))
        // A service that does not run holds nothing.
        val stopped = check(expected(), applied = emptyMap())
        assertEquals(ProtectionStatus.NOT_PROTECTED, status(social, stopped, pending = true))
        assertEquals(0, stopped.appliedShieldCount)
    }

    @Test
    fun homeOrder() {
        val order = ProtectionResolver.homeOrder(
            listOf(
                Module(ModuleSlot.SOCIAL) to ProtectionStatus.PROTECTED,
                Module(ModuleSlot.PORN, isEnabled = false) to ProtectionStatus.OFF,
                Module(ModuleSlot.GAMING) to ProtectionStatus.NOT_PROTECTED,
                Module(ModuleSlot.GAMBLING) to ProtectionStatus.PROTECTED,
            ),
        )
        assertEquals(
            listOf(ModuleSlot.GAMING, ModuleSlot.GAMBLING, ModuleSlot.SOCIAL, ModuleSlot.PORN),
            order.map { it.id },
        )
    }

    @Test
    fun nothingPrintsAnAppName() {
        val shield = ExpectedShield(ModuleSlot.SOCIAL, setOf("com.example.secret"))
        assertFalse("secret" in ShieldRepair.Apply(shield).toString())
    }
}
