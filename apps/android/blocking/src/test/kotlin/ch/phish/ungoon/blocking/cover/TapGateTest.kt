package ch.phish.ungoon.blocking.cover

import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.core.rules.ModuleSlot
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TapGateTest {
    private val gate = TapGate()
    private val close = BlockScreenTap.Close(ModuleSlot.SOCIAL, "x")
    private val second = BlockScreenTap.Second(ModuleSlot.SOCIAL, "x")
    private val help = BlockScreenTap.GetHelp(ModuleSlot.SOCIAL, "x")

    @Test
    fun `one tap per block screen, in whichever window`() {
        assertTrue(gate.lets(second, isObscured = false, now = 1_000))
        assertFalse(gate.lets(second, isObscured = false, now = 1_100))
        assertFalse(gate.lets(help, isObscured = false, now = 1_200))
        gate.reset()
        assertTrue(gate.lets(help, isObscured = false, now = 1_300))
    }

    @Test
    fun `close always works`() {
        gate.lets(second, isObscured = false, now = 1_000)
        assertTrue(gate.lets(close, isObscured = false, now = 1_100))
        assertTrue(gate.lets(close, isObscured = true, now = 1_200))
    }

    @Test
    fun `a tap that led nowhere does not lock the buttons`() {
        gate.lets(second, isObscured = false, now = 1_000)
        assertTrue(gate.lets(second, isObscured = false, now = 1_000 + TapGate.RETRY_AFTER_MS))
    }

    @Test
    fun `through another app's window nothing can be opened, but help can be got`() {
        assertFalse(gate.lets(second, isObscured = true, now = 1_000))
        assertTrue(gate.lets(help, isObscured = true, now = 1_000))
    }
}
