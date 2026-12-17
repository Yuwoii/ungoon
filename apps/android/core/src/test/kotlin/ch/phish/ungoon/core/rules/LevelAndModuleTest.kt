package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** LV-1 levels, MO-1 slots, ON-6 defaults. Twin of Swift `LevelAndModuleTests`. */
class LevelAndModuleTest {
    private fun withPause(seconds: Int) = Module(ModuleSlot.SOCIAL, nudge = NudgeSettings(pauseSeconds = seconds))

    private fun withAllowance(minutes: Int) =
        Module(ModuleSlot.GAMING, commit = CommitSettings(allowanceMinutes = minutes))

    @Test
    fun levelOrderingIsWeakerThan() {
        assertTrue(Level.NUDGE < Level.COMMIT)
        assertTrue(Level.COMMIT < Level.LOCKDOWN)
        assertEquals(Level.LOCKDOWN, listOf(Level.COMMIT, Level.LOCKDOWN, Level.NUDGE).max())
        assertEquals(listOf(Level.NUDGE, Level.COMMIT, Level.LOCKDOWN), Level.entries.sorted())
    }

    @Test
    fun isWeaker() {
        val weaker = setOf(
            Level.NUDGE to Level.COMMIT,
            Level.NUDGE to Level.LOCKDOWN,
            Level.COMMIT to Level.LOCKDOWN,
        )
        for (left in Level.entries) {
            for (right in Level.entries) {
                assertEquals("$left $right", left to right in weaker, left.isWeaker(right))
                assertEquals("$left $right", left to right in weaker, right.isStronger(left))
            }
        }
    }

    @Test
    fun defaultLevelPerKindFollowsBriefD5() {
        val expected = mapOf(
            ModuleKind.SOCIAL to Level.NUDGE,
            ModuleKind.GAMING to Level.COMMIT,
            ModuleKind.GAMBLING to Level.LOCKDOWN,
            ModuleKind.PORN to Level.LOCKDOWN,
            ModuleKind.CUSTOM to Level.NUDGE,
        )
        assertEquals(expected, ModuleKind.entries.associateWith { it.defaultLevel })
    }

    /** Swift: `defaultModulesAreAlwaysOnWithWebFilters`. Android blocks no websites, so the filters start off. */
    @Test
    fun defaultModulesAreAlwaysOnWithoutWebFilters() {
        val porn = Module(ModuleSlot.PORN)
        assertEquals(Level.LOCKDOWN, porn.level)
        assertEquals(Schedule.Always, porn.schedule)
        for (slot in ModuleSlot.entries) assertEquals(WebFilterSetting.off, Module(slot).webFilter)
        assertEquals(30, Module(ModuleSlot.GAMING).commit.allowanceMinutes)
        assertEquals(NudgeSettings(pauseSeconds = 8, openCap = 10), Module(ModuleSlot.SOCIAL).nudge)
    }

    @Test
    fun slotsAreFourPresetsPlusThreeCustom() {
        assertEquals(4 + RuleConstants.MAX_CUSTOM_MODULES, ModuleSlot.entries.size)
        assertTrue(ModuleSlot.customSlots.all { it.kind == ModuleKind.CUSTOM })
        assertEquals(
            listOf(ModuleKind.SOCIAL, ModuleKind.GAMING, ModuleKind.GAMBLING, ModuleKind.PORN),
            ModuleSlot.presets.map { it.kind },
        )
        assertEquals("custom_2", ModuleSlot.CUSTOM_2.code)
    }

    @Test
    fun validDefaultModulesPassValidation() {
        for (slot in ModuleSlot.entries) Module(slot).validate().value
    }

    @Test
    fun invalidPauseRejected() {
        for (seconds in listOf(2, 31, 0, -1)) assertRefused(RuleError.InvalidPause, withPause(seconds).validate())
    }

    @Test
    fun pauseBoundsAccepted() {
        for (seconds in listOf(3, 30)) withPause(seconds).validate().value
    }

    @Test
    fun invalidOpenCapRejected() {
        for (cap in listOf(0, 51)) {
            val module = Module(ModuleSlot.SOCIAL, nudge = NudgeSettings(openCap = cap))
            assertRefused(RuleError.InvalidOpenCap, module.validate())
        }
    }

    @Test
    fun invalidAllowanceRejected() {
        for (minutes in listOf(-5, 3, 481, 485, 7)) {
            assertRefused(RuleError.InvalidAllowance, withAllowance(minutes).validate(), "$minutes")
        }
    }

    @Test
    fun allowanceStepsAccepted() {
        for (minutes in listOf(0, 5, 30, 480)) withAllowance(minutes).validate().value
    }

    @Test
    fun invalidCooldownRejected() {
        val tooShort = Module(ModuleSlot.GAMING, commit = CommitSettings(cooldownBaseSeconds = 10))
        assertRefused(RuleError.InvalidCooldown, tooShort.validate())
        val capBelowBase = CommitSettings(cooldownBaseSeconds = 300, cooldownCapSeconds = 120)
        assertRefused(RuleError.InvalidCooldown, Module(ModuleSlot.GAMING, commit = capBelowBase).validate())
    }

    @Test
    fun invalidCustomLabelRejected() {
        for (label in listOf("", "   ", "x".repeat(25))) {
            val module = Module(ModuleSlot.CUSTOM_1, customLabel = label)
            assertRefused(RuleError.InvalidCustomLabel, module.validate())
        }
    }

    @Test
    fun customLabelOnlyOnCustomModules() {
        Module(ModuleSlot.CUSTOM_1, customLabel = "x".repeat(24)).validate().value
        val social = Module(ModuleSlot.SOCIAL, customLabel = "Reddit")
        assertRefused(RuleError.CustomLabelOnPresetModule, social.validate())
    }

    /** The cap of 50 is Apple's, so it is a parameter here and off by default. */
    @Test
    fun overCapSelectionRejectedByValidation() {
        val module = TS.module(ModuleSlot.SOCIAL, targets = TS.targets(apps = 51))
        assertRefused(
            RuleError.TokenLimitExceeded(mapOf(TokenType.APPLICATIONS to 1)),
            module.validate(TokenLimit.apple),
        )
        module.validate().value
    }

    @Test
    fun invalidStoredDomainRejected() {
        val filter = WebFilterSetting(customDomains = setOf("https://example.com/x"))
        assertRefused(RuleError.InvalidDomain, Module(ModuleSlot.PORN, webFilter = filter).validate())
    }

    @Test
    fun invalidScheduleRejected() {
        val module = Module(ModuleSlot.SOCIAL, schedule = Schedule.Windows(emptyList()))
        assertRefused(RuleError.InvalidSchedule, module.validate())
    }

    /** Android only: a log line or a crash text must not carry what the user chose. */
    @Test
    fun textFormHidesAppsSitesAndLabel() {
        val module = Module(
            ModuleSlot.CUSTOM_1,
            targets = ShieldTargetSet(setOf("com.example.secret")),
            webFilter = WebFilterSetting(customDomains = setOf("secret.example")),
            customLabel = "my secret",
        )
        val change = PendingChange(module, module, TS.now)
        val texts = listOf(module, module.targets, module.webFilter, change, PendingChanges().submit(change))
        for (text in texts) assertFalse("$text", "secret" in "$text")
    }
}
