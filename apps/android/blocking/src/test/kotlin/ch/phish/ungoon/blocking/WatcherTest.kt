package ch.phish.ungoon.blocking

import ch.phish.ungoon.blocking.api.movedUpTo
import ch.phish.ungoon.core.blocking.SessionKind
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.blocking.visibility.CoverState
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.core.blocking.visibility.SignalType
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.ModuleSlot
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.time.Duration
import java.time.ZoneId

/** The round of the service against a pretend phone. The decisions themselves are `BlockLoopTest`'s. */
@RunWith(RobolectricTestRunner::class)
class WatcherTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val phone = FakePhone()
    private val permissions = FakePermissions()
    private val usage = FakeUsage(phone)
    private val facts = FakeFacts()
    private val covers = FakeCovers()
    private val installed = mutableMapOf(APP to 0L)
    private var timesAsked = 0
    private lateinit var plans: PlanStore
    private lateinit var health: EngineHealth
    private lateinit var watcher: Watcher

    @Before
    fun setUp() {
        plans = PlanStore(PlanFile(folder.newFile("plan").also { it.delete() }), phone)
        plans.replace(planFor(APP))
        health = EngineHealth(phone, permissions, FakeForceStop(), CoroutineScope(Dispatchers.Unconfined))
        watcher = Watcher(
            phone, permissions, usage, facts, plans, covers, health,
            calendar = { LocalCalendar(ZoneId.of("Europe/Zurich")) },
            installTimes = { pkgs ->
                timesAsked++
                installed.filterKeys { it in pkgs }
            },
        )
        usage.event(SignalType.RESUMED, LAUNCHER)
        watcher.tick()
    }

    private fun rounds(count: Int) = repeat(count) {
        phone.pass(500)
        watcher.tick()
    }

    private fun open(pkg: String) {
        usage.event(SignalType.PAUSED, LAUNCHER)
        usage.event(SignalType.RESUMED, pkg)
        rounds(1)
    }

    @Test
    fun `a blocked app is covered in the next round`() {
        open(APP)
        assertEquals(listOf("show"), covers.calls)
        assertEquals(APP, covers.shown?.app?.pkg)
        assertEquals(ModuleSlot.SOCIAL, covers.shown?.app?.slot)
    }

    @Test
    fun `other apps are left alone`() {
        open("com.example.chat")
        rounds(5)
        assertTrue(covers.calls.isEmpty())
    }

    @Test
    fun `an open that ends while the app is in front covers it at once`() {
        val time = plans.current.time.movedUpTo(phone.read())
        val until = time.trustedNow(phone.read()) + Duration.ofSeconds(5)
        val open = SessionRequest(ModuleSlot.SOCIAL, APP, until, SessionKind.NUDGE)
        assertTrue(plans.change { it.copy(time = time).opening(open, time.trustedNow(phone.read())) })
        open(APP)
        rounds(8)
        assertTrue(covers.calls.isEmpty())
        rounds(2)
        assertEquals(listOf("show"), covers.calls)
    }

    @Test
    fun `moving the clock does not make an open longer`() {
        val time = plans.current.time.movedUpTo(phone.read())
        val now = time.trustedNow(phone.read())
        val open = SessionRequest(ModuleSlot.SOCIAL, APP, now + Duration.ofSeconds(5), SessionKind.NUDGE)
        plans.change { it.copy(time = time).opening(open, now) }
        phone.wallMs -= 3_600_000
        phone.pass(6_000)
        open(APP)
        assertEquals("show", covers.calls.firstOrNull())
    }

    @Test
    fun `an app that has just become the phone app is not covered`() {
        facts.fresh = facts.known.copy(phone = setOf(APP))
        open(APP)
        assertTrue(covers.calls.isEmpty())
        assertTrue(facts.known.phone.contains(APP))
    }

    @Test
    fun `a small window is pushed out first, and only then the app is opened`() {
        fun shrink() {
            usage.event(SignalType.PAUSED, APP)
            usage.event(SignalType.RESUMED, LAUNCHER)
        }
        // Not blocked yet, or it would be covered before it can shrink.
        plans.replace(planFor("com.example.chat"))
        open(APP)
        shrink()
        rounds(1)
        plans.replace(planFor(APP))
        rounds(8)
        assertEquals(listOf("endSmallWindow"), covers.calls)
        rounds(10)
        assertEquals(listOf("endSmallWindow", "reopen"), covers.calls)
        // That helped. The next small window is a new case.
        usage.event(SignalType.STOPPED, APP)
        rounds(1)
        plans.replace(planFor("com.example.chat"))
        open(APP)
        shrink()
        rounds(1)
        plans.replace(planFor(APP))
        rounds(8)
        assertEquals(listOf("endSmallWindow", "reopen", "endSmallWindow"), covers.calls)
    }

    @Test
    fun `without usage access nothing is read, the cover goes and health says so`() {
        open(APP)
        permissions.now = permissions.now.copy(usageAccess = false)
        val before = usage.reads
        rounds(1)
        assertEquals(before, usage.reads)
        assertEquals("takeDown", covers.calls.last())
    }

    @Test
    fun `access that comes back covers the app that is in front`() {
        permissions.now = permissions.now.copy(usageAccess = false)
        usage.event(SignalType.PAUSED, LAUNCHER)
        usage.event(SignalType.RESUMED, APP)
        rounds(3)
        assertTrue(covers.calls.isEmpty())
        permissions.now = permissions.now.copy(usageAccess = true)
        rounds(1)
        assertEquals(listOf("show"), covers.calls)
    }

    @Test
    fun `a refused activity ends in the way out, with the hint only while an app is pinned`() {
        phone.isPinned = true
        open(APP)
        rounds(12)
        assertTrue("wayOut" in covers.calls)
        assertEquals(true, covers.shown?.needsWayOut)
    }

    /** A maker's own switch for "pop-up windows from the background" does this, silently. */
    @Test
    fun `a refused activity without a pinned app is reported until one opens`() {
        open(APP)
        rounds(12)
        assertTrue("wayOut" in covers.calls)
        assertEquals(false, covers.shown?.needsWayOut)
        assertEquals(setOf(NotCoveredReason.BLOCK_SCREEN_REFUSED), health.notCovered.value)
        assertTrue(health.facts.value.cannotSeeApps)
        // Closed, or another screen of ours is in front: nothing has changed about the refusal.
        usage.event(SignalType.STOPPED, APP)
        usage.event(SignalType.RESUMED, LAUNCHER)
        rounds(5)
        assertEquals(setOf(NotCoveredReason.BLOCK_SCREEN_REFUSED), health.notCovered.value)
        covers.isBlockActivityUp = true
        rounds(1)
        assertTrue(health.notCovered.value.isEmpty())
    }

    /** Access is on, but every question stays without an answer. */
    @Test
    fun `a system that never answers is reported, and the first answer clears it`() {
        usage.isSilent = true
        rounds(5)
        assertTrue("one bad round is nothing", health.notCovered.value.isEmpty())
        rounds(10)
        assertEquals(setOf(NotCoveredReason.NOT_WATCHING), health.notCovered.value)
        assertTrue(health.facts.value.cannotSeeApps)
        usage.isSilent = false
        open(APP)
        assertTrue(health.notCovered.value.isEmpty())
        assertEquals("show", covers.calls.last())
        assertEquals(0, watcher.failures)
    }

    @Test
    fun `rounds that fail are reported, never thrown`() {
        facts.error = IllegalStateException("x")
        usage.event(SignalType.PAUSED, LAUNCHER)
        usage.event(SignalType.RESUMED, APP)
        rounds(130)
        assertEquals(setOf(NotCoveredReason.NOT_WATCHING), health.notCovered.value)
        assertTrue(watcher.failures >= Watcher.HOPELESS_ROUNDS)
        facts.error = null
        rounds(1)
        assertTrue(health.notCovered.value.isEmpty())
        assertEquals("show", covers.calls.last())
    }

    /** The permission says it already, and there is nothing to repair. */
    @Test
    fun `missing access is not a system without an answer`() {
        permissions.now = permissions.now.copy(usageAccess = false)
        rounds(30)
        assertEquals(0, watcher.failures)
        assertTrue(health.notCovered.value.isEmpty())
    }

    @Test
    fun `a block activity that is drawn needs no further starts`() {
        open(APP)
        covers.state = CoverState(isOverlayShown = true, isActivityResumed = true, activityDrawnAt = phone.uptimeMs)
        usage.event(SignalType.PAUSED, APP)
        usage.event(SignalType.RESUMED, OWN)
        usage.event(SignalType.STOPPED, APP)
        rounds(4)
        assertEquals(listOf("show", "takeDown"), covers.calls)
    }

    @Test
    fun `an app installed after the time on the clock is reported, not called protected`() {
        installed[APP] = phone.wallMs + 3_600_000
        watcher.packageChanged(APP, isGone = false)
        rounds(1)
        assertEquals(setOf(NotCoveredReason.CLOCK), health.notCovered.value)
        assertTrue(health.facts.value.cannotSeeApps)
        installed[APP] = 0
        watcher.packageChanged(APP, isGone = false)
        rounds(1)
        assertTrue(health.notCovered.value.isEmpty())
        assertFalse(health.facts.value.cannotSeeApps)
    }

    @Test
    fun `nothing visible in front for long is reported`() {
        usage.event(SignalType.PAUSED, LAUNCHER)
        rounds(12)
        assertEquals(setOf(NotCoveredReason.UNKNOWN_APP), health.notCovered.value)
    }

    @Test
    fun `install times are asked only when something changed`() {
        rounds(10)
        assertEquals(1, timesAsked)
        plans.replace(planFor(APP, "com.example.chat"))
        rounds(2)
        assertEquals(2, timesAsked)
    }
}
