package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.seconds
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** LV-8 lock periods. Twin of Swift `LockPeriodAndLimitTests` / `LockPeriodTests`. */
class LockPeriodTest {
    @Test
    fun presetsAreValid() {
        for (days in RuleConstants.lockPeriodPresetDays) {
            val lock = LockPeriod.make(TS.now, days, TS.cal).value
            assertTrue(lock.isActive(TS.now))
            assertFalse(lock.isActive(lock.end))
        }
    }

    @Test
    fun exactlyOneDayIsMinimum() {
        val end = TS.date(2026, 12, 4, 10)
        LockPeriod.make(TS.now, end, TS.cal).value
        assertRefused(RuleError.LockPeriodTooShort, LockPeriod.make(TS.now, end - 1.seconds, TS.cal))
        assertRefused(RuleError.LockPeriodTooShort, LockPeriod.make(TS.now, days = 0, TS.cal))
    }

    @Test
    fun exactly365DaysIsMaximum() {
        LockPeriod.make(TS.now, days = 365, TS.cal).value
        val max = TS.date(2027, 12, 3, 10)
        assertRefused(RuleError.LockPeriodTooLong, LockPeriod.make(TS.now, max + 1.seconds, TS.cal))
        assertRefused(RuleError.LockPeriodTooLong, LockPeriod.make(TS.now, days = 366, TS.cal))
    }

    @Test
    fun oneCalendarDayAcrossSpringForwardIs23HoursAndValid() {
        val start = TS.date(2027, 3, 27, 12)
        assertEquals(23.hours, Duration.between(start, LockPeriod.make(start, 1, TS.cal).value.end))
    }

    @Test
    fun oneCalendarDayAcrossFallBackIs25Hours() {
        val start = TS.date(2027, 10, 30, 12)
        assertEquals(25.hours, Duration.between(start, LockPeriod.make(start, 1, TS.cal).value.end))
        assertRefused(RuleError.LockPeriodTooShort, LockPeriod.make(start, start + 24.hours, TS.cal))
    }

    @Test
    fun extendIsAllowed() {
        val lock = TS.lock(days = 7)
        val later = lock.extended(lock.end + 48.hours, TS.now + 1.hours, TS.cal).value
        assertEquals(lock.end + 48.hours, later.end)
        assertEquals(lock.start, later.start)
        assertEquals(lock, lock.extended(lock.end, TS.now, TS.cal).value)
    }

    @Test
    fun shortenIsRejected() {
        val lock = TS.lock(days = 7)
        for (seconds in listOf(1, 3_600, 518_400)) {
            assertRefused(
                RuleError.LockPeriodCannotBeShortened,
                lock.extended(lock.end - seconds.seconds, TS.now, TS.cal),
            )
        }
    }

    @Test
    fun extensionIsCappedAtOneYearFromNow() {
        val lock = TS.lock(days = 300)
        val later = TS.now + (24 * 200).hours
        val cap = TS.cal.plusDays(later, 365)
        lock.extended(cap, later, TS.cal).value
        assertRefused(RuleError.LockPeriodTooLong, lock.extended(cap + 1.seconds, later, TS.cal))
    }
}

/**
 * MO-3 target cap (Apple's, a parameter here), WB-4, WB-5. Twin of Swift `LockPeriodAndLimitTests` /
 * `TokenLimitTests`.
 */
class TokenLimitTest {
    private fun counts(type: TokenType, count: Int) = when (type) {
        TokenType.APPLICATIONS -> TargetCounts(applications = count)
        TokenType.CATEGORIES -> TargetCounts(categories = count)
        TokenType.WEB_DOMAINS -> TargetCounts(webDomains = count)
    }

    @Test
    fun capIsFiftyPerTypeWarningAtForty() {
        assertEquals(50, TokenLimit.apple.perType)
        assertEquals(40, TokenLimit.apple.warningThreshold)
    }

    @Test
    fun boundaries() {
        for (type in TokenType.entries) {
            val near = TokenLimitStatus.NearLimit(listOf(type))
            val expected = mapOf(
                0 to TokenLimitStatus.Ok,
                39 to TokenLimitStatus.Ok,
                40 to near,
                49 to near,
                50 to near,
                51 to TokenLimitStatus.OverLimit(mapOf(type to 1)),
            )
            for ((count, status) in expected) {
                assertEquals("$type $count", status, TokenLimit.apple.status(counts(type, count)))
            }
        }
    }

    @Test
    fun overLimitWinsAndReportsExcessPerType() {
        assertEquals(
            TokenLimitStatus.OverLimit(mapOf(TokenType.APPLICATIONS to 5, TokenType.WEB_DOMAINS to 10)),
            TokenLimit.apple.status(TargetCounts(55, 45, 60)),
        )
    }

    @Test
    fun capIsPerTypeNotTotal() {
        assertEquals(TokenLimitStatus.Ok, TokenLimit.apple.status(TargetCounts(30, 30, 30)))
    }

    /** Android only: without Apple's block screen there is no cap. */
    @Test
    fun androidHasNoCap() {
        assertEquals(TokenLimitStatus.Ok, TokenLimit.none.status(TargetCounts(500, 500, 500)))
    }

    @Test
    fun validDomains() {
        val cases = mapOf(
            "example.com" to "example.com",
            "  Example.COM. " to "example.com",
            "sub.bet-site.co.uk" to "sub.bet-site.co.uk",
            "xn--bcher-kva.ch" to "xn--bcher-kva.ch",
        )
        for ((input, normalised) in cases) assertEquals(normalised, DomainValidator.normalise(input))
    }

    @Test
    fun invalidDomains() {
        val inputs = listOf(
            "", "localhost", "https://example.com", "example.com/path", "example.com:8080", "-bad.com", "bad-.com",
            "a..com", "123.456", "exa mple.com", "a".repeat(64) + ".com", "abcdefghi.".repeat(26) + "com",
        )
        for (input in inputs) assertNull(input, DomainValidator.normalise(input))
    }

    @Test
    fun combinedFilterRemovesOnlyTheWeakenedModule() {
        val porn = WebFilterSetting(adultFilter = true)
        val gambling = WebFilterSetting(gamblingList = true, customDomains = setOf("casino.example"))
        assertEquals(
            WebFilterSetting(adultFilter = true, gamblingList = true, customDomains = setOf("casino.example")),
            WebFilterSetting.combined(listOf(porn, gambling)),
        )
        assertEquals(porn, WebFilterSetting.combined(listOf(porn)))
        assertEquals(gambling, WebFilterSetting.combined(listOf(gambling)))
        assertFalse(WebFilterSetting.combined(emptyList()).isActive)
    }
}
