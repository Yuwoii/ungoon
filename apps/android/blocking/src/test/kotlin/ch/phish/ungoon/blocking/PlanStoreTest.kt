package ch.phish.ungoon.blocking

import ch.phish.ungoon.core.blocking.SessionKind
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.rules.ModuleSlot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.Duration

class PlanStoreTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val phone = FakePhone()
    private val path by lazy { File(folder.root, "plan") }
    private fun store() = PlanStore(PlanFile(path), phone)

    @Test
    fun `a new process finds the plan`() {
        assertTrue(store().replace(planFor(APP)))
        assertTrue(store().current.blocksLike(planFor(APP)))
    }

    @Test
    fun `no file and a damaged file mean nothing to block`() {
        assertTrue(store().current.modules.isEmpty())
        path.writeText("{ half")
        assertTrue(store().current.modules.isEmpty())
    }

    @Test
    fun `a full disk makes it stricter, never weaker`() {
        val store = store()
        store.replace(planFor(APP, "com.example.chat"))
        // A folder in the way of the temporary file: every write fails.
        File(path.path + ".tmp").mkdir()
        assertFalse(store.replace(planFor("com.example.blocks")))
        assertEquals(setOf(APP, "com.example.chat", "com.example.blocks"), store.current.modules.single().packages)
    }

    @Test
    fun `after a reboot an open has at most its own length again`() {
        val store = store()
        val time = planFor(APP).time.observe(phone.read())
        val now = time.trustedNow(phone.read())
        val open = SessionRequest(ModuleSlot.SOCIAL, APP, now + Duration.ofMinutes(10), SessionKind.NUDGE)
        store.replace(planFor(APP).copy(time = time).opening(open, now)!!)
        phone.boot = "8"
        phone.uptimeMs = 60_000
        val later = store()
        // The reference moved over to this boot and is on the disk.
        assertEquals("8", later.current.time.anchor?.bootId)
        assertEquals("8", PlanFile(path).read()?.time?.anchor?.bootId)
        phone.pass(Duration.ofMinutes(10).toMillis())
        assertTrue(open.isExpired(later.current.time.trustedNow(phone.read())))
    }

    @Test
    fun `a change that opens nothing stores nothing`() {
        val store = store()
        store.replace(planFor(APP))
        assertFalse(store.change { null })
        assertTrue(store.current.blocksLike(planFor(APP)))
    }
}
