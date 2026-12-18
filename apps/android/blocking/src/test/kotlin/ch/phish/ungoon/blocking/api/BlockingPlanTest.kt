package ch.phish.ungoon.blocking.api

import ch.phish.ungoon.blocking.PlanFile
import ch.phish.ungoon.core.blocking.AppAccessRules
import ch.phish.ungoon.core.blocking.SessionKind
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.rules.DecisionContext
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.ModuleState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.Duration

class BlockingPlanTest {
    @get:Rule val folder = TemporaryFolder()

    private val clock = TestClock()
    private val social = ModuleSlot.SOCIAL
    private val gaming = ModuleSlot.GAMING

    private fun BlockingPlan.blocked() = blockedApps(time.trustedNow(clock.read()), calendar, facts)

    /** Every mix of two overlapping modules: levels, off, a Nudge open, a partner's approval. */
    private fun truths(): List<Truth> = buildList {
        for (one in Level.entries) for (two in Level.entries) for (isOn in listOf(true, false)) {
            val first = module(social, PHOTOS, CHAT, HOME, level = one)
            val base = Truth(listOf(first, module(gaming, BLOCKS, CHAT, level = two, enabled = isOn)))
                .let { it.copy(time = it.time.observe(clock.read())) }
            add(base)
            add(base.partnerOpen(social, 15, clock))
            add(base.partnerOpen(gaming, 60, clock))
            // Opened at Nudge, then the level was set as above.
            val opened = base.with(module(social, PHOTOS, CHAT)).nudgeOpen(social, CHAT, clock)
            add(opened.with(first))
            add(opened.with(first).partnerOpen(gaming, 5, clock))
        }
    }

    @Test fun `blocks exactly what the rules in core block, now and later`() {
        for (truth in truths()) {
            val plan = truth.plan(clock)
            for (minutes in listOf(0L, 4, 5, 9, 10, 14, 15, 59, 60)) {
                val now = plan.time.trustedNow(clock.read()) + Duration.ofMinutes(minutes)
                val states = truth.modules.map {
                    ModuleState(it, truth.runtimes[it.id] ?: ModuleRuntime(it, now, calendar))
                }
                val context = DecisionContext(now, calendar, hasPartner = true)
                assertEquals(
                    "$plan after $minutes min",
                    AppAccessRules.blockedApps(states, truth.sessions, context, facts),
                    plan.blockedApps(now, calendar, facts),
                )
            }
        }
    }

    @Test fun `the step in between blocks what either plan blocks`() {
        val plans = truths().map { it.plan(clock) } + BlockingPlan()
        for (a in plans) for (b in plans) {
            val both = a.strictestWith(b).blocked()
            assertTrue("$a and $b", both.containsAll(a.blocked() + b.blocked()))
        }
    }

    @Test fun `the strictest module is named, then slot order`() {
        val now = start
        val plan = Truth(listOf(module(social, CHAT), module(gaming, CHAT, level = Level.LOCKDOWN))).plan(clock)
        assertEquals(BlockedApp(CHAT, gaming, Level.LOCKDOWN), plan.blocking(CHAT, now, calendar, facts))
        val tie = Truth(listOf(module(gaming, CHAT), module(social, CHAT))).plan(clock)
        assertEquals(social, tie.blocking(CHAT, now, calendar, facts)?.slot)
        assertNull(tie.blocking(HOME, now, calendar, facts))
    }

    @Test fun `an open that does not fit opens nothing`() {
        val plan = Truth(listOf(module(social, CHAT), module(gaming, BLOCKS, level = Level.LOCKDOWN))).plan(clock)
        val later = start + Duration.ofMinutes(10)
        assertNull(plan.opening(SessionRequest(social, PHOTOS, later, SessionKind.NUDGE), start))
        assertNull(plan.opening(SessionRequest(gaming, BLOCKS, later, SessionKind.NUDGE), start))
        assertNull(plan.opening(SessionRequest(ModuleSlot.PORN, CHAT, later, SessionKind.NUDGE), start))
        assertNull(plan.opening(SessionRequest(social, CHAT, start, SessionKind.NUDGE), start))
        val open = plan.opening(SessionRequest(gaming, until = later, kind = SessionKind.PARTNER_GRANT), start)!!
        assertEquals(setOf(CHAT), open.blocked())
        assertTrue(open.closing(gaming, null).blocksLike(plan))
    }

    @Test fun `a reboot gives an open at most its own length again`() {
        // The anchor is from the start of this boot, three days ago.
        val reading = clock.read()
        val old = Truth(listOf(module(social, CHAT))).let {
            it.copy(time = it.time.recordServerTime(reading.wall - Duration.ofDays(3), Duration.ZERO, reading.bootId))
        }
        val moved = old.nudgeOpen(social, CHAT, clock).plan(clock)
        val notMoved = old.nudgeOpen(social, CHAT, clock, moveAnchor = false).plan(clock)
        clock.pass(Duration.ofMinutes(9))
        clock.reboot()
        clock.pass(Duration.ofMinutes(10))
        assertEquals(setOf(CHAT), moved.blocked())
        // Why `movedUpTo` exists.
        clock.pass(Duration.ofDays(2))
        assertEquals(emptySet<String>(), notMoved.blocked())
    }

    @Test fun `moving the anchor changes no time`() {
        val time = Truth().time.recordServerTime(start, Duration.ofDays(1), "7")
        val moved = time.movedUpTo(clock.read())
        assertEquals(time.trustedNow(clock.read()), moved.trustedNow(clock.read()))
        assertTrue(moved.anchor!!.isServerTime)
    }

    // The file

    private val file by lazy { File(folder.root, "blocking-plan.json") }

    @Test fun `every plan comes back from the file`() {
        for (truth in truths()) {
            val plan = truth.plan(clock)
            assertTrue(PlanFile(file).write(plan))
            assertEquals(plan, PlanFile(file).read())
        }
    }

    @Test fun `no file, a damaged file and a write that fails`() {
        assertNull(PlanFile(file).read())
        file.writeText("{\"modules\":[{\"slot\":\"social\"")
        assertNull(PlanFile(file).read())
        assertFalse(PlanFile(File(folder.root, "missing/plan.json")).write(BlockingPlan()))
    }

    @Test fun `a module of a newer version is left out, the rest stays`() {
        val plan = Truth(listOf(module(social, CHAT))).plan(clock)
        PlanFile(file).write(plan)
        val entry = """{"slot":"shopping","level":"nudge","packages":["x"]},"""
        file.writeText(file.readText().replaceFirst("\"modules\":[", "\"modules\":[$entry"))
        assertEquals(plan, PlanFile(file).read())
    }

    @Test fun `nothing prints an app`() {
        val plan = Truth(listOf(module(social, CHAT))).nudgeOpen(social, CHAT, clock).plan(clock)
        val app = BlockedApp(CHAT, social, Level.NUDGE)
        val texts = listOf(
            plan, plan.modules, plan.sessions.entries, app, BlockScreenRequest(app), InstalledApp(CHAT, "com.example"),
            EngineState(plan, mapOf(social to setOf(CHAT)), setOf(CHAT)),
            BlockScreenTap.Close(social, CHAT), BlockScreenTap.Second(social, CHAT),
            BlockScreenTap.GetHelp(social, CHAT),
        )
        texts.forEach { assertFalse(it.toString(), "com.example" in it.toString()) }
    }
}
