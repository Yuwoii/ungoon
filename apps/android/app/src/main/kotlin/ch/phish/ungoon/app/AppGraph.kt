package ch.phish.ungoon.app

import android.app.Application
import android.content.Context
import ch.phish.ungoon.BuildConfig
import ch.phish.ungoon.blocking.Blocking
import ch.phish.ungoon.blocking.api.BlockScreenHost
import ch.phish.ungoon.blocking.api.BlockScreenHostOwner
import ch.phish.ungoon.blocking.api.BlockingAdapter
import ch.phish.ungoon.core.rules.DeviceClock
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.data.account.AccountService
import ch.phish.ungoon.data.account.LiveAccountService
import ch.phish.ungoon.data.account.PushAddress
import ch.phish.ungoon.data.net.BackendConfig
import ch.phish.ungoon.data.net.ServerTimeSample
import ch.phish.ungoon.data.net.SupabaseClient
import ch.phish.ungoon.data.partner.LivePartnerService
import ch.phish.ungoon.data.partner.PartnerService
import ch.phish.ungoon.data.squad.LiveSquadService
import ch.phish.ungoon.data.squad.SquadService
import ch.phish.ungoon.data.state.DeviceStateStore
import ch.phish.ungoon.data.state.HeartbeatContextStore
import ch.phish.ungoon.features.unlock.UnlockBlockScreenHost
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.PushMessage
import ch.phish.ungoon.state.Services
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.ZoneId

/** The server side, and who blocks. Debug builds can swap these for fakes (`Variant.kt` in `src/debug`). */
class Clients(
    val partners: PartnerService,
    val accounts: AccountService,
    val squads: SquadService,
    val blocking: BlockingAdapter,
)

/** Everything that lives as long as the process, made by hand. One per process, in [LoggoutApplication]. */
class AppGraph(val app: Application) {
    /** One thread for all state: the state layer depends on it. */
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    val folder = PrivateFolder(app)
    val notices = Notices(app)
    val alarms = Alarms(app)
    val jobs = CheckInJobs(app)
    val phone = AppPhone(app, alarms, jobs, notices, NoPush)
    private val clock: DeviceClock = AndroidClock(app)
    private val store = DeviceStateStore(folder.state.toPath())

    /** Trusted time (SC-6) for the mapping of server answers. */
    private val now: () -> Instant = {
        store.snapshot?.timeReference?.trustedNow(clock.read()) ?: clock.read().wall
    }

    val core: AppCore by lazy {
        val clients = variantClients(this) ?: liveClients()
        AppCore(
            Services(
                store = store,
                contexts = HeartbeatContextStore(folder.checkIn.toPath()),
                clock = clock,
                calendar = { LocalCalendar(ZoneId.systemDefault()) },
                blocking = clients.blocking,
                partners = clients.partners,
                accounts = clients.accounts,
                squads = clients.squads,
                phone = phone,
                whyMedia = WhyMediaFolder(folder.whyMedia),
                appVersion = BuildConfig.VERSION_NAME,
                scope = scope,
            ),
        )
    }

    /** S1 … S3 on the engine's windows ([LoggoutApplication] hands it to the engine as [BlockScreenHostOwner]). */
    val blockScreenHost: BlockScreenHost by lazy { UnlockBlockScreenHost(app, core) }

    internal fun liveClients(): Clients {
        val client = SupabaseClient(
            BackendConfig(BuildConfig.BACKEND_URL, BuildConfig.BACKEND_KEY),
            EncryptedSessionStore(folder.session, KeystoreSessionKey()),
            clock,
            onServerTime = ::serverTime,
        )
        return Clients(
            LivePartnerService(client, INVITE_LINK_HOST, now),
            LiveAccountService(client, now),
            LiveSquadService(client, now),
            Blocking.adapter(app),
        )
    }

    /** Comes on a network thread, with every answer. */
    private fun serverTime(sample: ServerTimeSample) {
        scope.launch { core.device.adoptServerTime(sample) }
    }

    /** `Application.onCreate`, so also when only the service, a job or the block screen started the process. */
    fun start() {
        Channel.createAll(app)
        // Not waiting for the launch: the engine looks for its adapter at once.
        val lifecycle = core.lifecycle
        scope.launch { lifecycle.prepare() }
    }

    suspend fun repairBlocking() {
        if (core.services.blocking === Blocking.adapter(app)) Blocking.repair(app)
    }

    suspend fun <T> onMain(work: suspend AppGraph.() -> T): T = withContext(Dispatchers.Main.immediate) { work() }

    // For the push service, once there is one

    fun pushArrived(message: PushMessage) {
        notices.push(message)
        scope.launch { core.pushes.arrived(message) }
    }

    fun pushAddressChanged(address: PushAddress) {
        scope.launch { core.accounts.pushAddressChanged(address) }
    }

    private companion object {
        /** The owner holds it; nothing answers there yet, so screens show the code and not the link. */
        const val INVITE_LINK_HOST = "loggout.com"
    }
}

class LoggoutApplication : Application(), BlockScreenHostOwner {
    val graph by lazy { AppGraph(this) }

    override val blockScreenHost: BlockScreenHost get() = graph.blockScreenHost

    override fun onCreate() {
        super.onCreate()
        graph.start()
    }
}

val Context.graph: AppGraph get() = (applicationContext as LoggoutApplication).graph
