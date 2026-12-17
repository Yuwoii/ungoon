package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.minutes
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.seconds
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant

/** Twin of Swift's `ShieldSubtitleRulesTests`. */
class ShieldSubtitleStateTest {
    private val midnight = TS.date(2026, 12, 4)

    private fun current(
        module: Module,
        runtime: ModuleRuntime = TS.runtime(module),
        partner: Boolean = false,
        sentAt: Instant? = null,
    ) = ShieldSubtitleState.current(module, runtime, TS.context(partner = partner), sentAt)

    @Test
    fun nudge() {
        val module = TS.module(ModuleSlot.SOCIAL, Level.NUDGE)
        assertEquals(ShieldSubtitleState.Plain, current(module))
        val used = TS.runtime(module).useAllNudgeOpens(module)
        assertEquals(ShieldSubtitleState.CapReached(midnight), current(module, used))
    }

    @Test
    fun commit() {
        val module = TS.module(ModuleSlot.GAMING, Level.COMMIT)
        val minutes = module.commit.allowanceMinutes
        assertEquals(ShieldSubtitleState.Plain, current(module))
        val almost = TS.runtime(module).recordAllowanceUsed(minutes - 1)
        assertEquals(ShieldSubtitleState.Plain, current(module, almost))
        val used = TS.runtime(module).recordAllowanceUsed(minutes)
        assertEquals(ShieldSubtitleState.AllowanceUsed(midnight), current(module, used))
    }

    @Test
    fun lockdown() {
        val lock = TS.lock(days = 7)
        val locked = TS.module(ModuleSlot.GAMBLING, lock = lock)
        assertEquals(ShieldSubtitleState.LockedUntil(lock.end), current(locked))
        assertEquals(ShieldSubtitleState.LockedUntil(lock.end), current(locked, partner = true))
        val open = TS.module(ModuleSlot.PORN)
        assertEquals(ShieldSubtitleState.Plain, current(open, partner = true))
        val sent = TS.now - 120.seconds
        assertEquals(ShieldSubtitleState.RequestPending(sent), current(open, partner = true, sentAt = sent))
    }

    @Test
    fun statesEndWithTheirTime() {
        val cap = ShieldSubtitleState.CapReached(midnight)
        assertEquals(cap, cap.effective(midnight - 1.seconds))
        assertEquals(ShieldSubtitleState.Plain, cap.effective(midnight))
        assertEquals(ShieldSubtitleState.Plain, ShieldSubtitleState.AllowanceUsed(midnight).effective(midnight))
        val lock = ShieldSubtitleState.LockedUntil(TS.now + 2.hours)
        assertEquals(lock, lock.effective(TS.now))
        assertEquals(ShieldSubtitleState.Plain, lock.effective(TS.now + 2.hours))
        val pending = ShieldSubtitleState.RequestPending(TS.now)
        assertEquals(pending, pending.effective(TS.now + 29.minutes))
        assertEquals(ShieldSubtitleState.Plain, pending.effective(TS.now + 30.minutes))
        assertEquals(ShieldSubtitleState.Plain, ShieldSubtitleState.Plain.effective(TS.now + 48.hours))
    }
}
