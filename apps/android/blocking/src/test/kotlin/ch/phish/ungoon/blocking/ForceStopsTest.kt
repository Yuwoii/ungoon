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
    private val system = object : StartRecords {
        override fun read() = records
    }
    private var forceStops = ForceStops(system, memory, ownProcess = OWN)
    private fun look() = forceStops.look()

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
    fun `a record that comes late below a newer one is still found`() {
        look()
        // The system sorts by the time a start began, not by the time it wrote the record down: the record of a cold
        // start can come after the one of a later start and land below it.
        records = listOf(StartRecord("3", false)) + records
        assertFalse(look())
        records = listOf(records[0], StartRecord("2", true)) + records.drop(1)
        assertTrue(look())
        assertFalse("only once", look())
    }

    @Test
    fun `a later screen of the same process does not tell it again`() {
        look()
        records = listOf(StartRecord("2", true)) + records
        assertTrue(look())
        // Every screen of ours that starts in this process carries the same force stop.
        records = listOf(StartRecord("$OWN-9", true, process = OWN)) + records
        assertFalse(look())
    }

    @Test
    fun `if the system lost the record of the cold start, the first screen of this process tells it`() {
        look()
        records = listOf(StartRecord("$OWN-9", true, process = OWN)) + records
        assertTrue(look())
    }

    @Test
    fun `screens of an earlier process say nothing`() {
        look()
        records = listOf(StartRecord("7-9", true, process = 7)) + records
        assertFalse("that process already told it", look())
    }

    @Test
    fun `without a memory only the newest counts`() {
        records = listOf(StartRecord("2", false), StartRecord("1", true))
        assertFalse(look())
        memory.seenStarts = null
        records = listOf(StartRecord("3", true)) + records
        assertTrue(look())
    }

    @Test
    fun `no records, no claim`() {
        records = emptyList()
        assertFalse(look())
        assertTrue(memory.seenStarts == null)
    }

    private companion object {
        const val OWN = 42
    }
}
