package ch.phish.ungoon.blocking

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class ForceStopsTest {
    private var records = listOf(StartRecord("1", wasForceStopped = false))
    private val memory = FakeForceStop()
    private fun look() = ForceStops({ records }, memory).look()

    @Test
    fun `a record that comes after the first look is found by the next one`() {
        assertFalse(look())
        // A new process asks, and the system still shows the old start only.
        assertFalse(look())
        records = listOf(StartRecord("2", wasForceStopped = true)) + records
        assertTrue(look())
        assertFalse("only once", look())
    }

    @Test
    fun `a start in between does not hide it`() {
        look()
        records = listOf(StartRecord("3", false), StartRecord("2", true)) + records
        assertTrue(look())
    }

    @Test
    fun `without a memory only the newest counts`() {
        records = listOf(StartRecord("2", false), StartRecord("1", true))
        assertFalse(look())
        memory.lastSeenStart = null
        records = listOf(StartRecord("3", true)) + records
        assertTrue(look())
    }

    @Test
    fun `no records, no claim`() {
        records = emptyList()
        assertFalse(look())
        assertTrue(memory.lastSeenStart == null)
    }
}
