package ch.phish.ungoon.state

import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.fake.FakePhone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.job
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import java.time.Duration

internal val allowed = BlockingPermissions(usageAccess = true, overlay = true)
internal val switchedOff = BlockingPermissions(usageAccess = false, overlay = true)
internal val unsettled = BlockingPermissions(usageAccess = null, overlay = null)

/** One test of the whole state layer on fakes, in virtual time. */
@OptIn(ExperimentalCoroutinesApi::class)
internal class AppTest(val time: TestScope, permissions: BlockingPermissions, phone: FakePhone) {
    val app = UnconfinedTestDispatcher(time.testScheduler).let { thread ->
        FakeApp(
            io = thread,
            newScope = { CoroutineScope(thread + SupervisorJob(time.backgroundScope.coroutineContext.job)) },
            phone = phone,
            permissions = permissions,
        )
    }
    val core get() = app.core
    val clock get() = app.clock
    val blocking get() = app.blocking
    val partners get() = app.partners
    val snapshot get() = core.device.snapshot!!

    fun module(slot: ModuleSlot): Module = snapshot.module(slot)!!
    fun today(slot: ModuleSlot) = snapshot.runtime(slot, core.device.now(), app.calendar).usage
    val reports get() = partners.tamperEvents.map { it.kind }

    /** Both clocks and the coroutines move on. */
    fun pass(by: Duration) {
        clock.advance(by)
        time.testScheduler.advanceTimeBy(by.toMillis())
        time.runCurrent()
    }

    suspend fun refresh() {
        core.lifecycle.refresh()
        time.runCurrent()
    }

    /** The person does something while other work waits for the server. Call it where that work waits. */
    suspend fun tap(work: suspend () -> Unit) {
        core.services.scope.launch { work() }
        delay(1)
    }

    /** The state file cannot be written meanwhile. */
    suspend fun onAFullDisk(work: suspend () -> Unit) {
        val folder = app.folder.toFile()
        check(folder.setWritable(false) && !folder.canWrite()) { "cannot be tested as root" }
        try {
            work()
        } finally {
            folder.setWritable(true)
        }
    }

    /** P10 answered with yes for all modules: kinds may leave the phone. */
    suspend fun agree() {
        core.consent.show(core.consent.deviceKinds)
        time.runCurrent()
    }
}

/** Set up, approved, four modules, with partner Sam unless [paired] is false, and opened once. */
internal fun protectedApp(paired: Boolean = true, agreed: Boolean = paired, work: suspend AppTest.() -> Unit) =
    freshApp {
        if (paired) app.pair()
        app.seedModules()
        refresh()
        if (agreed) agree()
        partners.tamperEvents.clear()
        work()
    }

internal fun freshApp(
    permissions: BlockingPermissions = allowed,
    phone: FakePhone = FakePhone(),
    work: suspend AppTest.() -> Unit,
) = runTest { AppTest(this, permissions, phone).work() }

internal fun Module.at(level: Level) = copy(level = level)
