package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** WB-4: "Use example.com". Twin of Swift `WebBlockingRulesTests` / `DomainSuggestionTests`. */
class DomainSuggestionTest {
    @Test
    fun suggests() {
        val cases = mapOf(
            "https://example.com/poker" to "example.com",
            "www.example.com/x" to "example.com",
            "http://www.example.com" to "example.com",
            "HTTPS://Example.COM:443/a?b=c#d" to "example.com",
            "example.com:8080" to "example.com",
            "example.com?ref=1" to "example.com",
            "//cdn.example.com/x" to "cdn.example.com",
            "https://user:pw@bet.example.ch/login" to "bet.example.ch",
            "  m.casino.example/live  " to "m.casino.example",
            "example.com." to "example.com",
            "example.com" to "example.com",
            "www.com" to "www.com", // "www." only goes when a real site is left
        )
        for ((input, expected) in cases) assertEquals(input, expected, DomainValidator.suggestion(input))
    }

    /** The addresses are from the ranges reserved for documentation. */
    @Test
    fun rejects() {
        val inputs = listOf(
            "", "   ", "localhost", "http://localhost:3000/x", "192.0.2.10", "https://192.0.2.10/admin",
            "http://[::1]:8080/", "[2001:db8::1]", "https://", "poker", "exa mple.com/x", "https://-bad.com",
        )
        for (input in inputs) assertNull(input, DomainValidator.suggestion(input))
    }

    @Test
    fun refusesInputsOver253Characters() {
        assertNull(DomainValidator.suggestion("https://example.com/" + "a".repeat(253)))
        assertEquals("example.com", DomainValidator.suggestion("https://example.com/" + "a".repeat(200)))
    }

    @Test
    fun everySuggestionIsAValidDomain() {
        for (input in listOf("https://Bet-Site.co.uk/x", "www.xn--bcher-kva.ch/", "a.b.c.example:1")) {
            val suggestion = checkNotNull(DomainValidator.suggestion(input))
            assertEquals(suggestion, DomainValidator.normalise(suggestion))
        }
    }

    /** From Swift `WebFilterPlannerBudgetTests.eleventhOwnSiteThrows`: the module-level half. */
    @Test
    fun eleventhOwnSiteIsRefused() {
        fun custom(count: Int) = Module(
            ModuleSlot.CUSTOM_1,
            webFilter = WebFilterSetting(customDomains = (1..count).mapTo(mutableSetOf()) { "own$it.example" }),
        )
        custom(10).validate().value
        assertRefused(RuleError.TooManyWebFilterDomains, custom(11).validate())
    }
}

/** LV-10, WB-5. Twin of Swift `WebBlockingRulesTests` / `WebChangePolicyTests`. */
class WebChangePolicyTest {
    private val porn = TS.module(ModuleSlot.PORN, Level.COMMIT)

    private fun gambling(vararg own: String, list: Boolean = true) = TS.module(ModuleSlot.GAMBLING, Level.COMMIT)
        .copy(webFilter = WebFilterSetting(gamblingList = list, customDomains = own.toSet()))

    private fun gate(from: Module, to: Module, partner: Boolean) =
        ChangePolicy.gate(from, to, partner, runtime = null, TS.now, TS.cal)

    @Test
    fun removingAnOwnSiteIsAWeakening() {
        val result =
            ModuleEditClassifier.classify(gambling("a.example", "b.example"), gambling("a.example"))
        assertEquals(ChangeClassification(listOf(WeakeningReason.REMOVE_CUSTOM_DOMAIN), false), result)
    }

    @Test
    fun addingAnOwnSiteIsAStrengtheningOnly() {
        val before = gambling("a.example")
        val after = gambling("a.example", "b.example")
        val result = ModuleEditClassifier.classify(before, after)
        assertFalse(result.isWeakening)
        assertTrue(result.strengthens)
        assertEquals(ChangeGate.ApplyNow, gate(before, after, partner = false))
    }

    @Test
    fun swappingAnOwnSiteStillGatesTheRemoval() {
        val result = ModuleEditClassifier.classify(gambling("a.example"), gambling("b.example"))
        assertEquals(ChangeClassification(listOf(WeakeningReason.REMOVE_CUSTOM_DOMAIN), true), result)
    }

    @Test
    fun listOffIsFilterOff() {
        val result = ModuleEditClassifier.classify(gambling(), gambling(list = false))
        assertEquals(listOf(WeakeningReason.WEB_FILTER_OFF), result.weakenings)
    }

    @Test
    fun adultFilterOffIsFilterOff() {
        val before = porn.copy(webFilter = WebFilterSetting(adultFilter = true))
        val result = ModuleEditClassifier.classify(before, porn)
        assertEquals(listOf(WeakeningReason.WEB_FILTER_OFF), result.weakenings)
    }

    @Test
    fun adultFilterOnIsAStrengthening() {
        val filtered = porn.copy(webFilter = WebFilterSetting(adultFilter = true))
        val expected = ChangeClassification(emptyList(), strengthens = true)
        assertEquals(expected, ModuleEditClassifier.classify(porn, filtered))
        assertEquals(expected, ModuleEditClassifier.classify(gambling(list = false), gambling()))
    }

    @Test
    fun webWeakeningsFollowTheCurrentLevelsGate() {
        val commit = gate(gambling("a.example"), gambling(), partner = false)
        assertTrue("$commit", commit is ChangeGate.CommitWait)
        val off = TS.module(ModuleSlot.PORN)
        val lockdown = off.copy(webFilter = WebFilterSetting(adultFilter = true))
        val result = gate(lockdown, off, partner = true)
        assertTrue("$result", result is ChangeGate.PartnerApprovalOrDelay)
    }
}
