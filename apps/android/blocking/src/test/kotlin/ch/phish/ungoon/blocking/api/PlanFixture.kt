package ch.phish.ungoon.blocking.api

import ch.phish.ungoon.core.blocking.AppSessions
import ch.phish.ungoon.core.blocking.SessionKind
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.blocking.SystemFacts
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.DeviceClock
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.ShieldTargetSet
import ch.phish.ungoon.core.rules.TimeReference
import ch.phish.ungoon.core.rules.UnlockGrant
import java.time.Duration
import java.time.Instant
import java.time.ZoneId

internal const val PHOTOS = "com.example.photos"
internal const val CHAT = "com.example.chat"
internal const val BLOCKS = "com.example.blocks"
internal const val HOME = "com.example.launcher"

internal val start: Instant = Instant.parse("2026-12-17T10:00:00Z")
internal val calendar = LocalCalendar(ZoneId.of("Europe/Zurich"))
internal val facts = SystemFacts(ownPackage = "ch.phish.ungoon", home = setOf(HOME))

internal class TestClock : DeviceClock {
    var wall: Instant = start
    var uptime: Duration = Duration.ofDays(3)
    var boot = "7"

    override fun read() = ClockReading(wall, uptime, boot)

    fun pass(time: Duration) {
        wall += time
        uptime += time
    }

    fun reboot() {
        uptime = Duration.ofSeconds(30)
        boot = "8"
    }
}

/** What `:data` stores about blocking, and its plan: the part of the app these tests need. */
internal data class Truth(
    val modules: List<Module> = emptyList(),
    val runtimes: Map<ModuleSlot, ModuleRuntime> = emptyMap(),
    val sessions: AppSessions = AppSessions(),
    val time: TimeReference = TimeReference(),
) {
    fun plan(clock: DeviceClock): BlockingPlan =
        BlockingPlan.of(modules, runtimes, sessions, time, time.trustedNow(clock.read()))

    fun with(module: Module) = copy(modules = modules.filterNot { it.id == module.id } + module)

    /** A Nudge open, counted and stored like the app does it. */
    fun nudgeOpen(slot: ModuleSlot, pkg: String, clock: DeviceClock, moveAnchor: Boolean = true): Truth {
        val reading = clock.read()
        val now = time.trustedNow(reading)
        val module = modules.single { it.id == slot }
        val opened = (runtimes[slot] ?: ModuleRuntime(module, now, calendar)).recordNudgeOpen(module, now).state
        return copy(
            runtimes = runtimes + (slot to opened),
            sessions = sessions.adding(SessionRequest(slot, pkg, opened.sessionUntil!!, SessionKind.NUDGE)),
            time = if (moveAnchor) time.movedUpTo(reading) else time,
        )
    }

    fun partnerOpen(slot: ModuleSlot, minutes: Int, clock: DeviceClock): Truth {
        val now = time.trustedNow(clock.read())
        val module = modules.single { it.id == slot }
        val grant = UnlockGrant.make(slot, now, minutes).value()
        val runtime = (runtimes[slot] ?: ModuleRuntime(module, now, calendar)).receiveGrant(grant, module).value()
        return copy(
            runtimes = runtimes + (slot to runtime.applyGrant(module, now).value()),
            time = time.movedUpTo(clock.read()),
        )
    }
}

internal fun module(slot: ModuleSlot, vararg pkgs: String, level: Level = Level.NUDGE, enabled: Boolean = true) =
    Module(slot, enabled, level, targets = ShieldTargetSet(pkgs.toSet()))

internal fun <T> Outcome<T, *>.value(): T = (this as Outcome.Success<T>).value
