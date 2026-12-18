package ch.phish.ungoon.fake

import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.blocking.api.FakeBlockingAdapter
import ch.phish.ungoon.blocking.api.InstalledApp
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.DeviceClock
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.LockPeriod
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.ShieldTargetSet
import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.account.PushAddress
import ch.phish.ungoon.data.account.SignInMethod
import ch.phish.ungoon.data.fake.FakeAccountService
import ch.phish.ungoon.data.fake.FakePartnerService
import ch.phish.ungoon.data.fake.FakeSquadService
import ch.phish.ungoon.data.partner.FriendSummary
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.data.state.DeviceStateStore
import ch.phish.ungoon.data.state.HeartbeatContextStore
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.NotificationPermission
import ch.phish.ungoon.state.Phone
import ch.phish.ungoon.state.Services
import ch.phish.ungoon.state.SquadReminderPlan
import ch.phish.ungoon.state.WhyMediaFiles
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import java.nio.file.Files
import java.nio.file.Path
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

/** Both clocks of a phone, moved by hand. */
class FakeClock(var wall: Instant = Instant.parse("2026-12-16T12:00:00Z")) : DeviceClock {
    var uptime: Duration = Duration.ofHours(5)
    var bootId: String? = "7"

    override fun read() = ClockReading(wall, uptime, bootId)

    fun advance(by: Duration) {
        wall += by
        uptime += by
    }

    /** The phone was off for [off] and starts again. */
    fun reboot(off: Duration = Duration.ofMinutes(1)) {
        wall += off
        uptime = Duration.ofSeconds(30)
        bootId = "${(bootId?.toInt() ?: 0) + 1}"
    }
}

class FakePhone(var permission: NotificationPermission = NotificationPermission.ALLOWED) : Phone {
    var wantsCheckIns: Boolean? = null
    var checkInReminders: List<Duration> = emptyList()

    /** Set by a test: a reminder is on screen. */
    var isCheckInReminderShown = false
    var secondLook: Duration? = null
    var squadReminders: SquadReminderPlan? = null
    var address: PushAddress? = null

    override suspend fun notificationPermission() = permission
    override fun planCheckIns(isWanted: Boolean) { wantsCheckIns = isWanted }
    override fun planSecondLook(after: Duration) { secondLook = after }
    override fun planCheckInReminders(after: List<Duration>) { checkInReminders = after }
    override fun clearCheckInReminder() { isCheckInReminderShown = false }
    override fun planSquadReminders(plan: SquadReminderPlan) { squadReminders = plan }
    override suspend fun pushAddress() = address
}

class FakeWhyMedia(val files: MutableSet<UUID> = mutableSetOf()) : WhyMediaFiles {
    override suspend fun ids(): Set<UUID> = files.toSet()
    override suspend fun delete(ids: Set<UUID>) { files -= ids }
}

/**
 * The whole app without a phone, a server or Android: for tests and previews. Everything is scripted through the
 * fakes; [core] is the real state layer on top of them.
 *
 * A preview: `val core = remember { FakeApp.standard().core }`. A test hands in its scope and dispatcher and can
 * [restart] the process; the files stay.
 */
class FakeApp(
    private val io: CoroutineDispatcher = Dispatchers.Unconfined,
    private val newScope: () -> CoroutineScope = { CoroutineScope(Dispatchers.Unconfined) },
    val clock: FakeClock = FakeClock(),
    val phone: FakePhone = FakePhone(),
    permissions: BlockingPermissions = BlockingPermissions(usageAccess = true, overlay = true),
    val folder: Path = Files.createTempDirectory("fake-app"),
) {
    val zone: ZoneId = ZoneId.of("Europe/Zurich")
    val calendar = LocalCalendar(zone)
    val blocking = FakeBlockingAdapter(
        clock, { calendar }, permissions,
        FakeBlockingAdapter.sampleApps + InstalledApp("com.example.bets", "Example Bets"),
    )
    val partners = FakePartnerService { clock.wall }.apply { isSignedIn = false }
    val accounts = FakeAccountService()
    val squads = FakeSquadService(zone) { clock.wall }
    val whyMedia = FakeWhyMedia()
    val stateFile: Path = folder.resolve("device-state.json")

    var core: AppCore = newCore()
        private set

    private fun newCore() = AppCore(
        Services(
            DeviceStateStore(stateFile, io), HeartbeatContextStore(folder.resolve("check-in.json"), io),
            clock, { calendar }, blocking, partners, accounts, squads, phone, whyMedia, appVersion = "0.1", newScope(),
        ),
    )

    /** The process died; the stored state, the server and the phone stay. */
    fun restart(): AppCore {
        core.services.scope.cancel()
        blocking.restart()
        return newCore().also { core = it }
    }

    // Seeds. Before the first `refresh`.

    suspend fun seed(change: (DeviceSnapshot) -> DeviceSnapshot = { it }) {
        core.device.load()
        check(core.device.update(change)) { "not stored" }
    }

    /** Set up and blocking; modules as in [standardModules]. */
    suspend fun seedModules(modules: List<Module> = standardModules()) = seed { before ->
        before.copy(
            onboardingComplete = true,
            everApproved = true,
            modules = modules,
            runtimes = modules.associate { it.id to ModuleRuntime(it, clock.wall, calendar) },
        )
    }

    fun signIn(name: String = "Alex") {
        accounts.account = Account(name, SignInMethod.GOOGLE, needsName = false)
        partners.isSignedIn = true
    }

    fun pair(name: String = "Sam") {
        signIn()
        partners.partner = MyPartner.Paired(name, since = clock.wall - Duration.ofDays(20), isMutual = false)
    }

    fun befriend(name: String = "Jo"): FriendSummary {
        signIn()
        return FriendSummary(UUID.randomUUID(), name, isMutual = false, modulesOn = 2, openAlerts = 0)
            .also { partners.friendList += it }
    }

    /** Social at Nudge, Gaming at Commit, Gambling at Lockdown with 19 days left, Porn at Lockdown without a period. */
    fun standardModules(): List<Module> = listOf(
        Module(ModuleSlot.SOCIAL, targets = targets("com.example.photos", "com.example.chat")),
        Module(ModuleSlot.GAMING, targets = targets("com.example.blocks")),
        Module(
            ModuleSlot.GAMBLING, targets = targets("com.example.bets"),
            lockPeriod = LockPeriod.make(clock.wall - Duration.ofDays(11), 30, calendar).valueOrNull,
        ),
        Module(ModuleSlot.PORN, targets = targets("com.example.browser")),
    )

    companion object {
        fun targets(vararg packages: String) = ShieldTargetSet(packages.toSet())

        /** Ready at once, for a preview or a Compose test. */
        fun standard(paired: Boolean = true, isOpened: Boolean = true): FakeApp = runBlocking {
            FakeApp().apply {
                if (paired) pair()
                seedModules()
                if (isOpened) core.lifecycle.refresh() else core.lifecycle.prepare()
            }
        }
    }
}
