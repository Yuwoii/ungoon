package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertUnreadable
import ch.phish.ungoon.core.done
import ch.phish.ungoon.core.minutes
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.ModuleState
import ch.phish.ungoon.core.rules.ShieldTargetSet
import ch.phish.ungoon.core.rules.SnapshotJson
import ch.phish.ungoon.core.rules.TimeReference
import ch.phish.ungoon.core.rules.UnlockDecision
import ch.phish.ungoon.core.rules.UnlockGrant
import ch.phish.ungoon.core.value
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration
import java.time.Instant

/** The Android opens rules (map-ios 7.4). */
class AppAccessTest {
    private val facts = SystemFacts("ch.phish.ungoon", home = setOf("launcher"))
    private val end = TS.now + 10.minutes

    private val social = TS.module(ModuleSlot.SOCIAL, Level.NUDGE, targets = ShieldTargetSet(setOf("chat", "both")))
    private val gaming = TS.module(ModuleSlot.GAMING, Level.COMMIT, targets = ShieldTargetSet(setOf("game", "both")))
    private val socialOpen = TS.runtime(social).recordNudgeOpen(social, TS.now).done

    private fun state(module: Module, runtime: ModuleRuntime = TS.runtime(module)) =
        ModuleState(module, runtime)

    private fun opened(slot: ModuleSlot, pkg: String, kind: SessionKind = SessionKind.NUDGE, until: Instant = end) =
        SessionRequest(slot, pkg, until, kind)

    private fun access(
        pkg: String,
        states: List<ModuleState>,
        sessions: AppSessions = AppSessions(),
        now: Instant = TS.now,
    ) = AppAccessRules.access(pkg, states, sessions, TS.context(now), facts)

    @Test
    fun appInNoModuleAndProtectedAppsAreFree() {
        val states = listOf(state(social.copy(targets = ShieldTargetSet(setOf("chat", "launcher")))))
        assertEquals(AppAccess.NotBlocked, access("mail", states))
        assertEquals(AppAccess.NotBlocked, access("launcher", states))
        assertEquals(setOf("chat"), AppAccessRules.blockedApps(states, AppSessions(), TS.context(), facts))
        assertEquals(AppAccess.NotBlocked, access("chat", listOf(state(social.copy(isEnabled = false)))))
    }

    @Test
    fun noLevelCanBlockAProtectedApp() {
        for (level in Level.entries) for (slot in ModuleSlot.entries) {
            val module = TS.module(slot, level, targets = ShieldTargetSet(setOf("launcher")))
            assertEquals(AppAccess.NotBlocked, access("launcher", listOf(state(module))))
        }
    }

    @Test
    fun anOpenLiftsOneAppAndTheOthersCanJoinUntilTheSameEnd() {
        val states = listOf(state(social, socialOpen))
        val sessions = AppSessions().adding(opened(ModuleSlot.SOCIAL, "chat"))
        assertEquals(AppAccess.Open(end), access("chat", states, sessions))
        assertEquals(AppAccess.OpenToo(ModuleSlot.SOCIAL, end), access("both", states, sessions))

        val later = TS.now + 4.minutes
        val too = checkNotNull(AppAccessRules.openToo("both", states.single(), later))
        assertEquals(end, too.until)
        assertEquals(AppAccess.Open(end), access("both", states, sessions.adding(too), later))
        assertNull(AppAccessRules.openToo("game", states.single(), later))
        assertNull(AppAccessRules.openToo("both", states.single(), end))
        assertNull(AppAccessRules.openToo("both", state(social), later))
    }

    @Test
    fun strictestModuleWinsAndAnOpenInOneDoesNotLiftTheOther() {
        val closed = access("both", listOf(state(social), state(gaming)))
        assertEquals(ModuleSlot.GAMING, (closed as AppAccess.Gate).slot)

        // Opened in Social: Gaming still blocks.
        val inSocial = AppSessions().adding(opened(ModuleSlot.SOCIAL, "both"))
        val stillGaming = access("both", listOf(state(social, socialOpen), state(gaming)), inSocial) as AppAccess.Gate
        assertEquals(ModuleSlot.GAMING, stillGaming.slot)
        assertTrue(stillGaming.decision is UnlockDecision.Cooldown)

        // Opened in Gaming: Social still asks for its pause.
        val run = TS.runtime(gaming).startCommitCooldown(gaming, TS.now)
        val gamingOpen = run.completeCommitOpen(gaming, "a long enough reason", TS.now + 1.minutes).value
        val now = TS.now + 2.minutes
        val inGaming = AppSessions()
            .adding(opened(ModuleSlot.GAMING, "both", SessionKind.COMMIT, checkNotNull(gamingOpen.sessionUntil)))
        val states = listOf(state(social), state(gaming, gamingOpen))
        assertEquals(ModuleSlot.SOCIAL, (access("both", states, inGaming, now) as AppAccess.Gate).slot)

        // Opened in both: until the first one ends.
        val both = listOf(state(social, socialOpen), state(gaming, gamingOpen))
        assertEquals(
            AppAccess.Open(end),
            access("both", both, inGaming.adding(opened(ModuleSlot.SOCIAL, "both")), now),
        )
    }

    @Test
    fun partnersApprovalLiftsTheWholeModuleButNotAnother() {
        val porn = TS.module(ModuleSlot.PORN, lock = TS.lock(days = 7), targets = ShieldTargetSet(setOf("x", "both")))
        val grant = UnlockGrant.make(ModuleSlot.PORN, TS.now, 15).value
        val lifted = state(porn, TS.runtime(porn).receiveGrant(grant, porn).value.applyGrant(porn, TS.now).value)
        assertEquals(AppAccess.Open(TS.now + 15.minutes), access("x", listOf(lifted)))
        assertEquals(ModuleSlot.SOCIAL, (access("both", listOf(lifted, state(social))) as AppAccess.Gate).slot)
        assertTrue(access("x", listOf(lifted), now = TS.now + 15.minutes) is AppAccess.Gate)
    }

    @Test
    fun raisedToLockdownTheOpenEndsAtOnce() {
        val states = listOf(state(social.copy(level = Level.LOCKDOWN), socialOpen))
        val sessions = AppSessions().adding(opened(ModuleSlot.SOCIAL, "chat"))
        assertTrue(access("chat", states, sessions) is AppAccess.Gate)
        assertNull(AppAccessRules.openToo("both", states.single(), TS.now))
    }

    /** Moving the wall clock neither shortens nor stretches an open, and a reboot never ends it early or frees it. */
    @Test
    fun aSessionEndsOnTrustedTime() {
        val states = listOf(state(social, socialOpen))
        val sessions = AppSessions().adding(opened(ModuleSlot.SOCIAL, "chat"))
        val boot = ClockReading(TS.now, Duration.ofHours(5), "7")
        val reference = TimeReference().observe(boot)
        fun at(passed: Duration, moved: Duration) = reference.trustedNow(
            ClockReading(TS.now + passed + moved, Duration.ofHours(5) + passed, "7"),
        )
        for (moved in listOf(Duration.ofDays(-2), Duration.ZERO, Duration.ofDays(2))) {
            assertEquals(AppAccess.Open(end), access("chat", states, sessions, at(9.minutes, moved)))
            assertTrue(access("chat", states, sessions, at(10.minutes, moved)) is AppAccess.Gate)
        }
        val rebooted = ClockReading(TS.now + Duration.ofHours(1), 11.minutes, "8")
        assertTrue(access("chat", states, sessions, reference.trustedNow(rebooted)) is AppAccess.Gate)
    }

    @Test
    fun sessionsAreStoredReplacedAndCleanedUp() {
        val first = opened(ModuleSlot.SOCIAL, "chat", until = TS.now + 1.minutes)
        val sessions = AppSessions().adding(first).adding(opened(ModuleSlot.SOCIAL, "both"))
            .adding(opened(ModuleSlot.GAMING, "both", SessionKind.COMMIT))
        assertEquals(sessions, SnapshotJson.decodeFromString<AppSessions>(SnapshotJson.encodeToString(sessions)))
        assertEquals(3, sessions.adding(opened(ModuleSlot.SOCIAL, "chat")).entries.size)
        assertTrue(sessions.isOpen(ModuleSlot.SOCIAL, "chat", TS.now))
        assertFalse(sessions.isOpen(ModuleSlot.SOCIAL, "chat", TS.now + 1.minutes))
        assertEquals(listOf(first), sessions.expired(TS.now + 1.minutes))
        assertEquals(2, sessions.withoutExpired(TS.now + 1.minutes).entries.size)
        assertFalse("chat" in sessions.toString())
    }

    @Test
    fun onlyAnApprovalHasNoApp() {
        val until = "\"until\":\"2026-12-03T09:10:00Z\""
        val read = { text: String -> SnapshotJson.decodeFromString<SessionRequest>(text) }
        assertUnreadable("""{"slot":"social",$until,"kind":"nudge"}""", read)
        assertUnreadable("""{"slot":"social","target":"a",$until,"kind":"partnerGrant"}""", read)
        assertNull(read("""{"slot":"social",$until,"kind":"partnerGrant"}""").target)
    }
}
